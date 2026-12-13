package game

import (
	"errors"
	"reflect"
	"testing"
)

// Work entirely from the visible warning window. A Spark instead of
// Quick can win while deliberately leaving the counter unused.
func fightForChord(t *testing.T, w *World, k, move string, onCounter func()) error {
	t.Helper()
	seen := false
	for i := 0; i < 250 && w.fighter("weaver") == k; i++ {
		m := w.Snapshot(k, epoch).Monsters[3]
		if m.Recovery == 0 {
			id := move
			if m.PulseIn <= m.GuardSteps && !m.Guarding {
				id = "ward"
			}
			issue(t, w, k, "technique", id)
		}
		if _, err := w.Advance(epoch); err != nil {
			return err
		}
		if !seen && w.active[k].battle.overtone {
			seen = true
			if onCounter != nil {
				onCounter()
				return nil
			}
		}
	}
	if w.fighter("weaver") != "" {
		t.Fatal("fight timed out")
	}
	return nil
}

func TestOvertoneCounterOnlyOnVictory(t *testing.T) {
	for _, outcome := range []string{"spark", "retreat", "failed save", "late acceptance", "victory"} {
		t.Run(outcome, func(t *testing.T) {
			w, k, other := newWeaver(t)
			reject(t, w, other, "accept", "overtone")
			if outcome == "late acceptance" {
				// Build and use the first counter before accepting.
				for _, interval := range []int{12, 7, 6} {
					steps(t, w, interval-1)
					issue(t, w, k, "technique", "ward")
					steps(t, w, 1)
				}
				steps(t, w, 1)
				issue(t, w, k, "technique", "quick")
				steps(t, w, 1)
				if w.active[k].battle.hp != 52 {
					t.Fatal("expected counter")
				}
			}
			issue(t, w, k, "accept", "overtone")
			before := w.save.Slots[k]
			move := "quick"
			var retreat func()
			switch outcome {
			case "spark", "late acceptance":
				move = "spark"
			case "retreat":
				retreat = func() { issue(t, w, k, "stop", "") }
			case "failed save":
				w.commit = func(Save) error { return errors.New("storage") }
			}
			err := fightForChord(t, w, k, move, retreat)
			if (outcome == "failed save") != errors.Is(err, ErrStorage) {
				t.Fatal("save status", err)
			}
			c := w.save.Slots[k]
			if (c.Quests["overtone"].Counts["counter"] == 1) != (outcome == "victory") {
				t.Fatal("counter credit", c.Quests["overtone"])
			}
			if outcome == "failed save" || outcome == "retreat" {
				if !reflect.DeepEqual(before, c) {
					t.Fatal("uncommitted progress")
				}
			} else if c.Inventory.Chitin != 1 {
				t.Fatal("expected ordinary loot")
			}
			reject(t, w, k, "complete", "overtone")
		})
	}
}

func TestOvertoneAtomicClaim(t *testing.T) {
	w, k, other := newWeaver(t)
	c := w.save.Slots[k]
	c.Inventory = Inventory{Chart: 1, Plate: 1, Bellwork: 1, Chitin: 1}
	w.save.Slots[k] = c
	issue(t, w, k, "accept", "overtone")
	reject(t, w, k, "accept", "overtone")
	if len(w.save.Slots[k].Quests["overtone"].Counts) != 0 {
		t.Fatal("existing goods counted")
	}
	if err := fightForChord(t, w, k, "quick", nil); err != nil {
		t.Fatal(err)
	}
	issue(t, w, k, "craft", "bellwork")
	steps(t, w, 72)
	before := w.save.Slots[k]
	if before.Inventory.Bellwork != 2 || before.XP.Restoration != 25 || before.Quests["overtone"].Counts["bellwork"] != 1 {
		t.Fatal("fitting")
	}
	save := w.commit
	w.commit = func(Save) error { return errors.New("storage") }
	reject(t, w, k, "complete", "overtone")
	if !reflect.DeepEqual(before, w.save.Slots[k]) {
		t.Fatal("uncommitted claim")
	}
	w.commit = save
	issue(t, w, k, "complete", "overtone")
	reject(t, w, k, "complete", "overtone")
	reject(t, w, k, "accept", "overtone")
	after := w.save.Slots[k]
	if after.Inventory != before.Inventory || after.XP != (XP{Attack: 105, Defence: 105, Restoration: 80}) || w.save.Slots[other].XP != (XP{}) {
		t.Fatal("wrong award", after.XP)
	}
	old := w.save
	old.Version = 22
	if old.MigrateOccupancy() == nil {
		t.Fatal("early quest in format 22")
	}
}
