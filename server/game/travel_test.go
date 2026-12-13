package game

import (
	"errors"
	"testing"
	"time"
)

func TestSkySharedClockTransitionsAndRestart(t *testing.T) {
	w := memory(t)
	a := enter(t, w, "Fern")
	before := time.Unix(1440, 0).Add(-Step)
	if _, err := w.Advance(before); err != nil {
		t.Fatal(err)
	}
	b := enter(t, w, "Pip")
	first := w.Snapshot(a, before).World
	if first != w.Snapshot(b, before.Add(time.Second)).World || first.Minute != 1439.75 || first.Day != 1 ||
		first.ID != WorldID || first.Name != WorldName || first.DaySeconds != 1440 || first.WeatherUntilTick != w.tick+1 {
		t.Fatal("late joiner clock", first)
	}
	now := before.Add(Step)
	if _, err := w.Advance(now); err != nil {
		t.Fatal(err)
	}
	next := w.Snapshot(b, now).World
	if next.Day != 2 || next.Minute != 0 || next.Weather == first.Weather || next.WeatherUntilTick != w.tick+720 {
		t.Fatal("midnight or weather transition", next)
	}
	again, err := New(w.save, w.commit)
	if err != nil {
		t.Fatal(err)
	}
	b = enter(t, again, "Pip")
	resumed := again.Snapshot(b, now).World
	if resumed.Weather != next.Weather || resumed.Day != next.Day || resumed.Minute != next.Minute || resumed.WeatherUntilTick != 720 {
		t.Fatal("restart", resumed)
	}
	seen := map[string]bool{}
	for i := range 11 {
		seen[skyAt(time.Unix(int64(i*180), 0), 0).Weather] = true
	}
	if !seen["clear"] || !seen["mist"] || !seen["rain"] || !seen["cloudy"] {
		t.Fatal(seen)
	}
}

func TestRunStepCollisionSpeedAndReconnect(t *testing.T) {
	w := memory(t)
	a := enter(t, w, "Fern")
	b := enter(t, w, "Pip")
	step := func(delta Tile) error { return w.Order(a, Command{Type: "step", Tile: delta}, epoch) }
	steps(t, w, 1)
	if err := step(Tile{0, -1}); err != nil {
		t.Fatal(err)
	}
	steps(t, w, 1)
	if w.save.Slots[a].Tile != (Tile{10, 7}) {
		t.Fatal("one walking step")
	}
	if err := w.Order(a, Command{Type: "run", Enabled: true}, epoch); err != nil {
		t.Fatal(err)
	}
	for range 8 {
		if err := step(Tile{0, -1}); err != nil {
			t.Fatal(err)
		}
	}
	steps(t, w, 1)
	if w.save.Slots[a].Tile != (Tile{10, 6}) || step(Tile{0, -1}) == nil || step(Tile{1, 1}) == nil || step(Tile{0, 2}) == nil {
		t.Fatal("ran into building or accepted non-cardinal step")
	}
	s := w.Snapshot(b, epoch)
	if len(s.Blocked) != 210 || !s.Players[0].Running || s.Players[1].Running {
		t.Fatal("running not visible or shared incorrectly")
	}
	if err := step(Tile{0, 1}); err != nil {
		t.Fatal(err)
	}
	steps(t, w, 1)
	if w.save.Slots[a].Tile != (Tile{10, 8}) {
		t.Fatal("did not run two cells")
	}
	if err := w.Order(a, Command{Type: "move", Tile: Tile{17, 8}}, epoch); err != nil {
		t.Fatal(err)
	}
	for _, x := range []int{12, 14, 16, 17} {
		steps(t, w, 1)
		if w.save.Slots[a].Tile != (Tile{x, 8}) {
			t.Fatal("bridge route", x, w.save.Slots[a])
		}
	}
	w.Leave(a)
	a = enter(t, w, "Fern")
	if w.running[a] || w.save.Slots[a].Tile != (Tile{17, 8}) {
		t.Fatal("reconnect did not reset pace or lost position")
	}
}

func TestRunningCornerHarvestAndFailedStep(t *testing.T) {
	w := memory(t)
	k := enter(t, w, "Pip")
	run := func(on bool) {
		t.Helper()
		if err := w.Order(k, Command{Type: "run", Enabled: on}, epoch); err != nil {
			t.Fatal(err)
		}
	}
	run(true)
	if err := w.Order(k, Command{Type: "move", Tile: Tile{11, 9}}, epoch); err != nil {
		t.Fatal(err)
	}
	steps(t, w, 1)
	if !w.save.Slots[k].Tile.adjacent(Tile{10, 8}) {
		t.Fatal("cut through a turn")
	}
	steps(t, w, 1)
	issue(t, w, k, "gather", "t1")
	steps(t, w, len(w.active[k].path)/2)
	for len(w.active[k].path) > 0 {
		steps(t, w, 1)
	}
	for i := range 11 {
		run(i%2 == 0)
		steps(t, w, 1)
		if w.save.Slots[k].Inventory.Wood != 0 {
			t.Fatal("running shortened work")
		}
	}
	steps(t, w, 1)
	if w.save.Slots[k].Inventory.Wood != 1 {
		t.Fatal("changing pace reset gathering")
	}
	start := w.save.Slots[k].Tile
	if err := w.Order(k, Command{Type: "move", Tile: Tile{17, 8}}, epoch); err != nil {
		t.Fatal(err)
	}
	w.commit = func(Save) error { return errors.New("write failed") }
	if _, err := w.Advance(epoch); !errors.Is(err, ErrStorage) || w.save.Slots[k].Tile != start || w.active[k].action() != "idle" {
		t.Fatal("failed stride changed position")
	}
}
