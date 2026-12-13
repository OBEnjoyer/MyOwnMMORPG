package game

import (
	"errors"
	"reflect"
	"testing"
)

func TestSoundingsPracticeAndPermanentCredit(t *testing.T) {
	w := memory(t)
	k, other := enter(t, w, "Fern"), enter(t, w, "Pip")
	do := func(kind, id string) {
		t.Helper()
		issue(t, w, k, kind, id)
		steps(t, w, 64)
	}
	reject(t, w, k, "accept", "soundings")
	do("accept", "frame")
	do("gather", "t1")
	do("gather", "r1")
	do("complete", "frame")
	do("accept", "survey")
	do("forage", "herbs")
	do("fish", "pool")
	do("complete", "survey")
	do("craft", "stew")
	do("accept", "soundings")
	do("accept", "colours")
	reject(t, w, k, "accept", "soundings")
	reject(t, w, k, "craft", "chart")
	do("forage", "herbs")
	for _, id := range []string{"flax", "cloth", "board", "rivets", "skiff", "chart"} {
		do("craft", id)
	}
	p := w.save.Slots[k]
	if p.Quests["colours"].Counts["cloth"] != 1 || p.Quests["soundings"].Counts["stew"] != 0 || p.Quests["soundings"].Counts["chart"] != 1 || p.Inventory.Skiff != 1 || p.Inventory.Chart != 1 {
		t.Fatal("incorrect chart, pre-acceptance credit or parallel objectives")
	}
	w.Leave(k)
	enter(t, w, "Fern")
	engage(t, w, k, "mire")
	for i := 0; i < 100 && w.fighter("mire") == k; i++ {
		b := w.active[k].battle
		if b.recovery == 0 {
			move := "quick"
			if b.pulseIn <= 4 && !b.guarding {
				move = "ward"
			}
			issue(t, w, k, "technique", move)
		}
		steps(t, w, 1)
	}
	reject(t, w, k, "complete", "soundings")
	do("fish", "pool")
	do("forage", "herbs")
	do("craft", "stew")
	before := w.save.Slots[k]
	if before.Quests["soundings"].Counts["mire"] != 1 || before.XP.Defence != 25 || before.XP.Attack != 25 {
		t.Fatal("missing combat practice")
	}
	commit := w.commit
	w.commit = func(Save) error { return errors.New("failed save") }
	reject(t, w, k, "complete", "soundings")
	if !reflect.DeepEqual(before, w.save.Slots[k]) {
		t.Fatal("failed claim changed player")
	}
	w.commit = commit
	do("complete", "soundings")
	for range 3 {
		reject(t, w, k, "accept", "soundings")
		reject(t, w, k, "complete", "soundings")
	}
	want := before.XP
	want.Cooking += 20
	want.Boatbuilding += 35
	want.Navigation += 40
	after := w.save.Slots[k]
	if after.XP != want || after.Inventory != before.Inventory || after.Quests["soundings"].Status != "complete" || after.Quests["colours"].Status != "active" || w.Snapshot(other, epoch).Quests[6].Status != "locked" || w.save.Slots[other].XP != (XP{}) {
		t.Fatal("award, isolation or journal", after.XP)
	}
	do("craft", "chart")
	want.Navigation += 20
	if w.save.Slots[k].XP != want || w.save.Slots[k].Inventory.Chart != 2 || w.save.Slots[k].Inventory.Skiff != 1 {
		t.Fatal("repeat practice")
	}
	if err := w.save.Validate(); err != nil {
		t.Fatal(err)
	}
	old := w.save
	old.Version = 18
	if err := old.MigrateOccupancy(); err == nil {
		t.Fatal("quest in incompatible save")
	}
}
