package game

import (
	"errors"
	"reflect"
	"testing"
)

func TestMantleWardWindow(t *testing.T) {
	for _, tc := range []struct {
		cape              string
		at, health, guard int
	}{
		{"chime_mantle", 1, 6, 4},
		{"chime_mantle", 2, 6, 4},
		{"chime_mantle", 3, 4, 4},
		{"chime_mantle", 4, 4, 4},
		{"wake_cape", 2, 4, 5},
		{"", 1, 4, 4},
	} {
		w := memory(t)
		k, p := enter(t, w, "Fern"), enter(t, w, "Pip")
		c := w.save.Slots[k]
		c.Cape = tc.cape
		c.Quests = hollowJournal(false)
		w.save.Slots[k] = c
		engage(t, w, k, "weaver")
		steps(t, w, 12+7-tc.at) // Miss the toll, then Ward against the echo.
		issue(t, w, k, "technique", "ward")
		reject(t, w, k, "technique", "ward")
		steps(t, w, tc.at-1)
		if hp := w.Snapshot(k, epoch).Monsters[3].PlayerHP; hp != 4 {
			t.Fatal("premature heal", tc, hp)
		}
		steps(t, w, 1)
		got := w.Snapshot(k, epoch).Monsters[3]
		seen := w.Snapshot(p, epoch).Monsters[3]
		if got.PlayerHP != tc.health || seen.PlayerHP != tc.health || got.WardChain != 1 ||
			seen.GuardSteps != tc.guard || got.Rhythm != "aftertone" {
			t.Fatal(tc, got, seen)
		}
		steps(t, w, 2)
		issue(t, w, k, "technique", "ward")
		steps(t, w, 4)
		if after := w.Snapshot(k, epoch).Monsters[3]; after.PlayerHP != tc.health || after.WardChain != 2 {
			t.Fatal("old heal repeated or lost chain", tc, after)
		}
		w.Leave(k)
		enter(t, w, "Fern")
		engage(t, w, k, "weaver")
		if m := w.Snapshot(k, epoch).Monsters[3]; m.PlayerHP != 12 || m.WardChain != 0 || w.save.Slots[k].XP != (XP{}) {
			t.Fatal("carried a reward or health between fights", m)
		}
	}
}

func TestMantleHealthCapAndRelease(t *testing.T) {
	w := memory(t)
	k := enter(t, w, "Fern")
	c := w.save.Slots[k]
	c.Cape, c.Boots, c.Body = "chime_mantle", "fen_boots", "reed_coat"
	w.save.Slots[k] = c
	engage(t, w, k, "glimmer")
	steps(t, w, 10)
	for range 6 {
		steps(t, w, 9)
		issue(t, w, k, "technique", "ward")
		steps(t, w, 1)
		if m := w.Snapshot(k, epoch).Monsters[0]; m.PlayerHP != 14 || m.PlayerMaxHP != 14 {
			t.Fatal(m)
		}
	}
	// Even perfect Wards alone cannot reserve a creature.
	steps(t, w, 9)
	issue(t, w, k, "technique", "ward")
	if notices, err := w.Advance(epoch); err != nil || len(notices) != 1 || w.fighter("glimmer") != "" || w.save.Slots[k].XP != (XP{}) {
		t.Fatal(notices, err)
	}
}

func TestMantleRecipeAndMigration(t *testing.T) {
	legacy := NewSave()
	legacy.Version = 23
	c := Character{Name: "Fern", Tile: workshop.Tile, Apparel: Apparel{Cape: "wake_cape"},
		Inventory: Inventory{Chitin: 1, Bellwork: 1, Cloth: 2}, XP: XP{Weaving: threshold(4)}}
	for _, change := range []func(*Character){
		func(c *Character) { c.Inventory.ChimeMantle = 1 },
		func(c *Character) { c.Cape = "chime_mantle" },
		func(c *Character) { c.Bank = Bank{Items: Inventory{ChimeMantle: 1}, Revision: 1} },
	} {
		bad := c
		change(&bad)
		legacy.Slots["fern"] = bad
		if legacy.MigrateOccupancy() == nil {
			t.Fatal("mantle in format 23")
		}
	}
	legacy.Slots["fern"] = c
	if err := legacy.MigrateOccupancy(); err != nil {
		t.Fatal(err)
	}
	legacy.Version = SaveVersion
	w, err := New(legacy, func(s Save) error { return s.Validate() })
	if err != nil {
		t.Fatal(err)
	}
	k := enter(t, w, "Fern")
	r, ok := pattern("chime_mantle")
	if !ok || r.Level != 4 || r.Steps != 14 || r.Skill != "weaving" || r.Slot != "cape" {
		t.Fatal(r)
	}
	job := r.duration(c.XP)
	commit := w.commit
	issue(t, w, k, "craft", r.ID)
	steps(t, w, job-1)
	w.commit = func(Save) error { return errors.New("full") }
	if _, err := w.Advance(epoch); !errors.Is(err, ErrStorage) || !reflect.DeepEqual(w.save.Slots[k], c) {
		t.Fatal("failed craft changed progress", err)
	}
	w.commit = commit
	issue(t, w, k, "craft", r.ID)
	steps(t, w, job)
	got := w.save.Slots[k]
	if got.Inventory != (Inventory{ChimeMantle: 1}) || got.XP.Weaving != c.XP.Weaving+60 || got.Cape != "wake_cape" {
		t.Fatal("wrong fitting cost or progress", got)
	}
	reject(t, w, k, "equip", r.ID)
	issue(t, w, k, "unequip", "wake_cape")
	steps(t, w, 1)
	issue(t, w, k, "equip", r.ID)
	steps(t, w, 1)
	if got := w.save.Slots[k]; got.Cape != r.ID || got.Inventory != (Inventory{WakeCape: 1}) {
		t.Fatal("swap", got)
	}
}
