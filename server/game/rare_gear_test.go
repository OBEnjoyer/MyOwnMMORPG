package game

import (
	"errors"
	"reflect"
	"testing"
)

func TestRareCraftFromDrop(t *testing.T) {
	for _, tc := range []struct {
		beast, rare, id string
		odds            int
	}{
		{"glimmer", "moon_glass", "moon_pendant", 100000},
		{"mire", "heartwood", "briar_boots", 5000},
		{"veil", "night_pearl", "pearl_gloves", 1250},
		{"weaver", "star_opal", "star_cape", 625},
	} {
		t.Run(tc.id, func(t *testing.T) {
			m, ok := beast(tc.beast)
			r, found := pattern(tc.id)
			if !ok || !found || r.Inputs[tc.rare] != 1 || m.Rare != tc.rare || m.RareOneIn != tc.odds {
				t.Fatal("loot or recipe mismatch")
			}
			w := memory(t)
			k := enter(t, w, "Fern")
			c := w.save.Slots[k]
			c.Tile = workshop.Tile
			*c.XP.counter(r.Skill) = threshold(r.Level)
			for item, n := range r.Inputs {
				if item != tc.rare && item != m.Common {
					*c.Inventory.stack(item) = n
				}
			}
			calls := 0
			for _, roll := range []int{tc.odds - 1, 0} {
				m.reward(&c, battle{}, func(n int) int {
					calls++
					if n != tc.odds {
						t.Fatal(n)
					}
					return roll
				})
				if roll > 0 && (*c.Inventory.stack(tc.rare) != 0 || r.canMake(c) == nil) {
					t.Fatal("rare granted on miss")
				}
			}
			if calls != 2 || *c.Inventory.stack(m.Common) != 2 || *c.Inventory.stack(tc.rare) != 1 {
				t.Fatal("wrong server rolls")
			}
			under := c
			*under.XP.counter(r.Skill)--
			w.save.Slots[k] = under
			reject(t, w, k, "craft", tc.id)
			if w.save.Slots[k].Inventory != c.Inventory {
				t.Fatal("charged below the required skill level")
			}
			w.save.Slots[k] = c
			issue(t, w, k, "craft", tc.id)
			steps(t, w, r.duration(c.XP)-1)
			issue(t, w, k, "stop", "")
			steps(t, w, 1)
			if got := w.save.Slots[k]; got.Inventory != c.Inventory || got.XP != c.XP {
				t.Fatal("charged for interrupted work")
			}
			issue(t, w, k, "craft", tc.id)
			steps(t, w, r.duration(c.XP)-1)
			commit := w.commit
			w.commit = func(Save) error { return errors.New("disk") }
			if _, err := w.Advance(epoch); !errors.Is(err, ErrStorage) || !reflect.DeepEqual(c, w.save.Slots[k]) {
				t.Fatal("lost drop on failed craft")
			}
			w.commit = commit
			issue(t, w, k, "craft", tc.id)
			steps(t, w, r.duration(c.XP))
			got := w.save.Slots[k]
			if *got.Inventory.stack(tc.rare) != 0 || *got.Inventory.stack(tc.id) != 1 || *got.XP.counter(r.Skill) != threshold(r.Level)+r.XP {
				t.Fatal("conversion failed", got)
			}
			if len(got.Quests) > 0 {
				t.Fatal("made story progress")
			}
			for _, q := range stories {
				for _, o := range q.Objectives {
					if o.event == tc.id || o.event == tc.rare {
						t.Fatal("rare requirement", q.ID)
					}
				}
			}
			// A format 27 village can contain the raw drop but no future equipment.
			old := NewSave()
			old.Version = 27
			old.Slots[k] = c
			if err := old.MigrateOccupancy(); err != nil {
				t.Fatal(err)
			}
			for i := range 3 {
				invalid := c
				switch i {
				case 0:
					*invalid.Inventory.stack(tc.id) = 1
				case 1:
					*invalid.slot(tc.id) = tc.id
				case 2:
					invalid.Bank.Revision = 1
					*invalid.Bank.Items.stack(tc.id) = 1
				}
				old.Slots[k] = invalid
				if old.MigrateOccupancy() == nil {
					t.Fatal("accepted early equipment")
				}
			}
		})
	}
}

func TestRareGearCombat(t *testing.T) {
	for _, tc := range []struct {
		hand, move string
		damage     int
	}{
		{"", "quick", 3}, {"", "power", 6}, {"tidebrand", "power", 8}, {"", "spark", 5}, {"reed_staff", "spark", 7}, {"rain_staff", "spark", 6},
	} {
		w := memory(t)
		k, p := enter(t, w, "Fern"), enter(t, w, "Pip")
		plain := w.Snapshot(k, epoch)
		c := w.save.Slots[k]
		c.Amulet, c.Boots, c.Gloves, c.Cape, c.Hand = "moon_pendant", "briar_boots", "pearl_gloves", "star_cape", tc.hand
		w.save.Slots[k] = c
		if err := w.save.Validate(); err != nil {
			t.Fatal(err)
		}
		geared := w.Snapshot(k, epoch)
		if !reflect.DeepEqual(geared.Activities, plain.Activities) || !reflect.DeepEqual(geared.Nodes, plain.Nodes) {
			t.Fatal("changed gathering")
		}
		engage(t, w, k, "mire")
		issue(t, w, k, "technique", tc.move)
		steps(t, w, 8)
		for _, viewer := range []string{k, p} {
			s := w.Snapshot(viewer, epoch)
			m := s.Monsters[1]
			if m.HP != 30-tc.damage || m.PlayerMaxHP != 16 || m.PlayerHP != 12 || s.XP != (XP{}) {
				t.Fatal(tc, m)
			}
		}
		steps(t, w, 8)
		if w.Snapshot(k, epoch).Monsters[1].PlayerHP != 8 {
			t.Fatal("protection expired")
		}
	}
}

func TestRareCapePulseFloor(t *testing.T) {
	w := memory(t)
	fern, pip := enter(t, w, "Fern"), enter(t, w, "Pip")
	c := w.save.Slots[fern]
	c.Cape, c.Equipped, c.Body, c.Shield = "star_cape", "badge", "reed_coat", "bracken_guard"
	w.save.Slots[fern] = c
	if err := w.save.Validate(); err != nil {
		t.Fatal(err)
	}
	engage(t, w, fern, "mire")
	for _, want := range []struct{ hp, lost, absorbed int }{{11, 1, 4}, {9, 2, 3}} {
		for _, viewer := range []string{fern, pip} {
			if preview := w.Snapshot(viewer, epoch).Monsters[1]; preview.PulseDamage != want.lost {
				t.Fatal("wrong damage preview", viewer, preview)
			}
		}
		steps(t, w, 8)
		for _, key := range []string{fern, pip} {
			s := w.Snapshot(key, epoch)
			if len(s.Impacts) != 1 || s.Impacts[0].Kind != "hurt" || s.Impacts[0].Amount != want.lost ||
				s.Impacts[0].Absorbed != want.absorbed || s.Monsters[1].PlayerHP != want.hp {
				t.Fatal("pulse mitigation or attribution", key, s.Impacts)
			}
		}
	}
	steps(t, w, 7)
	issue(t, w, fern, "technique", "ward")
	steps(t, w, 1)
	s := w.Snapshot(pip, epoch)
	if len(s.Impacts) != 1 || s.Impacts[0].Kind != "ward" || s.Impacts[0].Amount != 0 ||
		s.Impacts[0].Absorbed != 5 || s.Impacts[0].Healed != 0 || s.Monsters[1].PlayerHP != 9 {
		t.Fatal("Starfall cape altered a successful Ward", s.Impacts)
	}
}
