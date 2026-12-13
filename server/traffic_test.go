package main

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http/httptest"
	"os"
	"path/filepath"
	"reflect"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	"github.com/coder/websocket"
)

// TestVillageTraffic16 measures delivered text payloads, including the
// encoder newline but excluding WebSocket/TCP framing. The production
// clock and a fresh on-disk village are part of this opt-in measurement.
func TestVillageTraffic16(t *testing.T) {
	if os.Getenv("BELLWATER_TRAFFIC_TEST") != "1" {
		t.Skip("set BELLWATER_TRAFFIC_TEST=1")
	}
	t.Run("full", func(t *testing.T) { measureTraffic(t, false, false) })
	t.Run("motion", func(t *testing.T) { measureTraffic(t, true, false) })
}

func TestVillageTraffic16Harvest(t *testing.T) {
	if os.Getenv("BELLWATER_TRAFFIC_TEST") != "1" {
		t.Skip("set BELLWATER_TRAFFIC_TEST=1")
	}
	t.Run("full", func(t *testing.T) { measureTraffic(t, false, true) })
	t.Run("motion", func(t *testing.T) { measureTraffic(t, true, true) })
}

var trafficWork = []struct {
	kind, id string
	items    game.Inventory
	xp       game.XP
}{
	{"gather", "t1", game.Inventory{Wood: 1}, game.XP{Woodcutting: 10}},
	{"gather", "t2", game.Inventory{Wood: 1}, game.XP{Woodcutting: 10}},
	{"gather", "t3", game.Inventory{Wood: 1}, game.XP{Woodcutting: 10}},
	{"gather", "r1", game.Inventory{Ore: 1}, game.XP{Mining: 10}},
	{"gather", "r2", game.Inventory{Ore: 1}, game.XP{Mining: 10}},
	{"gather", "r3", game.Inventory{Ore: 1}, game.XP{Mining: 10}},
	{"fish", "pool", game.Inventory{Fish: 1}, game.XP{Fishing: 10}},
	{"forage", "herbs", game.Inventory{Herbs: 1}, game.XP{Foraging: 10}},
}

func measureTraffic(t *testing.T, compact, harvest bool) {
	store, world, err := openVillage(filepath.Join(t.TempDir(), "traffic.db"))
	if err != nil {
		t.Fatal(err)
	}
	h := newHub(world)
	ts := httptest.NewServer(h)
	stop := runVillageAt(t, store, h, ts, game.Step)
	url := "ws" + strings.TrimPrefix(ts.URL, "http") + "/ws"
	clients := make([]client, maxClients)
	names := make([]string, maxClients)
	start := uint64(0)
	for i := range clients {
		names[i] = fmt.Sprintf("Walker%02d", i)
		clients[i] = dial(t, url)
		r := clients[i].hello(names[i])
		start = max(start, r.Tick)
	}
	// Align every reader on the same tick before starting the sample.
	start += 2
	for i, c := range clients {
		r := c.until(func(r response) bool { return r.Tick >= start })
		if r.Tick != start || r.You != names[i] || len(r.Players) != len(clients) {
			t.Fatal("warmup", i)
		}
	}
	if compact {
		for _, c := range clients {
			c.send(`{"type":"motion","enabled":true}`)
		}
	}
	const ticks = 48
	latest := make([]game.State, len(clients))
	depleted := map[string]bool{}
	replacements := 0
	var bytes, largest, active int
	var spans []time.Duration
	began := time.Now()
	last := began
	ctx, cancel := context.WithTimeout(t.Context(), 15*time.Second)
	defer cancel()
	for step := range ticks {
		// Four idle ticks. Then change direction every seven ticks.
		if step >= 4 && (step-4)%7 == 0 {
			for i, c := range clients {
				if harvest && i < len(trafficWork) {
					if step == 4 {
						work := trafficWork[i]
						c.send(fmt.Sprintf(`{"type":"%s","id":"%s"}`, work.kind, work.id))
					}
					continue
				}
				x := 2
				if (i+(step-4)/7)%2 == 0 {
					x = 20
				}
				c.send(fmt.Sprintf(`{"type":"move","x":%d,"y":8}`, x))
			}
		}
		var first []game.Player
		for i, c := range clients {
			kind, raw, err := c.conn.Read(ctx)
			if err != nil {
				t.Fatal(i, step, err)
			}
			var state struct {
				game.State
				Base uint64 `json:"base"`
			}
			if kind != websocket.MessageText || json.Unmarshal(raw, &state) != nil || state.Tick != start+uint64(step)+1 || state.You != names[i] || len(state.Players) != len(clients) {
				t.Fatal("missed tick, error or wrong recipient", i, step)
			}
			switch state.Type {
			case "state":
				if !state.MotionSupported {
					t.Fatal("missing capability")
				}
				latest[i] = state.State
			case "motion":
				if !compact || step == 0 || latest[i].Tick != state.Base || state.Base+1 != state.Tick || state.World.ID != game.WorldID {
					t.Fatal("invalid motion", i, step)
				}
				latest[i].Tick, latest[i].Players, latest[i].World = state.Tick, state.Players, state.World
				replacements++
			default:
				t.Fatal("unexpected packet")
			}
			if i == 0 {
				first = state.Players
				for _, p := range first {
					if p.Action == "walk" {
						active++
					}
				}
			} else if !reflect.DeepEqual(first, state.Players) {
				t.Fatal("players disagree on positions", i, step)
			}
			if harvest {
				for j, nodes := range [][]game.Node{latest[i].Nodes, latest[i].Activities} {
					shared := latest[0].Nodes
					if j == 1 {
						shared = latest[0].Activities
					}
					if len(nodes) != len(shared) {
						t.Fatal("resource count")
					}
					for n, v := range nodes {
						if shared[n].ID != v.ID || shared[n].Ready != v.Ready {
							t.Fatal("different resource status", step, i, v.ID)
						}
						if !v.Ready {
							depleted[v.ID] = true
						}
					}
				}
			}
			bytes += len(raw)
			largest = max(largest, len(raw))
		}
		now := time.Now()
		spans = append(spans, now.Sub(last))
		last = now
	}
	for _, c := range clients {
		c.conn.CloseNow()
	}
	stop()
	if harvest {
		for i, s := range latest {
			var want game.Inventory
			var xp game.XP
			if i < len(trafficWork) {
				work := trafficWork[i]
				if !depleted[work.id] {
					t.Fatal("missed depletion", work.id)
				}
				want, xp = work.items, work.xp
			}
			if s.Inventory != want || s.XP != xp {
				t.Fatal("reward mismatch", i, s.Inventory, s.XP)
			}
		}
	}
	if active == 0 {
		t.Fatal("no movement")
	}
	slices.Sort(spans)
	if compact && replacements == 0 {
		t.Fatal("no motion updates")
	}
	t.Logf("%d motion frames, %d full states", replacements, ticks*len(clients)-replacements)
	t.Logf("%d players x %d ticks, %d moving player-ticks, %d bytes total, %d maximum, %.2f KiB/s per client, %.2f MiB/s total, intervals p50 %v, p95 %v, max %v", len(clients), ticks, active, bytes, largest, float64(bytes)/last.Sub(began).Seconds()/1024/float64(len(clients)), float64(bytes)/last.Sub(began).Seconds()/(1024*1024), spans[len(spans)/2], spans[len(spans)*95/100], spans[len(spans)-1])
}
