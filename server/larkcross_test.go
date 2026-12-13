package main

import (
	"encoding/json"
	"path/filepath"
	"slices"
	"testing"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

func TestLarkcrossMigrationAndReturn(t *testing.T) {
	for _, account := range []bool{false, true} {
		path := filepath.Join(t.TempDir(), "east.db")
		launch := economyVillage(t, path, account)
		db, w, err := openStore(path, account)
		if err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { db.Close() })
		earnWillowMarks(t, w, "Fern", 6, true)
		if err := db.Update(func(tx *bolt.Tx) error {
			b := tx.Bucket(db.village)
			var s game.Save
			if err := json.Unmarshal(b.Get(key), &s); err != nil {
				return err
			}
			s.Version = 25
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
		fern, start := join("Fern")
		pip, seen := join("Pip")
		pair := fern.withObserver(pip, &seen)
		if start.Map.Region != "bellwater" || start.Map.Width != 56 || !slices.Contains(start.Blocked, game.Tile{X: 41, Y: 12}) || len(start.Blocked) != 210 || start.Inventory.ReedStaff != 1 {
			t.Fatal("map or carried items", start.Map)
		}
		fern.send(`{"type":"run","enabled":true}`)
		fern.send(`{"type":"move","x":55,"y":8}`)
		cross := pair(func(r response) bool { return r.Players[0].X >= 33 })
		if cross.Map.Region != "larkcross" || seen.Map.Region != "bellwater" || seen.Players[0].Tile != cross.Players[0].Tile || !slices.Equal(seen.Blocked, cross.Blocked) {
			t.Fatal("regional preview diverged", cross.Map, seen.Map)
		}
		pair(func(r response) bool { return r.Players[0].X == 55 })
		fern.send(`{"type":"move","x":41,"y":11}`)
		tower := pair(func(r response) bool { return r.Players[0].Tile == (game.Tile{X: 41, Y: 11}) })
		if seen.Players[0].Tile != tower.Players[0].Tile || seen.Inventory != (game.Inventory{}) {
			t.Fatal("observer")
		}
		for _, msg := range []string{
			`{"type":"step","dx":0,"dy":1}`,
			`{"type":"move","x":33,"y":6}`,
			`{"type":"move","x":32,"y":5}`,
			`{"type":"move","x":36,"y":23}`,
		} {
			fern.send(msg)
			pair(func(r response) bool { return r.Code == "invalid" })
		}
		fern.conn.CloseNow()
		pip.conn.CloseNow()
		stop()
		join, stop = launch()
		fern, back := join("Fern")
		if back.Map.Region != "larkcross" || back.Players[0].Running || back.Players[0].Tile != tower.Players[0].Tile || back.Inventory != start.Inventory || back.XP != start.XP {
			t.Fatal("lost location, items or skills")
		}
		fern.send(`{"type":"move","x":32,"y":8}`)
		left := fern.until(func(r response) bool { return r.Players[0].Tile == (game.Tile{X: 32, Y: 8}) })
		if left.Map.Region != "bracken" || left.Map.Gate.Open || left.Map.HollowGate.Open || left.Map.SouthGate.Open {
			t.Fatal("unexpected gate opened")
		}
		fern.conn.CloseNow()
		stop()
	}
}
