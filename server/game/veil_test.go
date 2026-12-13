package game

import (
	"errors"
	"reflect"
	"testing"
	"time"
)

func starwellVisitor(t *testing.T, w *World, name string) string {
	t.Helper()
	k := enter(t, w, name)
	c := w.save.Slots[k]
	c.Quests = reachedRidge()
	c.Quests["lantern"] = Progress{"complete", map[string]int{"rowan": 1, "cloth": 1, "glimmer": 1}}
	c.XP.Fishing = threshold(3)
	c.XP.Foraging = threshold(3)
	c.Tile = Tile{30, 4}
	w.save.Slots[k] = c
	if err := w.save.Validate(); err != nil {
		t.Fatal(err)
	}
	return k
}

// Play using only the information the UI sees. Check that the second
// client sees exactly the same countdown, including each change of pace.
func duelVeilfin(t *testing.T, w *World, k, other string, guard bool) int {
	t.Helper()
	engage(t, w, k, "veil")
	pulses := 0
	prior := 0
	for ticks := 0; ticks < 180; ticks++ {
		now := epoch.Add(time.Duration(w.tick) * Step)
		s := w.Snapshot(k, now)
		m := s.Monsters[2]
		if m.Opponent == "" {
			return ticks
		}
		if m.PulseIn > prior && prior != 0 {
			pulses++
		}
		rhythm, interval := "swell", 10
		if pulses%2 != 0 {
			rhythm, interval = "rush", 7
		}
		if m.Locked || m.Requires != "lantern" || m.PulseSteps != interval || m.Rhythm != rhythm ||
			m.PulseIn > interval || m.PulseIn < 1 || (prior == 1 && m.PulseIn != interval) {
			t.Fatal("bad rhythm", pulses, m)
		}
		prior = m.PulseIn
		if other != "" {
			witness := w.Snapshot(other, now).Monsters[2]
			if !witness.Locked {
				t.Fatal("spectator inherited permission")
			}
			witness.Locked = false
			if witness != m {
				t.Fatal("spectator mismatch", witness, m)
			}
		}
		if m.Recovery == 0 {
			move := "power"
			if guard {
				move = "quick"
				if !m.Guarding && m.PulseIn <= m.GuardSteps {
					move = "ward"
				}
			}
			issue(t, w, k, "technique", move)
		}
		steps(t, w, 1)
	}
	t.Fatal("encounter failed to conclude")
	return 0
}

func TestVeilfinAccessBalanceAndEquipment(t *testing.T) {
	for _, test := range []struct {
		name          string
		guard, geared bool
	}{
		{"rush", false, false}, {"listen", true, false}, {"gloves", true, true},
	} {
		t.Run(test.name, func(t *testing.T) {
			w := memory(t)
			w.roll = func(n int) int { return n - 1 }
			k := starwellVisitor(t, w, "Fern")
			b := enter(t, w, "Pip")
			reject(t, w, b, "accept", "thread")
			reject(t, w, b, "engage", "veil")
			issue(t, w, k, "accept", "thread")
			if test.geared {
				c := w.save.Slots[k]
				c.Gloves = "kiln_gloves"
				c.Boots = "fen_boots"
				c.Cape = "wake_cape"
				w.save.Slots[k] = c
			}
			ticks := duelVeilfin(t, w, k, b, test.guard)
			c := w.save.Slots[k]
			t.Logf("resolved in %d ticks", ticks)
			if err := w.save.Validate(); err != nil {
				t.Fatal(err)
			}
			if !test.guard {
				if c.Tile != (Tile{10, 8}) || c.Inventory != (Inventory{}) || c.XP.Strength != 0 || c.Quests["thread"].Counts["veil"] != 0 {
					t.Fatal("loss granted rewards")
				}
				return
			}
			if c.XP.Attack != 45 || c.XP.Defence != 45 || c.XP.Magic != 0 || c.XP.Strength != 0 ||
				c.Inventory.VeilScale != 1 || c.Inventory.NightPearl != 0 || c.Quests["thread"].Counts["veil"] != 1 {
				t.Fatal("win", c)
			}
			if w.save.Slots[b].XP != (XP{}) || w.save.Slots[b].Inventory != (Inventory{}) {
				t.Fatal("shared payout")
			}
			reject(t, w, k, "engage", "veil")
			reject(t, w, k, "complete", "thread")
		})
	}
}

func TestVeilfinStoryRestartAndMarket(t *testing.T) {
	w := memory(t)
	k := starwellVisitor(t, w, "Fern")
	w.roll = func(n int) int {
		if n != 1250 {
			t.Fatal("wrong probability")
		}
		return 0
	}
	issue(t, w, k, "accept", "thread")
	for _, task := range []struct{ what, id string }{{"fish", "pool3"}, {"forage", "herbs3"}} {
		issue(t, w, k, task.what, task.id)
		steps(t, w, 60)
	}
	duelVeilfin(t, w, k, "", true)
	rest := w.save.MonsterReadyAt["veil"]
	var err error
	w, err = New(w.save, func(s Save) error { return s.Validate() })
	if err != nil {
		t.Fatal(err)
	}
	k = enter(t, w, "Fern")
	before := w.save.Slots[k]
	if before.Inventory.NightPearl != 1 || before.Inventory.VeilScale != 1 || rest == 0 || w.save.MonsterReadyAt["veil"] != rest {
		t.Fatal("lost loot or rest time")
	}
	commit := w.commit
	w.commit = func(Save) error { return errors.New("full disk") }
	if err := w.Order(k, Command{Type: "complete", ID: "thread"}, epoch); !errors.Is(err, ErrStorage) || !reflect.DeepEqual(w.save.Slots[k], before) {
		t.Fatal("partial story")
	}
	w.commit = commit
	issue(t, w, k, "complete", "thread")
	for _, cmd := range []string{"accept", "complete"} {
		reject(t, w, k, cmd, "thread")
	}
	for _, item := range []string{"veil_scale", "night_pearl"} {
		issue(t, w, k, "sell", item)
		steps(t, w, 50)
	}
	got := w.save.Slots[k]
	want := before.XP
	want.Fishing += 45
	want.Foraging += 45
	want.Magic += 30
	if got.XP != want || got.Quests["thread"].Status != "complete" || got.Inventory.Marks != 252 ||
		got.Inventory.VeilScale != 0 || got.Inventory.NightPearl != 0 {
		t.Fatal(got)
	}
}
