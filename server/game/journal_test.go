package game

import (
	"errors"
	"reflect"
	"testing"
	"time"
)

func issue(t *testing.T, w *World, k, kind, id string) {
	t.Helper()
	if err := w.Order(k, Command{Type: kind, ID: id}, epoch.Add(time.Duration(w.tick)*Step)); err != nil {
		t.Fatalf("%s %s: %v", kind, id, err)
	}
}

func reject(t *testing.T, w *World, k, kind, id string) {
	t.Helper()
	if err := w.Order(k, Command{Type: kind, ID: id}, epoch.Add(time.Duration(w.tick)*Step)); err == nil {
		t.Fatalf("accepted %s %s", kind, id)
	}
}

func TestQuestChainAndIndependentCharacters(t *testing.T) {
	w := memory(t)
	a := enter(t, w, "Aster")
	b := enter(t, w, "Bea")
	initial := w.Snapshot(a, epoch)
	if len(initial.Quests) != 11 || initial.Quests[0].Status != "available" || initial.Quests[1].Status != "locked" || initial.Quests[6].Status != "locked" || len(initial.Skills) != len(tracks) {
		t.Fatal(initial)
	}
	reject(t, w, a, "accept", "unknown")
	reject(t, w, a, "accept", "survey")
	reject(t, w, a, "complete", "frame")
	issue(t, w, a, "accept", "frame")
	reject(t, w, a, "accept", "frame")
	reject(t, w, a, "complete", "frame")
	issue(t, w, a, "gather", "t1")
	steps(t, w, 16)
	reject(t, w, a, "complete", "frame")
	w.Leave(a)
	enter(t, w, "ASTER")
	partial := w.Snapshot(a, epoch).Quests[0]
	if partial.Status != "active" || partial.Objectives[0].Current != 1 {
		t.Fatal(partial)
	}
	issue(t, w, a, "gather", "r1")
	steps(t, w, 22)
	issue(t, w, a, "complete", "frame")
	for range 3 {
		reject(t, w, a, "complete", "frame")
		reject(t, w, a, "accept", "frame")
	}
	s := w.Snapshot(a, epoch)
	if s.Quests[0].Status != "complete" || s.Quests[1].Status != "available" || s.XP.Woodcutting != 20 || s.XP.Mining != 20 || s.XP.Crafting != 10 {
		t.Fatal(s)
	}
	if s.Skills[0].Level != 2 || s.Skills[1].Level != 2 || s.Skills[2].Level != 1 {
		t.Fatal(s.Skills)
	}
	if other := w.Snapshot(b, epoch); other.XP != (XP{}) || other.Quests[0].Status != "available" {
		t.Fatal(other)
	}
	issue(t, w, b, "accept", "frame")
	issue(t, w, a, "accept", "survey")
	reject(t, w, a, "gather", "pool")
	reject(t, w, a, "fish", "herbs")
	issue(t, w, a, "fish", "pool")
	steps(t, w, 25)
	issue(t, w, a, "forage", "herbs")
	steps(t, w, 23)
	issue(t, w, a, "complete", "survey")
	issue(t, w, a, "craft", "badge")
	steps(t, w, 18)
	issue(t, w, a, "equip", "badge")
	steps(t, w, 1)
	issue(t, w, a, "accept", "echo")
	challenge(t, w, a)
	steps(t, w, 32)
	issue(t, w, a, "complete", "echo")
	done := w.Snapshot(a, epoch)
	if len(done.Quests) != 11 || done.Quests[4].Status != "locked" || done.Quests[3].ID != "lantern" || done.Quests[3].Status != "available" || done.Quests[6].Status != "available" || done.Map.Gate.Open {
		t.Fatal("lantern should unlock after echo while the gate remains closed")
	}
	for _, q := range done.Quests[:3] {
		if q.Status != "complete" {
			t.Fatal(q)
		}
		reject(t, w, a, "accept", q.ID)
		reject(t, w, a, "complete", q.ID)
	}
	if done.XP != (XP{Woodcutting: 20, Mining: 20, Crafting: 40, Fishing: 25, Foraging: 25, Harmony: 55}) ||
		done.Inventory.Fish != 1 || done.Inventory.Herbs != 1 || done.Inventory.Chime != 1 {
		t.Fatal(done)
	}
	if w.Snapshot(b, epoch).Quests[0].Objectives[0].Current != 0 {
		t.Fatal("shared quest counts")
	}
	// A separate character can independently earn the same one-time reward.
	issue(t, w, b, "gather", "t2")
	steps(t, w, 24)
	issue(t, w, b, "gather", "r2")
	steps(t, w, 35)
	issue(t, w, b, "complete", "frame")
	if w.save.Slots[b].XP.Mining != 20 || w.save.Slots[a].XP != done.XP {
		t.Fatal("wrong owner")
	}
}

func TestJournalRollbackAtEachBoundary(t *testing.T) {
	w := memory(t)
	k := enter(t, w, "Fern")
	real := w.commit
	fault := func(s Save) error { return errors.New("disk full") }
	w.commit = fault
	if err := w.Order(k, Command{Type: "accept", ID: "frame"}, epoch); !errors.Is(err, ErrStorage) {
		t.Fatal(err)
	}
	if w.Snapshot(k, epoch).Quests[0].Status != "available" {
		t.Fatal("uncommitted accept")
	}
	w.commit = real
	issue(t, w, k, "accept", "frame")
	issue(t, w, k, "gather", "t1")
	steps(t, w, 3+12-1)
	w.commit = fault
	if _, err := w.Advance(epoch); !errors.Is(err, ErrStorage) {
		t.Fatal(err)
	}
	if w.Snapshot(k, epoch).Quests[0].Objectives[0].Current != 0 {
		t.Fatal("leaked progress")
	}
	w.commit = real
	for _, id := range []string{"t1", "r1"} {
		issue(t, w, k, "gather", id)
		steps(t, w, 23)
	}
	before := w.Snapshot(k, epoch)
	writes := 0
	w.commit = func(s Save) error {
		writes++
		c := s.Slots[k]
		if c.Quests["frame"].Status != "complete" || c.XP.Woodcutting != 20 || c.XP.Mining != 20 || c.XP.Crafting != 10 {
			t.Fatal("incomplete transaction")
		}
		return fault(s)
	}
	if err := w.Order(k, Command{Type: "complete", ID: "frame"}, epoch); !errors.Is(err, ErrStorage) {
		t.Fatal(err)
	}
	if writes != 1 || !reflect.DeepEqual(w.Snapshot(k, epoch), before) {
		t.Fatal("partial quest completion")
	}
	w.commit = real
	issue(t, w, k, "complete", "frame")
	reject(t, w, k, "complete", "frame")
	if w.save.Slots[k].XP.Crafting != 10 {
		t.Fatal("incorrect retry")
	}
}

func TestSkillCurvesAndRepeatableActivities(t *testing.T) {
	w, k := provision(t)
	for _, tc := range []struct{ kind, id string }{{"fish", "pool"}, {"forage", "herbs"}, {"craft", "inlay"}} {
		for range 2 {
			issue(t, w, k, tc.kind, tc.id)
			steps(t, w, 60)
		}
	}
	c := w.save.Slots[k]
	if c.Inventory.Inlay != 2 || c.Inventory.Fish != 2 || c.Inventory.Herbs != 2 ||
		c.XP.Crafting != 40 || activities[0].work(c.XP).Steps != 15 || resources[0].work(c.XP).Steps != 12 || c.craftSteps() != 5 {
		t.Fatal(c)
	}
	if c.Quests.snapshot()[1].Objectives[0].Current != 0 {
		t.Fatal("pre-acceptance credit")
	}
	for _, track := range tracks {
		for n := 1; n <= LevelCap; n++ {
			var xp XP
			*xp.counter(track.ID) = threshold(n)
			for _, skill := range xp.skills() {
				if skill.ID == track.ID {
					if skill.Level != n || skill.Floor != threshold(n) || (n < LevelCap && skill.Next != threshold(n+1)) || (n == LevelCap && skill.Next != 0) {
						t.Fatal(skill)
					}
				} else if skill.Level != 1 {
					t.Fatal("non-independent skills", skill)
				}
			}
		}
	}
}

func TestJournalIntegrity(t *testing.T) {
	for _, j := range []Journal{
		{"frame": {Status: "complete", Counts: map[string]int{}}},
		{"echo": {Status: "active", Counts: map[string]int{}}},
		{"frame": {Status: "active", Counts: map[string]int{"tree": 2}}},
		{"frame": {Status: "active", Counts: map[string]int{"other": 1}}},
		{"missing": {Status: "active", Counts: map[string]int{}}},
	} {
		if j.validate() == nil {
			t.Fatal("accepted invalid save", j)
		}
	}
}
