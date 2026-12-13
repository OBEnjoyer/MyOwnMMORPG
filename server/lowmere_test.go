package main

import (
	"encoding/json"
	"path/filepath"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

// This journey is earned from an empty satchel. Leave the character at
// the village approach so the running client can enter from the north.
func earnLowmere(t *testing.T, w *game.World) {
	t.Helper()
	earnSoundingSupplies(t, w)
	k, err := w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	defer w.Leave(k)
	now := time.Now().Add(-45 * time.Minute)
	order := func(kind, id string) {
		t.Helper()
		cmd := game.Command{Type: kind, ID: id}
		if kind == "move" {
			cmd.Tile = game.Tile{X: 10, Y: 15}
		}
		if err := w.Order(k, cmd, now); err != nil {
			t.Fatal(kind, id, err)
		}
	}
	tick := func() {
		t.Helper()
		now = now.Add(game.Step)
		if notices, err := w.Advance(now); err != nil || len(notices) != 0 {
			t.Fatal(err, notices)
		}
	}
	order("accept", "soundings")
	for _, id := range []string{"stew", "flax", "cloth", "board", "rivets", "skiff", "chart"} {
		order("craft", id)
		for range 64 {
			tick()
		}
	}
	order("engage", "mire")
	for range 100 {
		tick()
		s := w.Snapshot(k, now)
		if s.Inventory.Peat == 1 {
			break
		}
		for _, m := range s.Monsters {
			if m.ID == "mire" && m.Opponent == s.You && m.Recovery == 0 {
				if m.PulseIn <= m.GuardSteps && !m.Guarding {
					order("technique", "ward")
				} else {
					order("technique", "spark")
				}
			}
		}
	}
	order("complete", "soundings")
	order("move", "")
	for range 64 {
		tick()
	}
	s := w.Snapshot(k, now)
	if s.Event != nil {
		order("event_dismiss", s.Event.ID)
	}
	if s.Map.Gate.Open || !s.Map.SouthGate.Open || s.Players[0].Tile != (game.Tile{X: 10, Y: 15}) || s.XP.Navigation != 60 || s.Inventory.Chart != 1 || s.Inventory.Skiff != 1 {
		t.Fatal("supplies or access")
	}
}

// A player who completed the story before the basin existed receives
// the route without claiming the quest or its three XP rewards again.
func TestLowmereV19(t *testing.T) {
	for _, account := range []bool{false, true} {
		path := filepath.Join(t.TempDir(), "before.db")
		launch := economyVillage(t, path, account)
		db, w, err := openStore(path, account)
		if err != nil {
			t.Fatal(err)
		}
		earnLowmere(t, w)
		err = db.Update(func(tx *bolt.Tx) error {
			b := tx.Bucket(db.village)
			var s game.Save
			if err := json.Unmarshal(b.Get(key), &s); err != nil {
				return err
			}
			s.Version = 19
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
		f, first := join("Fern")
		if !first.Map.SouthGate.Open || first.Map.Gate.Open || first.XP.Navigation != 60 || first.XP.Cooking != 35 || first.XP.Boatbuilding != 65 || first.Quests[6].Status != "complete" {
			t.Fatal("eligibility on upgrade")
		}
		f.send(`{"type":"complete","id":"soundings"}`)
		f.until(func(r response) bool { return r.Code == "invalid" })
		f.send(`{"type":"step","dx":0,"dy":1}`)
		f.until(func(r response) bool { return r.Players[0].Y == 16 })
		f.send(`{"type":"step","dx":0,"dy":1}`)
		f.until(func(r response) bool { return r.Players[0].Tile == r.Map.SouthGate.Tile })
		f.conn.CloseNow()
		stop()
		join, stop = launch()
		f, back := join("Fern")
		if back.Players[0].Tile != first.Map.SouthGate.Tile || back.XP != first.XP || back.Inventory != first.Inventory {
			t.Fatal("restart on entrance")
		}
		f.send(`{"type":"run","enabled":true}`)
		f.send(`{"type":"step","dx":0,"dy":1}`)
		f.until(func(r response) bool { return r.Players[0].Y == 19 && r.Map.Region == "lowmere" })
		f.conn.CloseNow()
		stop()
	}
}
