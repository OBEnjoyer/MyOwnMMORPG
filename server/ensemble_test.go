package main

import (
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
)

// Put the busiest encounter strip through a real duel. Start with the
// mantle route, then earn the remaining equipment on the same character.
func earnEnsemble(t *testing.T, w *game.World) {
	t.Helper()
	earnMantleSupplies(t, w)
	k, err := w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	defer w.Leave(k)
	now := time.Now().Add(-12 * time.Minute)
	submit := func(cmd game.Command) {
		t.Helper()
		if err := w.Order(k, cmd, now); err != nil {
			t.Fatal(cmd, err)
		}
	}
	step := func(n int) {
		t.Helper()
		for range n {
			now = now.Add(game.Step)
			if out, err := w.Advance(now); err != nil || len(out) != 0 {
				t.Fatal(err, out)
			}
		}
	}
	do := func(kind, id string) {
		t.Helper()
		submit(game.Command{Type: kind, ID: id})
		step(44)
		if e := w.Snapshot(k, now).Event; e != nil {
			submit(game.Command{Type: "event_dismiss", ID: e.ID})
		}
	}
	win := func(index int, id string) {
		t.Helper()
		submit(game.Command{Type: "engage", ID: id})
		for range 180 {
			step(1)
			m := w.Snapshot(k, now).Monsters[index]
			if m.Phase == "rest" {
				return
			}
			if m.Opponent == "Fern" && m.Recovery == 0 {
				if m.PulseIn > m.GuardSteps {
					submit(game.Command{Type: "technique", ID: "spark"})
				} else if !m.Guarding {
					submit(game.Command{Type: "technique", ID: "ward"})
				}
			}
		}
		t.Fatal("did not win", id)
	}
	do("craft", "chime_mantle")
	do("gather", "t1")
	do("gather", "r1")
	do("craft", "badge")
	do("equip", "badge")
	do("accept", "echo")
	do("challenge", "reed")
	do("complete", "echo")
	do("accept", "lantern")
	do("gather", "t5")
	do("forage", "herbs")
	do("craft", "flax")
	do("craft", "cloth")
	win(0, "glimmer")
	do("complete", "lantern")
	win(2, "veil")
	do("gather", "r5")
	do("gather", "t5")
	do("forage", "herbs3")
	for range 5 {
		do("gather", "t1")
		do("craft", "board")
	}
	for range 3 {
		do("gather", "t1")
		do("gather", "r1")
		do("craft", "inlay")
		do("craft", "plate")
	}
	do("gather", "r1")
	do("craft", "rivets")
	do("craft", "bracken_guard")
	do("craft", "dusk_circlet")
	for _, id := range []string{"yew", "eel", "myrtle", "shale", "peat", "perch", "perch", "perch", "perch", "perch", "perch", "perch", "willow"} {
		do("sell", id)
	}
	do("buy", "rain_staff")
	for _, id := range []string{"chime_mantle", "bracken_guard", "dusk_circlet", "rain_staff"} {
		do("equip", id)
	}
	submit(game.Command{Type: "move", Tile: game.Tile{X: 40, Y: 23}})
	step(80)
	s := w.Snapshot(k, now)
	g := s.Players[0].Gear
	if now.After(time.Now()) || g.Cape != "chime_mantle" || g.Hand != "rain_staff" || g.Shield != "bracken_guard" || g.Head != "dusk_circlet" || s.Players[0].Tile != (game.Tile{X: 40, Y: 23}) {
		t.Fatal("equipment preparation", g, s.Players[0].Tile, now.Sub(time.Now()))
	}
}

func TestEarnEnsemble(t *testing.T) {
	w, err := game.New(game.NewSave(), func(s game.Save) error { return s.Validate() })
	if err != nil {
		t.Fatal(err)
	}
	earnEnsemble(t, w)
}
