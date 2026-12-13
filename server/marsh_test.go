package main

import (
	"encoding/json"
	"path/filepath"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

// Earn the gate and all four ranks through ordinary play. Neither XP
// nor a quest completion needs to be injected for a rendered test.
func earnMarshRanks(t *testing.T, w *game.World) {
	t.Helper()
	earnLowmere(t, w)
	k, err := w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	defer w.Leave(k)
	now := time.Now().Add(-30 * time.Minute)
	perform := func(cmd game.Command) {
		t.Helper()
		if err := w.Order(k, cmd, now); err != nil {
			t.Fatal(cmd, err)
		}
		for range 64 {
			now = now.Add(game.Step)
			if out, err := w.Advance(now); err != nil || len(out) > 0 {
				t.Fatal(cmd, out, err)
			}
		}
		if e := w.Snapshot(k, now).Event; e != nil {
			if err := w.Order(k, game.Command{Type: "event_dismiss", ID: e.ID}, now); err != nil {
				t.Fatal(err)
			}
		}
	}
	for _, cmd := range []game.Command{
		{Type: "gather", ID: "t4"}, {Type: "gather", ID: "r4"}, {Type: "fish", ID: "pool2"}, {Type: "forage", ID: "herbs2"},
	} {
		for range 7 {
			perform(cmd)
		}
	}
	perform(game.Command{Type: "move", Tile: game.Tile{X: 10, Y: 23}})
	s := w.Snapshot(k, now)
	if s.Map.Region != "lowmere" || s.XP.Woodcutting != 195 || s.XP.Mining != 195 || s.XP.Fishing != 200 || s.XP.Foraging != 210 {
		t.Fatal("training", s.XP)
	}
}

func TestMarshV20(t *testing.T) {
	for _, account := range []bool{false, true} {
		path := filepath.Join(t.TempDir(), "before.db")
		launch := economyVillage(t, path, account)
		db, w, err := openStore(path, account)
		if err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { db.Close() })
		earnMarshRanks(t, w)
		// The old yew tile was bare ground in format 20.
		err = db.Update(func(tx *bolt.Tx) error {
			b := tx.Bucket(db.village)
			var s game.Save
			if err := json.Unmarshal(b.Get(key), &s); err != nil {
				return err
			}
			s.Version = 20
			c := s.Slots["fern"]
			c.Tile = game.Tile{X: 5, Y: 20}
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
		p, other := join("Pip")
		if start.Players[0].Tile != (game.Tile{X: 6, Y: 20}) || !start.Map.SouthGate.Open || start.Map.Gate.Open || other.Map.SouthGate.Open {
			t.Fatal("new position or access")
		}
		paired := f.withObserver(p, &other)
		if len(start.Quests) != 11 || start.Quests[7].Status != "available" || other.Quests[7].Status != "locked" {
			t.Fatal("quest upgrade")
		}
		f.send(`{"type":"accept","id":"coldlight"}`)
		paired(func(s response) bool { return s.Quests[7].Status == "active" })
		f.send(`{"type":"run","enabled":true}`)
		f.send(`{"type":"gather","id":"t6"}`)
		paired(func(s response) bool { return s.Inventory.Yew == 1 })
		f.send(`{"type":"forage","id":"herbs4"}`)
		paired(func(s response) bool { return s.Inventory.Myrtle == 1 })
		f.send(`{"type":"fish","id":"pool4"}`)
		paired(func(s response) bool { return s.Inventory.Eel == 1 })
		f.send(`{"type":"gather","id":"r6"}`)
		won := paired(func(s response) bool { return s.Inventory.Shale == 1 })
		bag, xp := start.Inventory, start.XP
		bag.Yew, bag.Myrtle, bag.Eel, bag.Shale = 1, 1, 1, 1
		xp.Woodcutting += 70
		xp.Mining += 70
		xp.Foraging += 70
		xp.Fishing += 70
		if won.Inventory != bag || won.XP != xp || other.Inventory != (game.Inventory{}) || other.XP != (game.XP{}) || other.Map.SouthGate.Open {
			t.Fatal("incorrect or shared rewards")
		}
		f.conn.CloseNow()
		p.conn.CloseNow()
		stop()
		join, stop = launch()
		f, back := join("Fern")
		if back.Inventory != bag || back.XP != xp || back.Players[0].Tile != won.Players[0].Tile || back.Nodes[11].Ready || back.Quests[7].Status != "active" {
			t.Fatal("lost items, skill XP, position or cooldown")
		}
		f.send(`{"type":"gather","id":"r6"}`)
		f.until(func(r response) bool { return r.Code == "invalid" })
		f.send(`{"type":"sell","id":"shale"}`)
		sale := f.until(func(r response) bool { return r.Inventory.Marks == 8 })
		bag.Marks, bag.Shale = 8, 0
		if sale.Inventory != bag || sale.XP != xp || sale.Map.Region != "bellwater" {
			t.Fatal("sale", sale.Inventory)
		}
		f.send(`{"type":"complete","id":"coldlight"}`)
		done := f.until(func(r response) bool { return r.Quests[7].Status == "complete" })
		xp.Woodcutting += 70
		xp.Mining += 70
		xp.Foraging += 70
		xp.Fishing += 70
		if done.XP != xp || done.Inventory != bag {
			t.Fatal("quest award")
		}
		f.conn.CloseNow()
		stop()
		join, stop = launch()
		f, restored := join("Fern")
		if restored.XP != xp || restored.Inventory != bag || restored.Quests[7].Status != "complete" {
			t.Fatal("lost claim")
		}
		f.send(`{"type":"accept","id":"coldlight"}`)
		f.until(func(r response) bool { return r.Code == "invalid" })
		f.send(`{"type":"complete","id":"coldlight"}`)
		f.until(func(r response) bool { return r.Code == "invalid" })
		if after := f.until(func(r response) bool { return r.Type == "state" }); after.XP != xp {
			t.Fatal("duplicate claim")
		}
		f.conn.CloseNow()
		stop()
	}
}
