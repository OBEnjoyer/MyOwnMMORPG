package main

import (
	"encoding/json"
	"path/filepath"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

// Start with no items. Use the same steps as the earlier playthroughs, then
// train carpentry and engraving and collect everything for both patterns.
func earnRidgeSupplies(t *testing.T, w *game.World) {
	t.Helper()
	prepareVeilfin(t, w)
	k, err := w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	defer w.Leave(k)
	now := time.Now().Add(-15 * time.Minute)
	order := func(kind, id string) {
		t.Helper()
		if err := w.Order(k, game.Command{Type: kind, ID: id}, now); err != nil {
			t.Fatalf("%s %s: %v", kind, id, err)
		}
	}
	step := func(n int) {
		t.Helper()
		for range n {
			now = now.Add(game.Step)
			if out, err := w.Advance(now); err != nil || len(out) > 0 {
				t.Fatalf("simulation %v %v", out, err)
			}
		}
	}
	do := func(kind, id string) {
		t.Helper()
		order(kind, id)
		step(64)
		if e := w.Snapshot(k, now).Event; e != nil {
			order("event_dismiss", e.ID)
		}
	}
	order("engage", "veil")
	for range 180 {
		step(1)
		m := w.Snapshot(k, now).Monsters[2]
		if m.Phase == "rest" {
			break
		}
		if m.Opponent == "Fern" && m.Recovery == 0 {
			if m.PulseIn > m.GuardSteps {
				order("technique", "spark")
			} else if !m.Guarding {
				order("technique", "ward")
			}
		}
	}
	do("complete", "thread")
	do("gather", "r5")
	do("gather", "t5")
	for range 6 {
		do("gather", "t1")
		do("craft", "board")
	}
	for range 4 {
		do("gather", "t1")
		do("gather", "r1")
		do("craft", "inlay")
		do("craft", "plate")
	}
	do("gather", "r1")
	do("craft", "rivets")
	s := w.Snapshot(k, now)
	b := s.Inventory
	if b.Plate != 4 || b.Rowan != 2 || b.Heather != 1 || b.Rivets != 1 || b.Sunstone != 1 || b.VeilScale != 1 || s.XP.Carpentry != 90 || s.XP.Engraving != 80 {
		t.Fatal("route did not earn supplies", b, s.XP)
	}
}

func TestRidgePatternsFromScratchAndRestart(t *testing.T) {
	path := filepath.Join(t.TempDir(), "gear.db")
	// Keep all five earned stories and materials. Write a version 15
	// character with neither of the new equipment slots.
	var old game.Character
	func() {
		db, w, err := openVillage(path)
		if err != nil {
			t.Fatal(err)
		}
		defer db.Close()
		earnRidgeSupplies(t, w)
		err = db.Update(func(tx *bolt.Tx) error {
			b := tx.Bucket(bucket)
			var saved game.Save
			if err := json.Unmarshal(b.Get(key), &saved); err != nil {
				return err
			}
			old = saved.Slots["fern"]
			saved.Version = 15
			raw, err := json.Marshal(saved)
			if err != nil {
				return err
			}
			return b.Put(key, raw)
		})
		if err != nil {
			t.Fatal(err)
		}
	}()
	url, stop := village(t, path)
	fern, pip := dial(t, url), dial(t, url)
	a := fern.hello("Fern")
	if a.Inventory != old.Inventory || a.XP != old.XP || a.Players[0].Tile != old.Tile ||
		a.Players[0].Gear.Head != "" || a.Players[0].Gear.Shield != "" || a.Players[0].Gear.Trinket != "badge" {
		t.Fatal("lost progress or granted gear on migration")
	}
	for _, q := range a.Quests[:5] {
		if q.Status != "complete" {
			t.Fatal("lost quest", q.ID)
		}
	}
	seen := pip.hello("Pip")
	paired := fern.withObserver(pip, &seen)
	for _, id := range []string{"dusk_circlet", "bracken_guard"} {
		fern.send(`{"type":"craft","id":"` + id + `"}`)
		paired(func(r response) bool { return r.Inventory.DuskCirclet == 1 || r.Inventory.BrackenGuard == 1 })
		fern.send(`{"type":"equip","id":"` + id + `"}`)
		a = paired(func(r response) bool { g := r.Players[0].Gear; return g.Head == id || g.Shield == id })
		if seen.Players[0].Gear != a.Players[0].Gear || seen.Inventory != (game.Inventory{}) {
			t.Fatal("witness")
		}
		fern.send(`{"type":"craft","id":"` + id + `"}`)
		fern.until(func(r response) bool { return r.Code == "invalid" })
	}
	if a.XP.Carpentry != 135 || a.XP.Engraving != 125 || a.Inventory.Plate != 3 || a.Inventory.Heather != 0 || a.Inventory.Sunstone != 0 || a.Inventory.Rowan != 0 || a.Inventory.Rivets != 0 || a.Inventory.VeilScale != 0 {
		t.Fatal("bad settlement", a.XP, a.Inventory)
	}
	fern.conn.CloseNow()
	pip.conn.CloseNow()
	stop()
	url, _ = village(t, path)
	fern = dial(t, url)
	back := fern.hello("Fern")
	if back.Players[0].Gear != a.Players[0].Gear || back.XP != a.XP || back.Inventory != a.Inventory || back.Quests[4].Status != "complete" {
		t.Fatal("bad reload")
	}
}
