package game

import (
	"encoding/json"
	"errors"
	"reflect"
	"strings"
	"testing"
	"time"
)

func TestCatalogValidation(t *testing.T) {
	if _, err := loadCatalog(contentFile); err != nil {
		t.Fatal(err)
	}
	for _, tc := range []struct{ from, to string }{
		{`"t2"`, `"t1"`}, {`"ore": 1`, `"ore": -1`}, {`"tree"`, `"water"`},
		{`"x": 7`, `"x": 15`}, {`"x": 10, "y": 6`, `"x": 7, "y": 7`},
		{`"steps": 6`, `"steps": 0`}, {`"recipe": "badge"`, `"recipe": "missing"`},
		{`"wood": 1`, `"typo": 1`}, {`"rock"`, `"tree"`},
	} {
		data := strings.ReplaceAll(string(contentFile), tc.from, tc.to)
		if _, err := loadCatalog([]byte(data)); err == nil {
			t.Errorf("accepted %s", tc.to)
		}
	}
	c, _ := loadCatalog(contentFile)
	c.Nodes = append(c.Nodes, Resource{"t5", "tree", Tile{15, 8}})
	raw, _ := json.Marshal(c)
	if _, err := loadCatalog(raw); err == nil {
		t.Fatal("isolated ore accepted")
	}
}

func provision(t *testing.T) (*World, string) {
	w := memory(t)
	k := enter(t, w, "Fern")
	c := w.save.Slots[k]
	c.Inventory = Inventory{Wood: 2, Ore: 2}
	w.save.Slots[k] = c
	return w, k
}

func TestCraftOnceAndWear(t *testing.T) {
	w, k := provision(t)
	intent := func(action string) error { return w.Order(k, Command{Type: action, ID: "badge"}, epoch) }
	if intent("equip") == nil || intent("unequip") == nil {
		t.Fatal("no badge yet")
	}
	if err := intent("craft"); err != nil {
		t.Fatal(err)
	}
	steps(t, w, 2)
	if w.save.Slots[k].Tile != workshop.Tile || w.active[k].action() != "craft" {
		t.Fatal("workshop route")
	}
	for range workshop.Steps - 1 {
		if err := intent("craft"); err != nil {
			t.Fatal(err)
		}
		steps(t, w, 1)
	}
	if w.save.Slots[k].Inventory != (Inventory{Wood: 2, Ore: 2}) {
		t.Fatal("charged early")
	}
	steps(t, w, 1)
	crafted := w.save.Slots[k]
	if crafted.Inventory != (Inventory{Wood: 1, Ore: 1, Badge: 1}) || crafted.XP.Crafting != 20 {
		t.Fatal(crafted)
	}
	if intent("craft") == nil {
		t.Fatal("duplicate craft")
	}
	for range 4 {
		if err := intent("equip"); err != nil {
			t.Fatal(err)
		}
	}
	steps(t, w, 1)
	worn := w.Snapshot(k, epoch)
	if worn.Inventory.Badge != 0 || worn.Players[0].Equipped != "badge" || intent("craft") == nil {
		t.Fatal(worn)
	}
	if err := w.Order(k, Command{Type: "gather", ID: "r1"}, epoch); err != nil {
		t.Fatal(err)
	}
	steps(t, w, 1+14-1)
	if w.save.Slots[k].Inventory.Ore != 1 {
		t.Fatal("badge shortened mining")
	}
	steps(t, w, 1)
	if w.save.Slots[k].Inventory.Ore != 2 {
		t.Fatal("mining failed with badge equipped")
	}
	if err := intent("unequip"); err != nil {
		t.Fatal(err)
	}
	steps(t, w, 1)
	if w.save.Slots[k].Equipped != "" || w.save.Slots[k].Inventory.Badge != 1 {
		t.Fatal("unequip")
	}
}

func TestCraftAbortAndStorageFailure(t *testing.T) {
	for _, mode := range []string{"stop", "disconnect", "fault"} {
		t.Run(mode, func(t *testing.T) {
			w, k := provision(t)
			if err := w.Order(k, Command{Type: "craft", ID: "badge"}, epoch); err != nil {
				t.Fatal(err)
			}
			steps(t, w, 2+workshop.Steps-1)
			before := w.save.Slots[k]
			switch mode {
			case "stop":
				if err := w.Order(k, Command{Type: "stop"}, epoch); err != nil {
					t.Fatal(err)
				}
			case "disconnect":
				w.Leave(k)
				enter(t, w, "fern")
			case "fault":
				w.commit = func(Save) error { return errors.New("fault") }
				if _, err := w.Advance(time.Now()); !errors.Is(err, ErrStorage) {
					t.Fatal(err)
				}
			}
			steps(t, w, 10)
			if c := w.save.Slots[k]; !reflect.DeepEqual(c, before) || c.Inventory.Badge != 0 || c.XP.Crafting != 0 {
				t.Fatal("partial craft", c)
			}
		})
	}
}

func TestRecipeRequirementsAndLimits(t *testing.T) {
	w := memory(t)
	k := enter(t, w, "Fern")
	for _, id := range []string{"badge", "unknown"} {
		if w.Order(k, Command{Type: "craft", ID: id}, epoch) == nil {
			t.Fatal("free craft", id)
		}
	}
	c := w.save.Slots[k]
	c.Inventory.Wood = MaxStack
	w.save.Slots[k] = c
	if w.Order(k, Command{Type: "gather", ID: "t1"}, epoch) == nil {
		t.Fatal("stack overflow")
	}
	c.Inventory.Badge = 1
	c.Equipped = "badge"
	w.save.Slots[k] = c
	if w.save.Validate() == nil {
		t.Fatal("duplicated equipment accepted")
	}
}
