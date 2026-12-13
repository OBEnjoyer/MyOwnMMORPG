package game

import (
	"errors"
	"testing"
)

func TestRainchordAtTheCounter(t *testing.T) {
	w := memory(t)
	k := enter(t, w, "Fern")
	c := w.save.Slots[k]
	c.Tile = Tile{8, 5}
	c.Hand = "reed_staff"
	c.Inventory.Marks = 53
	w.save.Slots[k] = c
	const id = "rain_staff"
	reject(t, w, k, "buy", id)
	c.Inventory.Marks = 54
	c.Bank = Bank{Revision: 1, Items: Inventory{RainStaff: 1}}
	w.save.Slots[k] = c
	reject(t, w, k, "buy", id)
	c.Bank = Bank{}
	w.save.Slots[k] = c
	commit := w.commit
	w.commit = func(Save) error { return errors.New("disk") }
	issue(t, w, k, "buy", id)
	if _, err := w.Advance(epoch); !errors.Is(err, ErrStorage) || w.save.Slots[k].Inventory != c.Inventory {
		t.Fatal("failed debit")
	}
	w.commit = commit
	issue(t, w, k, "buy", id)
	issue(t, w, k, "buy", id)
	steps(t, w, 1)
	if got := w.save.Slots[k]; got.Hand != "reed_staff" || got.Inventory != (Inventory{RainStaff: 1}) {
		t.Fatal("different staff affected by purchase", got.Inventory, got.Hand)
	}
	reject(t, w, k, "equip", id)
	issue(t, w, k, "unequip", "reed_staff")
	steps(t, w, 1)
	issue(t, w, k, "equip", id)
	steps(t, w, 1)
	c = w.save.Slots[k]
	c.Inventory.Marks = 99
	w.save.Slots[k] = c
	for _, item := range []string{"reed_staff", id} {
		reject(t, w, k, "buy", item)
		reject(t, w, k, "sell", item)
	}
	if c.Hand != id || c.Inventory.ReedStaff != 1 || c.Inventory.RainStaff != 0 {
		t.Fatal("lost original staff")
	}
}

func TestRainchordNotes(t *testing.T) {
	w := memory(t)
	k, p := enter(t, w, "Fern"), enter(t, w, "Milo")
	c := w.save.Slots[k]
	c.Quests = hollowJournal(false)
	c.Hand, c.Head, c.Amulet = "rain_staff", "dusk_circlet", "toll_amulet"
	w.save.Slots[k] = c
	engage(t, w, k, "weaver")
	for i, tc := range []struct {
		move                 string
		ticks, health, notes int
		charged              bool
	}{
		{"spark", 4, 55, 1, false},
		{"quick", 3, 53, 1, false},
		{"spark", 4, 48, 2, false},
		{"ward", 2, 48, 2, true},
		{"spark", 4, 36, 0, false},
		{"spark", 1, 31, 1, false},
	} {
		issue(t, w, k, "technique", tc.move)
		reject(t, w, k, "technique", "spark")
		steps(t, w, tc.ticks)
		for _, viewer := range []string{k, p} {
			m := w.Snapshot(viewer, epoch).Monsters[3]
			if m.RainNotes != tc.notes || m.HP != tc.health || m.Charged != tc.charged {
				t.Fatal(i, viewer, m)
			}
		}
	}
	w.Leave(k)
	enter(t, w, "Fern")
	engage(t, w, k, "weaver")
	if m := w.Snapshot(k, epoch).Monsters[3]; m.RainNotes != 0 || m.Charged || m.HP != 60 || w.save.Slots[k].XP != (XP{}) {
		t.Fatal("carry between fights", m)
	}
}

func TestRainchordTwoCyclesOneReward(t *testing.T) {
	w := memory(t)
	k := enter(t, w, "Fern")
	c := w.save.Slots[k]
	c.Hand = "rain_staff"
	w.save.Slots[k] = c
	engage(t, w, k, "mire")
	for i, want := range []int{26, 22, 13, 9, 5, 0} {
		issue(t, w, k, "technique", "spark")
		steps(t, w, 1)
		m := w.Snapshot(k, epoch).Monsters[1]
		if want > 0 {
			if m.HP != want || m.RainNotes != (i+1)%3 || w.save.Slots[k].XP != (XP{}) {
				t.Fatal(i, m)
			}
			steps(t, w, 3)
		} else if m.Phase != "rest" || m.RainNotes != 0 || w.save.Slots[k].XP != (XP{Magic: 25}) || w.save.Slots[k].Inventory.Peat != 1 {
			t.Fatal("victory", m)
		}
	}
}

func TestRainchordVersion(t *testing.T) {
	s := NewSave()
	s.Version = 24
	for _, c := range []Character{
		{Hand: "rain_staff"},
		{Inventory: Inventory{RainStaff: 1}},
		{Bank: Bank{Revision: 1, Items: Inventory{RainStaff: 1}}},
	} {
		c.Name, c.Tile = "Fern", Tile{10, 8}
		s.Slots["fern"] = c
		if s.MigrateOccupancy() == nil {
			t.Fatal("premature staff")
		}
	}
}
