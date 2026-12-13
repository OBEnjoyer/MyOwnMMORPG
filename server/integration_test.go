package main

import (
	"context"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	"github.com/coder/websocket"
	"github.com/coder/websocket/wsjson"
	bolt "go.etcd.io/bbolt"
)

type client struct {
	t    *testing.T
	conn *websocket.Conn
}

func dial(t *testing.T, url string) client {
	t.Helper()
	ctx, cancel := context.WithTimeout(t.Context(), 3*time.Second)
	defer cancel()
	c, _, err := websocket.Dial(ctx, url, nil)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { c.CloseNow() })
	return client{t, c}
}

func (c client) send(msg string) {
	c.t.Helper()
	ctx, cancel := context.WithTimeout(c.t.Context(), 2*time.Second)
	defer cancel()
	if err := c.conn.Write(ctx, websocket.MessageText, []byte(msg)); err != nil {
		c.t.Fatal(err)
	}
}

type response struct {
	game.State
	Channel string `json:"channel"`
	From    string `json:"from"`
	Text    string `json:"text"`
	Code    string `json:"code"`
	Message string `json:"message"`
}

func (c client) until(ok func(response) bool) response {
	c.t.Helper()
	ctx, cancel := context.WithTimeout(c.t.Context(), 4*time.Second)
	defer cancel()
	for {
		var r response
		if err := wsjson.Read(ctx, c.conn, &r); err != nil {
			c.t.Fatal(err)
		}
		if ok(r) {
			return r
		}
		if r.Type != "state" {
			c.t.Fatalf("unexpected packet %+v", r)
		}
	}
}

// Read both streams during long routes. Sending snapshots to a client
// that does not consume updates eventually triggers a slow-reader drop.
func (c client) withObserver(observer client, seen *response) func(func(response) bool) response {
	return func(done func(response) bool) response {
		c.t.Helper()
		return c.until(func(r response) bool {
			if r.Type == "state" && seen.Tick < r.Tick {
				*seen = observer.until(func(s response) bool { return s.Tick >= r.Tick })
			}
			return done(r)
		})
	}
}

func (c client) hello(name string) response {
	c.t.Helper()
	c.send(`{"type":"hello","name":"` + name + `"}`)
	return c.until(func(r response) bool { return r.Type == "state" })
}

func village(t *testing.T, path string) (string, func()) {
	t.Helper()
	s, w, err := openVillage(path)
	if err != nil {
		t.Fatal(err)
	}
	h := newHub(w)
	ts := httptest.NewServer(h)
	return "ws" + strings.TrimPrefix(ts.URL, "http") + "/ws", runVillage(t, s, h, ts)
}

func runVillage(t *testing.T, s *store, h *hub, ts *httptest.Server) func() {
	return runVillageAt(t, s, h, ts, 15*time.Millisecond)
}

func runVillageAt(t *testing.T, s *store, h *hub, ts *httptest.Server, period time.Duration) func() {
	ctx, cancel := context.WithCancel(t.Context())
	done := make(chan struct{})
	go func() {
		defer close(done)
		// Exercise the same advance code at a higher frequency for test speed.
		tick := time.NewTicker(period)
		defer tick.Stop()
		for {
			select {
			case <-ctx.Done():
				return
			case now := <-tick.C:
				h.advance(now)
			}
		}
	}()
	closed := false
	closeVillage := func() {
		if closed {
			return
		}
		closed = true
		cancel()
		<-done
		ts.Close()
		deadline := time.Now().Add(2 * time.Second)
		for len(h.slots) > 0 && time.Now().Before(deadline) {
			time.Sleep(time.Millisecond)
		}
		if len(h.slots) > 0 {
			t.Error("socket still active")
		}
		if err := s.Close(); err != nil {
			t.Error(err)
		}
	}
	t.Cleanup(closeVillage)
	return closeVillage
}

func TestTwoClientsReconnectAndRestart(t *testing.T) {
	path := filepath.Join(t.TempDir(), "world.db")
	url, shutdown := village(t, path)
	fern, bea := dial(t, url), dial(t, url)
	s := fern.hello("Fern")
	if s.Version != 1 || s.You != "Fern" || len(s.Players) != 1 || len(s.Nodes) != 12 || s.Players[0].X != 10 {
		t.Fatal(s)
	}
	s = bea.hello("Bea")
	if len(s.Players) != 2 || s.Players[0].Tile == s.Players[1].Tile {
		t.Fatal(s)
	}
	fern.until(func(r response) bool { return len(r.Players) == 2 })
	duplicate := dial(t, url)
	duplicate.send(`{"type":"hello","name":"fern"}`)
	duplicate.until(func(r response) bool { return r.Code == "hello" })
	fern.send(`{"type":"move","x":15,"y":1}`)
	fern.until(func(r response) bool { return r.Code == "invalid" })
	fern.send(`{"type":"move","x":17,"y":8}`)
	bea.until(func(r response) bool {
		return len(r.Players) == 2 && r.Players[1].Name == "Fern" && r.Players[1].X == 17
	})
	fern.send(`{"type":"gather","id":"r2"}`)
	ore := fern.until(func(r response) bool { return r.Inventory.Ore == 1 })
	if ore.XP.Mining != game.HarvestXP || ore.Nodes[4].Ready {
		t.Fatal(ore)
	}
	seen := bea.until(func(r response) bool { return len(r.Nodes) == 12 && !r.Nodes[4].Ready })
	if seen.XP.Mining != 0 || seen.Inventory.Ore != 0 {
		t.Fatal("private reward leaked")
	}
	bea.send(`{"type":"gather","id":"r2"}`)
	bea.until(func(r response) bool { return r.Code == "invalid" })
	fern.send(`{"type":"gather","id":"t1"}`)
	wood := fern.withObserver(bea, &seen)(func(r response) bool { return r.Inventory.Wood == 1 })
	if wood.XP.Woodcutting != game.HarvestXP || wood.Nodes[0].Ready || wood.Players[1].HarvestID != "t1" {
		t.Fatal(wood)
	}
	if len(seen.Players) != 2 || seen.Players[1].Tile != wood.Players[1].Tile || seen.Players[1].HarvestID != "t1" || seen.Nodes[0].Ready || seen.Inventory.Wood != 0 || seen.XP.Woodcutting != 0 {
		t.Fatal("observer must see the harvest and position, with rewards private to Fern")
	}
	fern.conn.CloseNow()
	bea.until(func(r response) bool { return len(r.Players) == 1 })
	again := dial(t, url)
	resumed := again.hello("fern")
	if resumed.You != "Fern" || resumed.Inventory != wood.Inventory || resumed.XP != wood.XP || resumed.Players[1].Tile != wood.Players[1].Tile || resumed.Players[1].HarvestID != "" {
		t.Fatal(resumed)
	}
	again.conn.CloseNow()
	bea.conn.CloseNow()
	shutdown()
	url, _ = village(t, path)
	after := dial(t, url)
	state := after.hello("Fern")
	if state.Inventory != wood.Inventory || state.XP != wood.XP || state.Players[0].Tile != wood.Players[1].Tile || state.Nodes[0].Ready || state.Players[0].Action != "idle" {
		t.Fatal(state)
	}
}

func TestTransportLimits(t *testing.T) {
	url, _ := village(t, filepath.Join(t.TempDir(), "world.db"))
	for _, opts := range []*websocket.DialOptions{
		{HTTPHeader: http.Header{"Origin": []string{"https://example.com"}}},
		{Host: "elsewhere.invalid:8787"},
	} {
		c, res, err := websocket.Dial(t.Context(), url, opts)
		if err == nil {
			c.CloseNow()
			t.Fatal("unexpected upgrade")
		}
		if res == nil || res.StatusCode != http.StatusForbidden {
			t.Fatal(res, err)
		}
	}
	c := dial(t, url)
	c.send(`{"type":"stop"}`)
	c.until(func(r response) bool { return r.Code == "hello" })
	c = dial(t, url)
	c.hello("Pip")
	c.send(strings.Repeat("x", 1025))
	ctx, cancel := context.WithTimeout(t.Context(), 2*time.Second)
	defer cancel()
	for {
		if _, _, err := c.conn.Read(ctx); err != nil {
			if websocket.CloseStatus(err) != websocket.StatusMessageTooBig {
				t.Fatal(err)
			}
			break
		}
	}
}

func TestBadSaveRefused(t *testing.T) {
	path := filepath.Join(t.TempDir(), "world.db")
	s, _, err := openVillage(path)
	if err != nil {
		t.Fatal(err)
	}
	if err = s.Update(func(tx *bolt.Tx) error {
		return tx.Bucket(bucket).Put(key, []byte(`{"version":99,"slots":{},"ready_at":{}}`))
	}); err != nil {
		t.Fatal(err)
	}
	s.Close()
	if s, _, err := openVillage(path); err == nil {
		s.Close()
		t.Fatal("unsupported save accepted")
	}
	other := filepath.Join(t.TempDir(), "empty.db")
	if err := os.WriteFile(other, nil, 0600); err != nil {
		t.Fatal(err)
	}
	if s, _, err := openVillage(other); err == nil {
		s.Close()
		t.Fatal("empty save replaced")
	}
}

func TestSlowReaderDoesNotBlock(t *testing.T) {
	ctx, cancel := context.WithCancel(t.Context())
	defer cancel()
	p := peer{make(chan any, 1), cancel}
	p.send(1)
	p.send(2)
	if ctx.Err() == nil {
		t.Fatal("backlogged socket was not canceled")
	}
}

func TestUnresponsiveClientReleasesName(t *testing.T) {
	s, w, err := openVillage(filepath.Join(t.TempDir(), "heartbeat.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { s.Close() })
	h := newHub(w)
	h.heartbeat = 100 * time.Millisecond
	ts := httptest.NewServer(h)
	t.Cleanup(ts.Close)
	url := "ws" + strings.TrimPrefix(ts.URL, "http") + "/ws"
	silent := dial(t, url)
	silent.hello("Pip")
	// The client no longer polls and therefore cannot answer Ping.
	deadline := time.Now().Add(3 * time.Second)
	for len(h.slots) > 0 && time.Now().Before(deadline) {
		time.Sleep(10 * time.Millisecond)
	}
	if len(h.slots) > 0 {
		t.Fatal("heartbeat did not evict stalled peer")
	}
	resumed := dial(t, url)
	resumed.hello("Pip")
	ctx, cancel := context.WithCancel(t.Context())
	defer cancel()
	go h.run(ctx)
	resumed.until(func(r response) bool { return r.Tick >= 3 })
}

func TestCommandBudgetReportsReason(t *testing.T) {
	url, _ := village(t, filepath.Join(t.TempDir(), "rate.db"))
	c := dial(t, url)
	c.hello("Pip")
	for range 21 {
		c.send(`{"type":"stop"}`)
	}
	c.until(func(r response) bool { return r.Code == "rate" })
}
