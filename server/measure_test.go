package main

import (
	"encoding/json"
	"path/filepath"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

// Keep the actual supplies from the first story. Leave both workshop
// activities and both journeys for the connected client.
func earnMeasureSupplies(t *testing.T, w *game.World) {
	t.Helper()
	k, err := w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	defer w.Leave(k)
	now := time.Now().Add(-time.Hour)
	for _, cmd := range []game.Command{
		{Type: "accept", ID: "frame"},
		{Type: "gather", ID: "t1"},
		{Type: "gather", ID: "r1"},
		{Type: "complete", ID: "frame"},
		{Type: "move", Tile: game.Tile{X: 10, Y: 8}},
	} {
		if err := w.Order(k, cmd, now); err != nil {
			t.Fatal(err)
		}
		for range 40 {
			now = now.Add(game.Step)
			if out, err := w.Advance(now); err != nil || len(out) != 0 {
				t.Fatal(out, err)
			}
		}
		if e := w.Snapshot(k, now).Event; e != nil {
			if err := w.Order(k, game.Command{Type: "event_dismiss", ID: e.ID}, now); err != nil {
				t.Fatal(err)
			}
		}
	}
	if w.Snapshot(k, now).Inventory != (game.Inventory{Wood: 1, Ore: 1}) {
		t.Fatal("unexpected supplies")
	}
}

func TestLongMeasureV26(t *testing.T) {
	for _, accounts := range []bool{false, true} {
		path := filepath.Join(t.TempDir(), "tower.db")
		launch := economyVillage(t, path, accounts)
		db, w, err := openStore(path, accounts)
		if err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { db.Close() })
		earnMeasureSupplies(t, w)
		if err := db.Update(func(tx *bolt.Tx) error {
			b := tx.Bucket(db.village)
			var s game.Save
			if err := json.Unmarshal(b.Get(key), &s); err != nil {
				return err
			}
			s.Version = 26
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
		pip, other := join("Pip")
		pair := fern.withObserver(pip, &other)
		if len(start.Quests) != 10 || start.Quests[9].ID != "measure" || start.Quests[9].Status != "available" || other.Quests[9].Status != "locked" {
			t.Fatal("incorrect upgrade")
		}
		fern.send(`{"type":"accept","id":"measure"}`)
		pair(func(s response) bool { return s.Quests[9].Status == "active" })
		fern.send(`{"type":"complete","id":"measure","counts":{"tower":1,"bridge":1}}`)
		pair(func(s response) bool { return s.Code == "invalid" })
		for i, id := range []string{"board", "rivets"} {
			fern.send(`{"type":"craft","id":"` + id + `"}`)
			pair(func(s response) bool { return s.Quests[9].Objectives[i].Current == 1 })
		}
		fern.send(`{"type":"move","x":14,"y":8}`)
		pair(func(s response) bool { return s.Players[0].Tile == (game.Tile{X: 14, Y: 8}) })
		fern.send(`{"type":"run","enabled":true}`)
		fern.send(`{"type":"move","x":41,"y":11}`)
		cross := pair(func(s response) bool { return s.Quests[9].Objectives[2].Current == 1 })
		if cross.Players[0].Tile != (game.Tile{X: 16, Y: 8}) || cross.Quests[9].Objectives[3].Current != 0 {
			t.Fatal("bridge credit", cross.Players[0])
		}
		tower := pair(func(s response) bool { return s.Players[0].Tile == (game.Tile{X: 41, Y: 11}) })
		if tower.Quests[9].Objectives[3].Current != 1 || other.Quests[9].Status != "locked" || other.XP != (game.XP{}) || tower.XP.Navigation != 0 {
			t.Fatal("tower progress")
		}
		fern.conn.CloseNow()
		pip.conn.CloseNow()
		stop()
		join, stop = launch()
		fern, resumed := join("Fern")
		if resumed.XP != tower.XP || resumed.Inventory != tower.Inventory || resumed.Quests[9].Status != "active" || resumed.Players[0].Tile != tower.Players[0].Tile {
			t.Fatal("lost progress")
		}
		fern.send(`{"type":"complete","id":"measure"}`)
		done := fern.until(func(s response) bool { return s.Quests[9].Status == "complete" })
		want := start.XP
		want.Carpentry, want.Smithing, want.Navigation = 40, 40, 20
		if done.XP != want || done.Inventory != (game.Inventory{Board: 1, Rivets: 1}) {
			t.Fatal(done.XP, done.Inventory)
		}
		fern.conn.CloseNow()
		stop()
		join, stop = launch()
		fern, resumed = join("Fern")
		for _, cmd := range []string{"complete", "accept", "claim"} {
			fern.send(`{"type":"` + cmd + `","id":"measure"}`)
			fern.until(func(s response) bool { return s.Code == "invalid" })
		}
		last := fern.until(func(s response) bool { return s.Type == "state" })
		if resumed.XP != want || last.XP != want || last.Quests[9].Status != "complete" || last.Inventory != done.Inventory {
			t.Fatal("replayed story")
		}
		fern.conn.CloseNow()
		stop()
	}
}
