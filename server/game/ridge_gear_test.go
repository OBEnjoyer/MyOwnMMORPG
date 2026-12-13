package game

import (
	"errors"
	"reflect"
	"testing"
)

func TestRidgeGearChargeAndShield(t *testing.T) {
	w := memory(t)
	k := starwellVisitor(t, w, "Fern")
	pip := enter(t, w, "Pip")
	c := w.save.Slots[k]
	c.Head = "dusk_circlet"
	c.Shield = "bracken_guard"
	w.save.Slots[k] = c
	if err := w.save.Validate(); err != nil {
		t.Fatal(err)
	}
	view := func() MonsterState {
		t.Helper()
		got := w.Snapshot(k, epoch).Monsters[2]
		other := w.Snapshot(pip, epoch).Monsters[2]
		if got.GuardReady != other.GuardReady || got.Charged != other.Charged {
			t.Fatal("spectator disagrees")
		}
		return got
	}
	engage(t, w, k, "veil")
	if s := view(); s.Charged || !s.GuardReady || s.PlayerHP != 12 {
		t.Fatal(s)
	}
	// Repeated wards must not stack. They also preserve the shield.
	for range 2 {
		steps(t, w, view().PulseIn-1)
		issue(t, w, k, "technique", "ward")
		steps(t, w, 1)
		if s := view(); !s.Charged || !s.GuardReady || s.PlayerHP != 12 {
			t.Fatal(s)
		}
	}
	steps(t, w, 1)
	issue(t, w, k, "technique", "quick")
	steps(t, w, 3)
	if s := view(); !s.Charged || s.HP != 46 {
		t.Fatal(s)
	}
	issue(t, w, k, "technique", "spark")
	steps(t, w, 4)
	if s := view(); s.HP != 41 || s.Charged {
		t.Fatal("charge did not add exactly two", s)
	}
	issue(t, w, k, "technique", "spark")
	steps(t, w, 1)
	if s := view(); s.HP != 38 || s.Charged {
		t.Fatal("spent charge reused", s)
	}
	steps(t, w, view().PulseIn)
	if s := view(); s.GuardReady || s.PlayerHP != 7 {
		t.Fatal("first unguarded hit", s)
	}
	steps(t, w, view().PulseIn)
	if s := view(); s.Phase != "ready" || s.GuardReady || s.Charged {
		t.Fatal("shield reused or leaked", s)
	}
	if got := w.save.Slots[k]; got.Tile != (Tile{10, 8}) || got.XP != c.XP || got.Inventory != c.Inventory {
		t.Fatal("loss changed progress")
	}
	engage(t, w, k, "veil")
	if !view().GuardReady || view().Charged {
		t.Fatal("stale combat effects")
	}
	steps(t, w, 8)
	issue(t, w, k, "technique", "ward")
	steps(t, w, 2)
	if !view().Charged {
		t.Fatal("expected a charge")
	}
	w.Leave(k)
	k = enter(t, w, "Fern")
	if view().Charged || view().GuardReady || view().Phase != "ready" {
		t.Fatal("carried through logout")
	}
}

func TestRidgeGearSaveAndTiming(t *testing.T) {
	w := memory(t)
	k := starwellVisitor(t, w, "Fern")
	c := w.save.Slots[k]
	c.XP.Engraving = 80
	c.XP.Carpentry = 80
	c.Inventory = Inventory{Plate: 1, VeilScale: 1, Sunstone: 1, Rowan: 2, Heather: 1, Rivets: 1}
	w.save.Slots[k] = c
	start := w.Snapshot(k, epoch)
	issue(t, w, k, "craft", "dusk_circlet")
	job, _ := recipe("dusk_circlet")
	steps(t, w, len(w.active[k].path)+job.duration(c.XP)-1)
	before := w.save.Slots[k]
	commit := w.commit
	w.commit = func(Save) error { return errors.New("failed write") }
	if _, err := w.Advance(epoch); !errors.Is(err, ErrStorage) || !reflect.DeepEqual(before, w.save.Slots[k]) {
		t.Fatal("partial craft", err)
	}
	w.commit = commit
	for _, id := range []string{"dusk_circlet", "bracken_guard"} {
		issue(t, w, k, "craft", id)
		steps(t, w, 60)
		issue(t, w, k, "equip", id)
		steps(t, w, 1)
	}
	if err := w.save.Validate(); err != nil {
		t.Fatal(err)
	}
	w.Leave(k)
	k = enter(t, w, "Fern")
	got := w.Snapshot(k, epoch)
	if got.Players[0].Gear.Head != "dusk_circlet" || got.Players[0].Gear.Shield != "bracken_guard" || got.Inventory != (Inventory{}) ||
		got.XP.Engraving != 125 || got.XP.Carpentry != 125 {
		t.Fatal("missing items or XP")
	}
	if !reflect.DeepEqual(start.Nodes, got.Nodes) || !reflect.DeepEqual(start.Activities, got.Activities) {
		t.Fatal("gathering changed after gear")
	}
	for _, invalid := range []func(*Character){
		func(c *Character) { c.Shield = "dusk_circlet" },
		func(c *Character) { c.Head = "bracken_guard" },
		func(c *Character) { c.Inventory.BrackenGuard = 1 },
		func(c *Character) { c.Inventory.DuskCirclet = 1 },
	} {
		x := w.save.Slots[k]
		invalid(&x)
		if x.validGear() {
			t.Fatal("invalid ownership accepted")
		}
	}
}
