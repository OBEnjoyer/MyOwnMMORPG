package main

import (
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
)

// Earn a staff using normal gathering and merchant orders. Leave it
// in the satchel unless the caller just wants the marks for shop QA.
func earnWillowMarks(t *testing.T, w *game.World, name string, logs int, takeStaff bool) {
	t.Helper()
	k, err := w.Join(name)
	if err != nil {
		t.Fatal(err)
	}
	defer w.Leave(k)
	now := time.Now().Add(-20 * time.Minute)
	act := func(cmd game.Command) {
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
	for range 2 {
		act(game.Command{Type: "gather", ID: "t1"})
	}
	for range logs {
		act(game.Command{Type: "gather", ID: "t4"})
	}
	for range logs {
		act(game.Command{Type: "sell", ID: "willow"})
	}
	want := game.Inventory{Wood: 2, Marks: logs * 2}
	if takeStaff {
		act(game.Command{Type: "buy", ID: "reed_staff"})
		want.ReedStaff = 1
		want.Marks -= 12
	}
	act(game.Command{Type: "move", Tile: game.Tile{X: 10, Y: 8}})
	s := w.Snapshot(k, now)
	if s.Inventory != want || s.XP != (game.XP{Woodcutting: 20 + logs*25}) || now.After(time.Now()) || s.Players[0].X != 10 || s.Players[0].Y != 8 {
		t.Fatal("shop preparation", s.Inventory, s.XP)
	}
}

func earnIdleStaff(t *testing.T, w *game.World) {
	t.Helper()
	earnWillowMarks(t, w, "Orla", 6, true)
}

func TestIdleStaff(t *testing.T) {
	w, err := game.New(game.NewSave(), func(s game.Save) error { return s.Validate() })
	if err != nil {
		t.Fatal(err)
	}
	earnIdleStaff(t, w)
}
