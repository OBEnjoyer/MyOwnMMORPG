package game

import (
	"errors"
	"maps"
	"testing"
)

func measureStart(t *testing.T, w *World) string {
	t.Helper()
	k := enter(t, w, "Fern")
	reject(t, w, k, "accept", "measure")
	issue(t, w, k, "accept", "frame")
	issue(t, w, k, "gather", "t1")
	steps(t, w, 24)
	issue(t, w, k, "gather", "r1")
	steps(t, w, 30)
	issue(t, w, k, "complete", "frame")
	return k
}

func TestMeasureWalkRunAndRollback(t *testing.T) {
	w := memory(t)
	k := measureStart(t, w)
	other := enter(t, w, "Pip")
	move := func(x, y int) {
		t.Helper()
		if err := w.Order(k, Command{Type: "move", Tile: Tile{x, y}}, epoch); err != nil {
			t.Fatal(err)
		}
	}
	counts := func(want map[string]int) {
		t.Helper()
		if got := w.save.Slots[k].Quests["measure"].Counts; !maps.Equal(got, want) {
			t.Fatal(got, want)
		}
	}
	// Visit both before accepting. Being on a landmark at login gives no credit.
	move(41, 11)
	steps(t, w, 64)
	issue(t, w, k, "accept", "measure")
	reject(t, w, k, "accept", "measure")
	w.Leave(k)
	enter(t, w, "Fern")
	steps(t, w, 2)
	counts(nil)
	move(40, 11)
	steps(t, w, 1)
	move(41, 11)
	steps(t, w, 1)
	counts(map[string]int{"tower": 1})
	move(16, 8)
	steps(t, w, 40)
	if err := w.Order(k, Command{Type: "run", Enabled: true}, epoch); err != nil {
		t.Fatal(err)
	}
	run := func() {
		t.Helper()
		if err := w.Order(k, Command{Type: "step", Tile: Tile{-1, 0}}, epoch); err != nil {
			t.Fatal(err)
		}
	}
	run()
	commit := w.commit
	w.commit = func(Save) error { return errors.New("disk") }
	if _, err := w.Advance(epoch); !errors.Is(err, ErrStorage) {
		t.Fatal(err)
	}
	counts(map[string]int{"tower": 1})
	if w.save.Slots[k].Tile != (Tile{16, 8}) {
		t.Fatal("position changed on failed commit")
	}
	w.commit = commit
	run()
	steps(t, w, 1)
	if w.save.Slots[k].Tile != (Tile{14, 8}) {
		t.Fatal("expected crossing in one tick")
	}
	counts(map[string]int{"tower": 1, "bridge": 1})
	// Backtrack on a click route. The same crossing cannot count twice.
	move(16, 8)
	steps(t, w, 1)
	counts(map[string]int{"tower": 1, "bridge": 1})
	reject(t, w, k, "complete", "measure")
	for _, id := range []string{"rivets", "board"} {
		issue(t, w, k, "craft", id)
		steps(t, w, 24)
	}
	counts(map[string]int{"tower": 1, "bridge": 1, "board": 1, "rivets": 1})
	before := w.save.Slots[k]
	if before.XP.Smithing != 15 || before.XP.Carpentry != 15 || before.XP.Navigation != 0 {
		t.Fatal(before.XP)
	}
	w.commit = func(Save) error { return errors.New("disk") }
	if err := w.Order(k, Command{Type: "complete", ID: "measure"}, epoch); !errors.Is(err, ErrStorage) {
		t.Fatal(err)
	}
	if got := w.save.Slots[k]; got.XP != before.XP || got.Quests["measure"].Status != "active" {
		t.Fatal("a failed claim escaped")
	}
	w.commit = commit
	issue(t, w, k, "complete", "measure")
	reject(t, w, k, "complete", "measure")
	reject(t, w, k, "accept", "measure")
	want := before.XP
	want.Carpentry += 25
	want.Smithing += 25
	want.Navigation += 20
	if got := w.save.Slots[k]; got.XP != want || got.Inventory != before.Inventory || got.Quests["measure"].Status != "complete" {
		t.Fatal(got)
	}
	if s := w.Snapshot(other, epoch); s.Quests[9].Status != "locked" || s.XP != (XP{}) {
		t.Fatal("shared story")
	}
}

func TestMeasureNeedsAValidStride(t *testing.T) {
	w := memory(t)
	k := measureStart(t, w)
	issue(t, w, k, "accept", "measure")
	c := w.save.Slots[k]
	c.Tile = Tile{41, 10}
	w.save.Slots[k] = c
	w.running[k] = true
	// Invalid second cell must annul the first before issuing credit.
	w.active[k] = plan{path: []Tile{{41, 11}, {41, 12}}}
	if notices, err := w.Advance(epoch); err != nil || len(notices) != 1 {
		t.Fatal(err, notices)
	}
	if got := w.save.Slots[k]; got.Tile != c.Tile || len(got.Quests["measure"].Counts) != 0 {
		t.Fatal("stale route gave credit")
	}
	s := w.save
	s.Version = 26
	if s.MigrateOccupancy() == nil {
		t.Fatal("early journal")
	}
}
