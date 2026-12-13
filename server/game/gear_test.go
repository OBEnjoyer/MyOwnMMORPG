package game

import (
	"encoding/json"
	"errors"
	"reflect"
	"testing"
)

func TestGearCannotBypassUniqueItemRules(t *testing.T) {
	for _, change := range []func(*Recipe){
		func(r *Recipe) { r.ID = "tidebrand" },
		func(r *Recipe) { r.ID = "reed_staff" },
		func(r *Recipe) { r.Slot = "hand" },
		func(r *Recipe) { r.Level = 2 },
		func(r *Recipe) { r.Effect = "free" },
	} {
		r, _ := recipe("stew")
		change(&r)
		data, err := json.Marshal([]Recipe{r})
		if err != nil {
			t.Fatal(err)
		}
		if _, err := loadRecipes(data); err == nil {
			t.Fatal("accepted invalid trade", r)
		}
	}
}

func TestGearRecipesAndExclusiveOwnership(t *testing.T) {
	w := memory(t)
	k := enter(t, w, "Mara")
	list := w.Snapshot(k, epoch).GearRecipes
	if len(list) != 13 || len(w.Snapshot(k, epoch).Recipes) != 9 {
		t.Fatal("unexpected catalog sizes")
	}
	seen := map[string]bool{}
	for _, r := range list {
		if seen[r.ID] || r.Level < 2 || r.Level > 4 || r.Slot == "" || r.Tile != workshop.Tile || r.XP <= 0 || r.Effect == "" || r.Name == "" || len(r.Inputs) == 0 {
			t.Fatal("invalid pattern", r)
		}
		seen[r.ID] = true
		t.Run(r.ID, func(t *testing.T) {
			w := memory(t)
			a := enter(t, w, "Fern")
			b := enter(t, w, "Pip")
			c := w.save.Slots[a]
			if c.slot(r.ID) == nil || c.Inventory.stack(r.ID) == nil || c.XP.counter(r.Skill) == nil {
				t.Fatal("unknown item, skill or slot")
			}
			for id, n := range r.Inputs {
				if c.Inventory.stack(id) == nil || c.slot(id) != nil || n <= 0 {
					t.Fatal("bad ingredient", id, n)
				}
				*c.Inventory.stack(id) = 2 * n
			}
			*c.XP.counter(r.Skill) = threshold(r.Level) - 1
			w.save.Slots[a] = c
			order := Command{Type: "craft", ID: r.ID}
			if w.Order(a, order, epoch) == nil {
				t.Fatal("level bypass")
			}
			*c.XP.counter(r.Skill)++
			w.save.Slots[a] = c
			job, _ := recipe(r.ID)
			wantSteps := job.duration(c.XP)
			issue(t, w, a, "craft", r.ID)
			steps(t, w, len(w.active[a].path)+wantSteps-1)
			state := w.Snapshot(a, epoch)
			if state.Players[0].CraftID != r.ID || state.Inventory != c.Inventory || state.XP != c.XP {
				t.Fatal("early debit or missing progress", state.Players[0])
			}
			issue(t, w, a, "craft", r.ID)
			steps(t, w, 1)
			got := w.save.Slots[a]
			want := c
			for id, n := range r.Inputs {
				*want.Inventory.stack(id) -= n
			}
			*want.Inventory.stack(r.ID) = 1
			*want.XP.counter(r.Skill) += r.XP
			if got.Tile != r.Tile || got.Inventory != want.Inventory || got.XP != want.XP {
				t.Fatal("wrong cost or XP", got)
			}
			if w.Order(a, order, epoch) == nil {
				t.Fatal("crafted duplicate")
			}
			issue(t, w, a, "equip", r.ID)
			steps(t, w, 1)
			got = w.save.Slots[a]
			if *got.slot(r.ID) != r.ID || *got.Inventory.stack(r.ID) != 0 || w.Order(a, order, epoch) == nil {
				t.Fatal("duplicate worn item")
			}
			if w.Order(a, Command{Type: "equip", ID: r.ID}, epoch) == nil || w.Order(b, Command{Type: "unequip", ID: r.ID}, epoch) == nil {
				t.Fatal("equipment ownership")
			}
			other := w.Snapshot(b, epoch)
			if other.Players[0].Gear != (Gear{Hand: got.Hand, Apparel: got.Apparel}) || other.XP != (XP{}) || other.Inventory != (Inventory{}) {
				t.Fatal("wrong public view")
			}
			if err := w.save.Validate(); err != nil {
				t.Fatal(err)
			}
			issue(t, w, a, "unequip", r.ID)
			steps(t, w, 1)
			got = w.save.Slots[a]
			if *got.slot(r.ID) != "" || got.Inventory != want.Inventory || got.XP != want.XP {
				t.Fatal("removal changed ownership or XP")
			}
			if w.Order(a, Command{Type: "unequip", ID: r.ID}, epoch) == nil {
				t.Fatal("removed twice")
			}
			corrupt := got
			*corrupt.slot(r.ID) = r.ID
			if corrupt.validItems() {
				t.Fatal("same item in bag and gear")
			}
			*corrupt.Inventory.stack(r.ID) = 0
			*corrupt.slot(r.ID) = "forged"
			if corrupt.validItems() {
				t.Fatal("unrecognized equipped item")
			}
			*got.Inventory.stack(r.ID) = 2
			if got.validItems() {
				t.Fatal("duplicate gear stack")
			}
		})
	}
	list[0].Inputs["flax"] = 999
	if w.Snapshot(k, epoch).GearRecipes[0].Inputs["flax"] != 1 {
		t.Fatal("aliased catalog")
	}
}

func TestGearInterruptRollbackAndSlotConflict(t *testing.T) {
	w := memory(t)
	k := enter(t, w, "Fern")
	c := w.save.Slots[k]
	c.Tile = workshop.Tile
	c.XP.Weaving = 20
	c.Inventory.Cloth = 1
	c.Inventory.ReedStaff = 1
	c.Hand = "tidebrand"
	w.save.Slots[k] = c
	for _, cmd := range []Command{{Type: "craft", ID: "reed_coat"}, {Type: "equip", ID: "reed_staff"}, {Type: "unequip", ID: "reed_staff"}, {Type: "buy", ID: "tidebrand"}} {
		if w.Order(k, cmd, epoch) == nil {
			t.Fatal("invalid accepted", cmd)
		}
	}
	c.Inventory.Flax = 1
	w.save.Slots[k] = c
	issue(t, w, k, "craft", "reed_coat")
	steps(t, w, 5)
	issue(t, w, k, "stop", "")
	steps(t, w, 5)
	if !reflect.DeepEqual(c, w.save.Slots[k]) {
		t.Fatal("cancellation cost items")
	}
	job, _ := recipe("reed_coat")
	issue(t, w, k, "craft", "reed_coat")
	steps(t, w, job.duration(c.XP)-1)
	commit := w.commit
	fail := func(Save) error { return errors.New("failed write") }
	w.commit = fail
	if _, err := w.Advance(epoch); !errors.Is(err, ErrStorage) || !reflect.DeepEqual(c, w.save.Slots[k]) {
		t.Fatal("failed craft didn't roll back")
	}
	w.commit = commit
	issue(t, w, k, "craft", "reed_coat")
	steps(t, w, job.duration(c.XP))
	c = w.save.Slots[k]
	if c.Inventory.ReedCoat != 1 || c.XP.Weaving != 45 {
		t.Fatal("bad retry")
	}
	issue(t, w, k, "equip", "reed_coat")
	w.commit = fail
	if _, err := w.Advance(epoch); !errors.Is(err, ErrStorage) || !reflect.DeepEqual(c, w.save.Slots[k]) {
		t.Fatal("failed wear changed ownership")
	}
	w.commit = commit
	issue(t, w, k, "unequip", "tidebrand")
	steps(t, w, 1)
	issue(t, w, k, "equip", "reed_staff")
	steps(t, w, 1)
	got := w.save.Slots[k]
	if got.Hand != "reed_staff" || got.Inventory.Tidebrand != 1 || got.Inventory.ReedStaff != 0 || w.Order(k, Command{Type: "equip", ID: "tidebrand"}, epoch) == nil {
		t.Fatal("hand slot did not swap safely")
	}
}

func TestGearBattleEffectsAndGatherIndependence(t *testing.T) {
	for _, tc := range []struct {
		technique, hand string
		want            int
	}{
		{"power", "tidebrand", 6}, {"quick", "tidebrand", 3}, {"spark", "tidebrand", 4}, {"spark", "reed_staff", 6}, {"power", "reed_staff", 4},
	} {
		w := memory(t)
		a := enter(t, w, "Fern")
		b := enter(t, w, "Pip")
		before := w.Snapshot(a, epoch)
		c := w.save.Slots[a]
		c.Hand = tc.hand
		c.Equipped = "badge"
		c.Apparel = Apparel{Body: "reed_coat", Cape: "wake_cape", Gloves: "kiln_gloves", Boots: "fen_boots", Amulet: "toll_amulet"}
		w.save.Slots[a] = c
		after := w.Snapshot(a, epoch)
		if !reflect.DeepEqual(before.Nodes, after.Nodes) || !reflect.DeepEqual(before.Activities, after.Activities) {
			t.Fatal("gear changed gather")
		}
		engage(t, w, a, "mire")
		view := w.Snapshot(b, epoch).Monsters[1]
		if view.PlayerMaxHP != 14 || view.PlayerHP != 14 || view.GuardSteps != 5 {
			t.Fatal("spectator saw incorrect timing", view)
		}
		issue(t, w, a, "technique", tc.technique)
		steps(t, w, 1)
		if got := 30 - w.active[a].battle.hp; got != tc.want {
			t.Fatalf("%s with %s did %d, want %d", tc.technique, tc.hand, got, tc.want)
		}
		steps(t, w, 7)
		if got := w.active[a].battle.playerHP; got != 11 {
			t.Fatal("badge plus coat", got)
		}
		steps(t, w, 2)
		if w.Order(a, Command{Type: "technique", ID: "ward"}, epoch) == nil {
			t.Fatal("ward outside extended window")
		}
		steps(t, w, 1)
		issue(t, w, a, "technique", "ward")
		steps(t, w, 5)
		if got := w.active[a].battle; got.playerHP != 11 || !got.usedWard {
			t.Fatal("cape timing", got)
		}
		issue(t, w, a, "stop", "")
		engage(t, w, b, "mire")
		if plain := w.Snapshot(a, epoch).Monsters[1]; plain.PlayerMaxHP != 12 || plain.GuardSteps != 4 {
			t.Fatal("bonuses leaked to next player")
		}
	}
}
