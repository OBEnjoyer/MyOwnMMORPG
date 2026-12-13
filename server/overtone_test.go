package main

import (
	"encoding/json"
	"path/filepath"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

// Keep the chart earned in the shoals. Make an inlay and engrave the
// other ingredient from scratch, leaving the fitting for the player.
func earnChordSupplies(t *testing.T, w *game.World) {
	t.Helper()
	earnHollow(t, w)
	k, err := w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	defer w.Leave(k)
	now := time.Now().Add(-18 * time.Minute)
	for _, cmd := range []game.Command{
		{Type: "gather", ID: "t1"}, {Type: "gather", ID: "r1"}, {Type: "craft", ID: "inlay"}, {Type: "craft", ID: "plate"},
		{Type: "move", Tile: game.Tile{X: 32, Y: 23}},
	} {
		if err := w.Order(k, cmd, now); err != nil {
			t.Fatal(cmd, err)
		}
		for range 72 {
			now = now.Add(game.Step)
			if notices, err := w.Advance(now); err != nil || len(notices) != 0 {
				t.Fatal(cmd, notices, err)
			}
		}
		if e := w.Snapshot(k, now).Event; e != nil {
			if err := w.Order(k, game.Command{Type: "event_dismiss", ID: e.ID}, now); err != nil {
				t.Fatal(err)
			}
		}
	}
	s := w.Snapshot(k, now)
	if s.Inventory.Plate != 1 || s.Inventory.Chart != 1 || s.Inventory.Bellwork != 0 || s.Quests[8].Status != "available" {
		t.Fatal("missing provisions")
	}
}

func earnCounter(t *testing.T, path string, accounts bool) {
	t.Helper()
	db, w, err := openStore(path, accounts)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	winWithCounter(t, w, time.Now())
}

func winWithCounter(t *testing.T, w *game.World, now time.Time) time.Time {
	t.Helper()
	k, err := w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	defer w.Leave(k)
	if err := w.Order(k, game.Command{Type: "engage", ID: "weaver"}, now); err != nil {
		t.Fatal(err)
	}
	for range 170 {
		now = now.Add(game.Step)
		if notices, err := w.Advance(now); err != nil || len(notices) != 0 {
			t.Fatal(notices, err)
		}
		r := w.Snapshot(k, now)
		if r.Inventory.Chitin == 1 {
			if r.Quests[8].Objectives[0].Current != 1 {
				t.Fatal("missing counter credit")
			}
			return now
		}
		m := r.Monsters[3]
		if m.Opponent == r.You && m.Recovery == 0 {
			move := "quick"
			if !m.Guarding && m.PulseIn <= m.GuardSteps {
				move = "ward"
			}
			if err := w.Order(k, game.Command{Type: "technique", ID: move}, now); err != nil {
				t.Fatal(err)
			}
		}
	}
	t.Fatal("no victory")
	return now
}

func TestOvertoneV22AndRestart(t *testing.T) {
	for _, accounts := range []bool{false, true} {
		path := filepath.Join(t.TempDir(), "village.db")
		launch := economyVillage(t, path, accounts)
		db, w, err := openStore(path, accounts)
		if err != nil {
			t.Fatal(err)
		}
		earnChordSupplies(t, w)
		err = db.Update(func(tx *bolt.Tx) error {
			b := tx.Bucket(db.village)
			var save game.Save
			if err := json.Unmarshal(b.Get(key), &save); err != nil {
				return err
			}
			save.Version = 22
			raw, err := json.Marshal(save)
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
		fern, initial := join("Fern")
		pip, other := join("Pip")
		if len(initial.Quests) != 11 || initial.Quests[8].ID != "overtone" || initial.Quests[8].Requires != "coldlight" || initial.Quests[8].Status != "available" || other.Quests[8].Status != "locked" {
			t.Fatal("eligibility")
		}
		pip.send(`{"type":"accept","id":"overtone"}`)
		pip.until(func(s response) bool { return s.Code == "invalid" })
		pip.conn.CloseNow()
		fern.send(`{"type":"accept","id":"overtone"}`)
		fern.until(func(s response) bool { return s.Quests[8].Status == "active" })
		fern.conn.CloseNow()
		stop()

		earnCounter(t, path, accounts)
		join, stop = launch()
		fern, mid := join("Fern")
		if mid.Quests[8].Objectives[0].Current != 1 || mid.Quests[8].Objectives[1].Current != 0 || mid.Quests[8].Status != "active" {
			t.Fatal("lost partial progress")
		}
		fern.send(`{"type":"complete","id":"overtone"}`)
		fern.until(func(s response) bool { return s.Code == "invalid" })
		fern.send(`{"type":"craft","id":"bellwork"}`)
		made := fern.until(func(s response) bool { return s.Inventory.Bellwork == 1 })
		if made.Inventory.Chart != 0 || made.Inventory.Plate != 0 || made.Quests[8].Objectives[1].Current != 1 {
			t.Fatal("fitting")
		}
		fern.send(`{"type":"complete","id":"overtone"}`)
		done := fern.until(func(s response) bool { return s.Quests[8].Status == "complete" })
		want := initial.XP
		want.Attack += 105
		want.Defence += 105
		want.Restoration += 80
		if done.XP != want || done.Inventory != made.Inventory {
			t.Fatal("wrong payout", done.XP, want)
		}
		fern.conn.CloseNow()
		stop()

		join, stop = launch()
		fern, back := join("Fern")
		if back.XP != want || back.Inventory != done.Inventory || back.Quests[8].Status != "complete" {
			t.Fatal("lost story")
		}
		for _, cmd := range []string{`{"type":"accept","id":"overtone"}`, `{"type":"complete","id":"overtone"}`} {
			fern.send(cmd)
			fern.until(func(s response) bool { return s.Code == "invalid" })
		}
		if after := fern.until(func(s response) bool { return s.Type == "state" }); after.XP != want {
			t.Fatal("replay")
		}
		fern.conn.CloseNow()
		pip, other = join("Pip")
		if other.XP != (game.XP{}) || other.Inventory != (game.Inventory{}) || other.Quests[8].Status != "locked" {
			t.Fatal("shared rewards")
		}
		pip.conn.CloseNow()
		stop()
	}
}
