package game

import (
	"encoding/json"
	"errors"
	"reflect"
	"testing"
	"time"
)

func TestLinkedTradesFromGathering(t *testing.T) {
	w := memory(t)
	k := enter(t, w, "Rill")
	for round := 1; round <= 2; round++ {
		for _, task := range [][2]string{
			{"gather", "t1"}, {"gather", "t2"}, {"gather", "r1"}, {"gather", "r2"},
			{"fish", "pool"}, {"forage", "herbs"}, {"forage", "herbs"},
			{"craft", "inlay"}, {"craft", "stew"}, {"craft", "flax"}, {"craft", "cloth"},
			{"craft", "board"}, {"craft", "rivets"}, {"craft", "plate"}, {"craft", "skiff"},
			{"craft", "chart"}, {"craft", "bellwork"},
		} {
			issue(t, w, k, task[0], task[1])
			steps(t, w, 64)
		}
		s := w.Snapshot(k, epoch)
		if s.Inventory != (Inventory{Skiff: round, Bellwork: round}) {
			t.Fatal("unbalanced production", s.Inventory)
		}
		if len(s.Recipes) != 9 || len(s.Skills) != len(tracks) {
			t.Fatal("missing recipes or tracks")
		}
		for _, r := range s.Recipes {
			if amount := *s.XP.counter(r.Skill); amount != round*r.XP {
				t.Fatal(r.Skill, amount)
			}
			if round == 2 {
				source, _ := recipe(r.ID)
				if r.Steps != source.Steps-1 {
					t.Fatal("missing level bonus", r)
				}
			}
		}
	}
}

func TestTradeCancellationAndReplay(t *testing.T) {
	w, k := provision(t)
	reject(t, w, k, "craft", "chart")
	reject(t, w, k, "craft", "skiff")
	reject(t, w, k, "craft", "unknown")
	issue(t, w, k, "craft", "board")
	steps(t, w, 4)
	issue(t, w, k, "stop", "")
	steps(t, w, 10)
	if w.save.Slots[k].Inventory.Wood != 2 {
		t.Fatal("charged after cancel")
	}
	for range 5 {
		issue(t, w, k, "craft", "board")
	}
	steps(t, w, 5)
	before := w.save.Slots[k]
	w.commit = func(Save) error { return errors.New("storage offline") }
	if _, err := w.Advance(time.Now()); !errors.Is(err, ErrStorage) {
		t.Fatal(err)
	}
	if !reflect.DeepEqual(before, w.save.Slots[k]) {
		t.Fatal("partial debit")
	}
	w.commit = func(Save) error { return nil }
	for range 6 {
		issue(t, w, k, "craft", "board")
	}
	steps(t, w, 20)
	c := w.save.Slots[k]
	if c.Inventory.Wood != 1 || c.Inventory.Board != 1 || c.XP.Carpentry != 15 {
		t.Fatal(c)
	}
	c.Inventory.Board = MaxStack
	w.save.Slots[k] = c
	reject(t, w, k, "craft", "board")
}

func TestRecipeReferencesAndBounds(t *testing.T) {
	for _, edit := range []func([]Recipe){
		func(r []Recipe) { r[0].Inputs["chart"] = 1 },
		func(r []Recipe) { r[0].Inputs["fish"] = -1 },
		func(r []Recipe) { r[0].Skill = "missing" },
		func(r []Recipe) { r[0].ID = r[1].ID },
		func(r []Recipe) { r[0].X = 15 },
		func(r []Recipe) { r[0].Tool = "missing" },
		func(r []Recipe) { r[0].XP = 0 },
		func(r []Recipe) { r[0].Steps = 0 },
	} {
		list, err := loadRecipes(tradeData)
		if err != nil {
			t.Fatal(err)
		}
		edit(list)
		broken, _ := json.Marshal(list)
		if _, err = loadRecipes(broken); err == nil {
			t.Fatal("invalid recipe accepted", string(broken))
		}
	}
}

func TestAllSkillsTrainAndPersistSeparately(t *testing.T) {
	saved := NewSave()
	w, err := New(saved, func(s Save) error { saved = s; return nil })
	if err != nil {
		t.Fatal(err)
	}
	k := enter(t, w, "Rill")
	c := w.save.Slots[k]
	c.Inventory = Inventory{Wood: 2, Ore: 2, Fish: 2, Herbs: 4, Inlay: 2}
	w.save.Slots[k] = c
	for _, r := range recipes {
		issue(t, w, k, "craft", r.ID)
		steps(t, w, 40)
	}
	restored, err := New(saved, func(Save) error { return nil })
	if err != nil {
		t.Fatal(err)
	}
	enter(t, restored, "rill")
	if !reflect.DeepEqual(w.save.Slots[k], restored.save.Slots[k]) {
		t.Fatal("progress mismatch")
	}
	other := enter(t, restored, "Milo")
	if restored.save.Slots[other].XP != (XP{}) {
		t.Fatal("leaked experience")
	}
}
