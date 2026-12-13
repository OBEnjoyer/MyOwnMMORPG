package main

import (
	"encoding/json"
	"path/filepath"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

// Earn the materials, story, and Weaving level through server orders.
// Neither a rare roll nor help from another character is required.
func earnMantleSupplies(t *testing.T, w *game.World) {
	t.Helper()
	earnChordSupplies(t, w)
	k, err := w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	now := time.Now().Add(-16 * time.Minute)
	if err := w.Order(k, game.Command{Type: "accept", ID: "overtone"}, now); err != nil {
		t.Fatal(err)
	}
	w.Leave(k)
	now = winWithCounter(t, w, now)
	k, err = w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	defer w.Leave(k)
	act := func(kind, id string, ticks int) {
		t.Helper()
		if err := w.Order(k, game.Command{Type: kind, ID: id}, now); err != nil {
			t.Fatal(kind, id, err)
		}
		for range ticks {
			now = now.Add(game.Step)
			if out, err := w.Advance(now); err != nil || len(out) > 0 {
				t.Fatal(kind, id, err, out)
			}
		}
		if e := w.Snapshot(k, now).Event; e != nil {
			if err := w.Order(k, game.Command{Type: "event_dismiss", ID: e.ID}, now); err != nil {
				t.Fatal(err)
			}
		}
	}
	act("craft", "bellwork", 72)
	act("complete", "overtone", 1)
	for range 8 {
		act("forage", "herbs", 28)
		act("craft", "flax", 24)
		act("craft", "cloth", 24)
	}
	s := w.Snapshot(k, now)
	if s.Inventory.Chitin != 1 || s.Inventory.Bellwork != 1 || s.Inventory.Cloth != 8 || s.XP.Weaving != 180 || s.Quests[8].Status != "complete" || now.After(time.Now()) {
		t.Fatal("supplies", s.Inventory, s.XP)
	}
}

func TestMantleFromV23(t *testing.T) {
	for _, account := range []bool{false, true} {
		path := filepath.Join(t.TempDir(), "ward.db")
		launch := economyVillage(t, path, account)
		db, w, err := openStore(path, account)
		if err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { db.Close() })
		earnMantleSupplies(t, w)
		err = db.Update(func(tx *bolt.Tx) error {
			b := tx.Bucket(db.village)
			var s game.Save
			if err := json.Unmarshal(b.Get(key), &s); err != nil {
				return err
			}
			s.Version = 23
			raw, err := json.Marshal(s)
			if err != nil {
				return err
			}
			return b.Put(key, raw)
		})
		if err != nil {
			t.Fatal(err)
		}
		if err := db.Close(); err != nil {
			t.Fatal(err)
		}
		join, stop := launch()
		fern, s := join("Fern")
		pip, seen := join("Pip")
		pair := fern.withObserver(pip, &seen)
		fern.send(`{"type":"craft","id":"chime_mantle"}`)
		pair(func(r response) bool { return r.Players[0].CraftID == "chime_mantle" })
		if seen.Players[0].CraftID != "chime_mantle" {
			t.Fatal("unseen craft")
		}
		got := pair(func(r response) bool { return r.Inventory.ChimeMantle == 1 })
		want := s.Inventory
		want.Bellwork--
		want.Chitin--
		want.Cloth -= 2
		want.ChimeMantle++
		xp := s.XP
		xp.Weaving += 60
		if got.Inventory != want || got.XP != xp {
			t.Fatal("price or XP", got.Inventory, got.XP)
		}
		fern.send(`{"type":"equip","id":"chime_mantle"}`)
		pair(func(r response) bool { return r.Players[0].Gear.Cape == "chime_mantle" })
		if seen.Players[0].Gear.Cape != "chime_mantle" || seen.XP != (game.XP{}) || seen.Inventory != (game.Inventory{}) {
			t.Fatal("peer")
		}
		fern.conn.CloseNow()
		pip.conn.CloseNow()
		stop()
		join, stop = launch()
		fern, back := join("Fern")
		want.ChimeMantle = 0
		if back.Inventory != want || back.XP != xp || back.Players[0].Gear.Cape != "chime_mantle" || back.Quests[8].Status != "complete" {
			t.Fatal("restore")
		}
		fern.send(`{"type":"complete","id":"overtone"}`)
		fern.until(func(r response) bool { return r.Code == "invalid" })
		fern.conn.CloseNow()
		stop()
	}
}
