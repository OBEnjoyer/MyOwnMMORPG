package main

import (
	"encoding/json"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

// A completed format 21 story grants admission without a second claim.
func earnHollow(t *testing.T, w *game.World) {
	t.Helper()
	earnMarshRanks(t, w)
	k, err := w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	defer w.Leave(k)
	now := time.Now().Add(-21 * time.Minute)
	for _, cmd := range []game.Command{
		{Type: "accept", ID: "coldlight"},
		{Type: "gather", ID: "t6"}, {Type: "forage", ID: "herbs4"}, {Type: "fish", ID: "pool4"}, {Type: "gather", ID: "r6"},
		{Type: "complete", ID: "coldlight"}, {Type: "move", Tile: game.Tile{X: 32, Y: 23}},
	} {
		if err := w.Order(k, cmd, now); err != nil {
			t.Fatal(cmd, err)
		}
		for range 64 {
			now = now.Add(game.Step)
			if out, err := w.Advance(now); err != nil || len(out) > 0 {
				t.Fatal(cmd, err, out)
			}
		}
		if e := w.Snapshot(k, now).Event; e != nil {
			if err := w.Order(k, game.Command{Type: "event_dismiss", ID: e.ID}, now); err != nil {
				t.Fatal(err)
			}
		}
	}
	if s := w.Snapshot(k, now); s.XP.Fishing != 340 || s.Map.Gate.Open || !s.Map.HollowGate.Open {
		t.Fatal("missing access", s.XP, s.Map)
	}
}

func hollowLegacy(t *testing.T, path string, accounts bool) {
	t.Helper()
	db, w, err := openStore(path, accounts)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	earnHollow(t, w)
	err = db.Update(func(tx *bolt.Tx) error {
		b := tx.Bucket(db.village)
		var s game.Save
		if err := json.Unmarshal(b.Get(key), &s); err != nil {
			return err
		}
		s.Version = 21
		raw, err := json.Marshal(s)
		if err != nil {
			return err
		}
		return b.Put(key, raw)
	})
	if err != nil {
		t.Fatal(err)
	}
}

func TestHollowAccountAccessAndRestart(t *testing.T) {
	path := filepath.Join(t.TempDir(), "village.db")
	launch := economyVillage(t, path, true)
	hollowLegacy(t, path, true)
	join, stop := launch()
	f, s := join("Fern")
	p, seen := join("Pip")
	if !s.Map.HollowGate.Open || s.Map.Gate.Open || s.Monsters[3].Locked || seen.Map.HollowGate.Open || !seen.Monsters[3].Locked {
		t.Fatal("different gate access")
	}
	p.send(`{"type":"engage","id":"weaver"}`)
	p.until(func(s response) bool { return s.Code == "invalid" })
	f.send(`{"type":"complete","id":"coldlight"}`)
	f.until(func(r response) bool { return r.Code == "invalid" })
	paired := f.withObserver(p, &seen)
	f.send(`{"type":"run","enabled":true}`)
	f.send(`{"type":"step","dx":1,"dy":0}`)
	after := paired(func(r response) bool { return r.Players[0].X == 34 })
	if after.Map.Region != "hollow" || seen.Map.Region != "bellwater" || seen.Players[0].Tile != after.Players[0].Tile || after.XP != s.XP {
		t.Fatal("crossing", after.Map)
	}
	f.send(`{"type":"engage","id":"weaver"}`)
	duel := paired(func(r response) bool { return r.Monsters[3].Opponent == "Fern" })
	if seen.Monsters[3].Opponent != "Fern" || !seen.Monsters[3].Locked || seen.XP != (game.XP{}) {
		t.Fatal("spectator access")
	}
	f.conn.CloseNow()
	p.conn.CloseNow()
	stop()
	join, stop = launch()
	f, back := join("Fern")
	if back.Players[0].Tile != duel.Players[0].Tile || back.Map.Region != "hollow" || back.XP != s.XP || back.Inventory != s.Inventory || back.Monsters[3].Phase != "ready" || back.Monsters[3].WardChain != 0 {
		t.Fatal("unearned reward or stale duel")
	}
	f.send(`{"type":"move","x":10,"y":8}`)
	f.until(func(r response) bool {
		return r.Players[0].Tile == (game.Tile{X: 10, Y: 8}) && r.Map.Region == "bellwater"
	})
	f.conn.CloseNow()
	stop()
}

func TestHollowV21AndCairnweaver(t *testing.T) {
	path := filepath.Join(t.TempDir(), "village.db")
	hollowLegacy(t, path, false)
	db, w, err := openVillage(path)
	if err != nil {
		t.Fatal(err)
	}
	h := newHub(w)
	ts := httptest.NewServer(h)
	url := "ws" + strings.TrimPrefix(ts.URL, "http") + "/ws"
	stop := runVillageAt(t, db, h, ts, 50*time.Millisecond)
	f := dial(t, url)
	s := f.hello("Fern")
	if s.Map.HollowGate.ID != "hollow" || !s.Map.HollowGate.Open || s.Quests[7].Status != "complete" || s.Monsters[3].Requires != "coldlight" || s.Monsters[3].Common != "chitin" || s.Monsters[3].Rare != "star_opal" || s.Monsters[3].RareOneIn != 625 {
		t.Fatal("eligibility or odds")
	}
	f.send(`{"type":"engage","id":"weaver"}`)
	r := f.until(func(r response) bool { return r.Monsters[3].Opponent == "Fern" })
	counts := map[string]int{}
	sawChain := false
	for ticks := 0; ticks < 160 && r.Monsters[3].Phase == "duel"; ticks++ {
		m := r.Monsters[3]
		counts[m.Rhythm] = m.PulseSteps
		sawChain = sawChain || m.WardChain == 3
		if r.Inventory != s.Inventory || r.XP != s.XP {
			t.Fatal("early awards")
		}
		if m.Recovery == 0 {
			if !m.Guarding && m.PulseIn <= m.GuardSteps {
				f.send(`{"type":"technique","id":"ward"}`)
			} else {
				f.send(`{"type":"technique","id":"quick"}`)
			}
		}
		r = f.until(func(next response) bool { return next.Tick > r.Tick })
	}
	xp := s.XP
	xp.Defence += 65
	xp.Attack += 65
	if !sawChain || counts["toll"] != 12 || counts["echo"] != 7 || counts["aftertone"] != 6 || r.XP != xp || r.Inventory.Chitin != 1 || r.Monsters[3].Phase != "rest" {
		t.Fatal("victory", counts, r.XP, r.Monsters[3])
	}
	f.conn.CloseNow()
	stop()
	url, _ = village(t, path)
	f = dial(t, url)
	back := f.hello("Fern")
	if back.Map.Region != "hollow" || back.Inventory != r.Inventory || back.XP != xp || back.Monsters[3].Phase != "rest" {
		t.Fatal("lost rewards, location or rest")
	}
	f.send(`{"type":"sell","id":"chitin"}`)
	sold := f.until(func(r response) bool { return r.Inventory.Marks == 18 })
	if sold.Inventory.Chitin != 0 || sold.Map.Region != "bellwater" || sold.XP != xp {
		t.Fatal("sale")
	}
}
