package main

import (
	"encoding/json"
	"path/filepath"
	"testing"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

// Earn precisely 54 marks through repeatable practice alone. The same
// route prepares the shop screen in the two-client equipment test.
func earnRainMarks(t *testing.T, w *game.World) {
	t.Helper()
	earnWillowMarks(t, w, "Fern", 27, false)
}
func TestRainchordFromV24(t *testing.T) {
	for _, account := range []bool{false, true} {
		path := filepath.Join(t.TempDir(), "notes.db")
		launch := economyVillage(t, path, account)
		db, w, err := openStore(path, account)
		if err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { db.Close() })
		earnRainMarks(t, w)
		if err := db.Update(func(tx *bolt.Tx) error {
			b := tx.Bucket(db.village)
			var s game.Save
			if err := json.Unmarshal(b.Get(key), &s); err != nil {
				return err
			}
			s.Version = 24
			raw, err := json.Marshal(s)
			if err != nil {
				return err
			}
			return b.Put(key, raw)
		}); err != nil {
			t.Fatal(err)
		}
		if err := db.Close(); err != nil {
			t.Fatal(err)
		}
		join, stop := launch()
		fern, first := join("Fern")
		pip, seen := join("Pip")
		pair := fern.withObserver(pip, &seen)
		if first.Inventory.Marks != 54 {
			t.Fatal("wrong marks after migration")
		}
		fern.send(`{"type":"buy","id":"rain_staff","price":1}`)
		fern.until(func(s response) bool { return s.Code == "invalid" })
		fern.send(`{"type":"buy","id":"rain_staff"}`)
		bought := pair(func(s response) bool { return s.Inventory.RainStaff == 1 })
		if bought.Inventory.Marks != 0 || bought.XP != first.XP {
			t.Fatal("wrong cost")
		}
		fern.send(`{"type":"equip","id":"rain_staff"}`)
		worn := pair(func(s response) bool { return s.Players[0].Gear.Hand == "rain_staff" })
		if seen.Players[0].Gear.Hand != "rain_staff" || seen.Inventory != (game.Inventory{}) || seen.XP != (game.XP{}) {
			t.Fatal("observer state")
		}
		fern.send(`{"type":"engage","id":"mire"}`)
		pair(func(s response) bool { return s.Monsters[1].Phase == "duel" })
		fern.send(`{"type":"technique","id":"spark"}`)
		pair(func(s response) bool { return s.Monsters[1].RainNotes == 1 })
		if seen.Monsters[1].RainNotes != 1 || seen.Monsters[1].HP != 26 {
			t.Fatal("first spark")
		}
		fern.conn.CloseNow()
		pip.conn.CloseNow()
		stop()
		join, stop = launch()
		fern, back := join("Fern")
		if back.Inventory != worn.Inventory || back.XP != first.XP || back.Players[0].Gear != worn.Players[0].Gear || back.Monsters[1].RainNotes != 0 || back.Monsters[1].Phase != "ready" {
			t.Fatal("restart")
		}
		fern.conn.CloseNow()
		stop()
	}
}
