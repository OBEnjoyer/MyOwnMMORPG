package main

import (
	"encoding/json"
	"path/filepath"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

// Play through the survey. Keep every ingredient for the new journey.
// The rendered player must still accept the story and do all four jobs.
func earnSoundingSupplies(t *testing.T, w *game.World) {
	t.Helper()
	k, err := w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	defer w.Leave(k)
	now := time.Now().Add(-time.Hour)
	do := func(kind, id string) {
		t.Helper()
		if err := w.Order(k, game.Command{Type: kind, ID: id}, now); err != nil {
			t.Fatal(kind, id, err)
		}
		for range 64 {
			now = now.Add(game.Step)
			if out, err := w.Advance(now); err != nil || len(out) > 0 {
				t.Fatal(out, err)
			}
		}
		if e := w.Snapshot(k, now).Event; e != nil {
			if err := w.Order(k, game.Command{Type: "event_dismiss", ID: e.ID}, now); err != nil {
				t.Fatal(err)
			}
		}
	}
	do("accept", "frame")
	do("gather", "t1")
	do("gather", "r1")
	do("complete", "frame")
	do("accept", "survey")
	do("forage", "herbs")
	do("fish", "pool")
	do("complete", "survey")
	do("forage", "herbs")
	s := w.Snapshot(k, now)
	if s.Inventory != (game.Inventory{Wood: 1, Ore: 1, Fish: 1, Herbs: 2}) || s.Quests[6].ID != "soundings" || s.Quests[6].Status != "available" {
		t.Fatal("missing provisions")
	}
}

func TestSoundingsV18(t *testing.T) {
	t.Run("local", func(t *testing.T) { soundingsRestart(t, false) })
	t.Run("account", func(t *testing.T) { soundingsRestart(t, true) })
}

func soundingsRestart(t *testing.T, account bool) {
	path := filepath.Join(t.TempDir(), "village.db")
	launch := economyVillage(t, path, account)
	db, w, err := openStore(path, account)
	if err != nil {
		t.Fatal(err)
	}
	earnSoundingSupplies(t, w)
	err = db.Update(func(tx *bolt.Tx) error {
		b := tx.Bucket(db.village)
		var s game.Save
		if err := json.Unmarshal(b.Get(key), &s); err != nil {
			return err
		}
		s.Version = 18
		c := s.Slots["fern"]
		c.Wardrobe = game.Wardrobe{Madder: true, Selected: "madder"}
		c.Bank = game.Bank{Revision: 2, Items: game.Inventory{Marks: 6}}
		s.Slots["fern"] = c
		raw, err := json.Marshal(s)
		if err != nil {
			return err
		}
		return b.Put(key, raw)
	})
	db.Close()
	if err != nil {
		t.Fatal(err)
	}
	join, stop := launch()
	f, start := join("Fern")
	p, seen := join("Pip")
	paired := f.withObserver(p, &seen)
	if start.Players[0].Dye != "madder" || start.Bank.Items.Marks != 6 || start.Quests[6].Status != "available" || start.Quests[1].Status != "complete" || seen.Quests[6].Status != "locked" {
		t.Fatal("migration")
	}
	f.send(`{"type":"accept","id":"soundings"}`)
	paired(func(r response) bool { return r.Quests[6].Status == "active" })
	for _, id := range []string{"stew", "flax", "cloth", "board", "rivets", "skiff", "chart"} {
		f.send(`{"type":"craft","id":"` + id + `"}`)
		paired(func(r response) bool { return r.Players[0].Action != "idle" })
		paired(func(r response) bool { return r.Players[0].Action == "idle" })
	}
	f.conn.CloseNow()
	p.conn.CloseNow()
	stop()
	join, stop = launch()
	f, mid := join("Fern")
	if mid.Map.SouthGate.Open || mid.Quests[6].Status != "active" || mid.Quests[6].Objectives[2].Current != 1 || mid.Inventory.Chart != 1 || mid.Inventory.Skiff != 1 || mid.Inventory.Stew != 0 || mid.Bank != start.Bank {
		t.Fatal("progress across restart")
	}
	f.send(`{"type":"engage","id":"mire"}`)
	// Act only on the next free action tick. Ignore queued snapshots
	// until a recovery frame acknowledges the command.
	pending := false
	won := f.until(func(r response) bool {
		if r.Inventory.Peat == 1 {
			return true
		}
		for _, m := range r.Monsters {
			if m.ID != "mire" || m.Opponent != r.You {
				continue
			}
			if m.Recovery != 0 {
				pending = false
				continue
			}
			if pending {
				continue
			}
			if !m.Guarding && m.PulseIn <= m.GuardSteps {
				f.send(`{"type":"technique","id":"ward"}`)
			} else {
				f.send(`{"type":"technique","id":"spark"}`)
			}
			pending = true
		}
		return false
	})
	f.send(`{"type":"complete","id":"soundings"}`)
	done := f.until(func(r response) bool { return r.Quests[6].Status == "complete" })
	if !done.Map.SouthGate.Open || done.Map.Gate.Open {
		t.Fatal("wrong story gate")
	}
	if done.XP.Cooking != 35 || done.XP.Boatbuilding != 65 || done.XP.Navigation != 60 || done.XP.Defence != 25 || done.XP.Magic != 25 || done.Inventory != won.Inventory {
		t.Fatal("wrong awards", done.XP)
	}
	f.conn.CloseNow()
	stop()
	join, stop = launch()
	f, back := join("Fern")
	p, seen = join("Pip")
	if back.Bank != start.Bank || back.Players[0].Dye != "madder" || back.Inventory != done.Inventory || back.XP != done.XP || back.Quests[6].Status != "complete" || seen.Quests[6].Status != "locked" || seen.XP != (game.XP{}) {
		t.Fatal("persistence or character isolation")
	}
	for _, cmd := range []string{`{"type":"accept","id":"soundings"}`, `{"type":"complete","id":"soundings"}`} {
		f.send(cmd)
		f.until(func(r response) bool { return r.Code == "invalid" })
	}
	if next := f.until(func(r response) bool { return r.Type == "state" }); next.XP != done.XP || next.Inventory != done.Inventory {
		t.Fatal("duplicate reward")
	}
	paired = f.withObserver(p, &seen)
	p.send(`{"type":"move","x":15,"y":23}`)
	p.until(func(r response) bool { return r.Code == "invalid" })
	f.send(`{"type":"move","x":21,"y":23}`)
	onBridge := paired(func(r response) bool { return r.Players[0].Tile == (game.Tile{X: 15, Y: 23}) })
	if onBridge.Map.Region != "lowmere" || !onBridge.Map.SouthGate.Open || seen.Map.SouthGate.Open || seen.Map.Region != "bellwater" {
		t.Fatal("different gate entitlements")
	}
	paired(func(r response) bool { return r.Players[0].Tile == (game.Tile{X: 21, Y: 23}) })
	f.conn.CloseNow()
	p.conn.CloseNow()
	stop()
	join, _ = launch()
	f, resumed := join("Fern")
	if resumed.Map.Region != "lowmere" || resumed.Players[0].Tile != (game.Tile{X: 21, Y: 23}) || resumed.XP != done.XP || resumed.Inventory != done.Inventory {
		t.Fatal("lost southern progress")
	}
	f.send(`{"type":"move","x":10,"y":8}`)
	f.until(func(r response) bool {
		return r.Players[0].Tile == (game.Tile{X: 10, Y: 8}) && r.Map.Region == "bellwater"
	})
	f.conn.CloseNow()
}
