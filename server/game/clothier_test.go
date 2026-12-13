package game

import (
	"errors"
	"reflect"
	"testing"
)

func TestColourStoryFromNewSlot(t *testing.T) {
	w := memory(t)
	a, b := enter(t, w, "Fern"), enter(t, w, "Pip")
	do := func(kind, id string) { t.Helper(); issue(t, w, a, kind, id); steps(t, w, 64) }
	reject(t, w, a, "accept", "colours")
	do("accept", "frame")
	do("gather", "t1")
	do("gather", "r1")
	do("complete", "frame")
	do("accept", "survey")
	do("forage", "herbs")
	do("fish", "pool")
	do("complete", "survey")
	do("craft", "flax") // practice before accepting gives no objective credit
	do("accept", "colours")
	reject(t, w, a, "complete", "colours")
	do("forage", "herbs2")
	do("forage", "herbs")
	do("craft", "flax")
	do("craft", "cloth")
	reject(t, w, a, "complete", "colours")
	if got := w.Snapshot(a, epoch).Quests[5].Objectives[1].Current; got != 1 {
		t.Fatal("flax count", got)
	}
	w.Leave(a)
	enter(t, w, "Fern")
	do("forage", "herbs")
	do("craft", "flax")
	before := w.save.Slots[a]
	commit := w.commit
	w.commit = func(Save) error { return errors.New("disk full") }
	reject(t, w, a, "complete", "colours")
	if !reflect.DeepEqual(before, w.save.Slots[a]) || w.Snapshot(a, epoch).Clothier.Options[1].Owned {
		t.Fatal("failed write unlocked colour")
	}
	w.commit = commit
	issue(t, w, a, "complete", "colours")
	want := before.XP
	want.Weaving += 25
	want.Foraging += 15
	want.Gardening += 20
	for range 4 {
		reject(t, w, a, "accept", "colours")
		reject(t, w, a, "complete", "colours")
	}
	s := w.Snapshot(a, epoch)
	if s.XP != want || s.Inventory != before.Inventory || s.Quests[5].Status != "complete" || s.Quests[2].Status != "available" || !s.Clothier.Options[1].Owned || s.Players[0].Dye != "home" {
		t.Fatal("wrong settlement", s.XP, s.Clothier)
	}
	if err := w.Order(a, Command{Type: "move", Tile: s.Clothier.Tile}, epoch); err != nil {
		t.Fatal(err)
	}
	steps(t, w, 30)
	issue(t, w, a, "wear_dye", "kingfisher")
	other := w.Snapshot(b, epoch)
	if other.Players[0].Dye != "kingfisher" || other.Players[1].Dye != "home" || other.Clothier.Options[1].Owned || other.Quests[5].Status != "locked" || other.XP != (XP{}) {
		t.Fatal("private wardrobe or visible colour", other.Players)
	}
	issue(t, w, a, "wear_dye", "home")
	if err := w.save.Validate(); err != nil {
		t.Fatal(err)
	}
}

func TestClothierChecksLocationPriceAndRollback(t *testing.T) {
	w := memory(t)
	a := enter(t, w, "Fern")
	c := w.save.Slots[a]
	c.Bank = Bank{Revision: 1, Items: Inventory{Marks: 80}}
	w.save.Slots[a] = c
	reject(t, w, a, "buy_dye", "madder")
	c.Tile = dyeCounter
	w.save.Slots[a] = c
	reject(t, w, a, "buy_dye", "madder")
	c.Inventory.Marks = 20
	w.save.Slots[a] = c
	w.active[a] = plan{target: "t1"}
	reject(t, w, a, "buy_dye", "saffron")
	w.active[a] = plan{}
	for _, id := range []string{"home", "kingfisher", "unknown"} {
		reject(t, w, a, "buy_dye", id)
		reject(t, w, a, "wear_dye", id)
	}
	for _, id := range []string{"saffron", "madder"} {
		reject(t, w, a, "wear_dye", id)
		old := w.save.Slots[a]
		commit := w.commit
		w.commit = func(Save) error { return errors.New("disk full") }
		reject(t, w, a, "buy_dye", id)
		if !reflect.DeepEqual(old, w.save.Slots[a]) {
			t.Fatal("failed purchase debited marks")
		}
		w.commit = commit
		issue(t, w, a, "buy_dye", id)
		reject(t, w, a, "buy_dye", id)
		if w.save.Slots[a].dyeID() != old.dyeID() {
			t.Fatal("purchase changed clothing")
		}
		issue(t, w, a, "wear_dye", id)
		reject(t, w, a, "wear_dye", id)
	}
	for range 3 {
		issue(t, w, a, "wear_dye", "home")
		issue(t, w, a, "wear_dye", "madder")
	}
	got := w.save.Slots[a]
	if got.Inventory.Marks != 6 || got.Bank != c.Bank || got.XP != c.XP || !got.Wardrobe.Saffron || !got.Wardrobe.Madder {
		t.Fatal("price or progress", got)
	}
	if err := w.save.Validate(); err != nil {
		t.Fatal(err)
	}
	for _, bad := range []string{"home", "unknown", "kingfisher", "madder", "saffron"} {
		c.Wardrobe = Wardrobe{Selected: bad}
		w.save.Slots[a] = c
		if w.save.Validate() == nil {
			t.Fatal("invalid colour in save", bad)
		}
	}
	w.save.Slots[a] = got
	w.save.Version = 17
	if w.save.MigrateOccupancy() == nil {
		t.Fatal("wardrobe in pre-18 save")
	}
}
