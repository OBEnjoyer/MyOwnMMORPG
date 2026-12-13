package game

import (
	"errors"
	"reflect"
	"testing"
	"time"
)

func engage(t *testing.T, w *World, k, id string) {
	t.Helper()
	issue(t, w, k, "engage", id)
	steps(t, w, len(w.active[k].path)+1)
	if w.fighter(id) != k {
		t.Fatal("no opponent")
	}
}

// Make decisions from the public timing window, without mutating health,
// so balance changes that make a starter fight unwinnable are visible.
func attempt(t *testing.T, id string, ward bool, expected bool) {
	t.Helper()
	w := memory(t)
	w.roll = func(n int) int { return n - 1 }
	k := enter(t, w, "Fern")
	engage(t, w, k, id)
	m, _ := beast(id)
	for i := 0; i < 100 && w.fighter(id) != ""; i++ {
		b := w.active[k].battle
		if b.recovery == 0 {
			move := "power"
			if ward {
				move = "quick"
				if b.pulseIn <= m.GuardSteps && !b.guarding {
					move = "ward"
				}
			}
			issue(t, w, k, "technique", move)
		}
		steps(t, w, 1)
	}
	c := w.save.Slots[k]
	if w.fighter(id) != "" || (*c.Inventory.stack(m.Common) == 1) != expected || *c.Inventory.stack(m.Rare) != 0 {
		t.Fatal(id, ward, c)
	}
	if !expected && (c.Tile != (Tile{10, 8}) || c.XP != (XP{})) {
		t.Fatal("unsafe defeat", c)
	}
	if expected && ward && (c.XP.Attack != m.XP || c.XP.Defence != m.XP) {
		t.Fatal("wrong practice awards", c.XP)
	}
	if expected && !ward && c.XP.Strength != m.XP {
		t.Fatal("power award", c)
	}
}

func TestMonsterBalance(t *testing.T) {
	attempt(t, "glimmer", false, true)
	attempt(t, "mire", false, false)
	attempt(t, "mire", true, true)
}

func TestMonsterLootOdds(t *testing.T) {
	for _, m := range monsters {
		expected := map[string]int{"glimmer": 100000, "mire": 5000, "veil": 1250, "weaver": 625, "racehob": 10000}[m.ID]
		if m.RareOneIn != expected {
			t.Fatal(m)
		}
		// Exhaust the server's discrete roll domain. Avoid probabilistic tests.
		hits := 0
		for roll := range expected {
			var c Character
			m.reward(&c, battle{}, func(n int) int {
				if n != expected {
					t.Fatal(n)
				}
				return roll
			})
			if *c.Inventory.stack(m.Common) != 1 {
				t.Fatal("common drop missing")
			}
			hits += *c.Inventory.stack(m.Rare)
		}
		if hits != 1 {
			t.Fatal("incorrect odds", hits)
		}
	}
}

func TestMonsterInputsTimingAndRelease(t *testing.T) {
	w := memory(t)
	a, b := enter(t, w, "Fern"), enter(t, w, "Milo")
	reject(t, w, a, "technique", "quick")
	reject(t, w, a, "engage", "missing")
	issue(t, w, a, "engage", "glimmer")
	reject(t, w, a, "technique", "quick")
	steps(t, w, len(w.active[a].path)+1)
	reject(t, w, b, "engage", "glimmer")
	reject(t, w, b, "technique", "power")
	reject(t, w, a, "technique", "ward")
	reject(t, w, a, "technique", "unknown")
	issue(t, w, a, "technique", "quick")
	reject(t, w, a, "technique", "spark")
	steps(t, w, 1)
	reject(t, w, a, "technique", "power")
	seen := w.Snapshot(b, epoch)
	if seen.Monsters[0].Opponent != "Fern" || seen.Monsters[0].HP != 10 || seen.Monsters[0].Recovery != 2 ||
		seen.Players[0].MonsterID != "glimmer" || seen.Players[0].Technique != "quick" || seen.Encounter.Phase != "ready" {
		t.Fatal(seen.Monsters, seen.Players)
	}
	steps(t, w, 8)
	issue(t, w, a, "technique", "ward")
	steps(t, w, 1)
	if w.active[a].battle.playerHP != 12 || w.active[a].battle.guarding {
		t.Fatal("last tick ward failed")
	}
	w.Leave(a)
	enter(t, w, "FERN")
	if w.fighter("glimmer") != "" || w.save.Slots[a].XP != (XP{}) {
		t.Fatal("disconnect retained battle")
	}
	engage(t, w, b, "glimmer")
	engage(t, w, a, "mire")
	issue(t, w, b, "stop", "")
	if w.fighter("glimmer") != "" || w.fighter("mire") != a {
		t.Fatal("cross encounter cancellation")
	}
}

func TestMonsterSimultaneousClaimsAndTimeout(t *testing.T) {
	w := memory(t)
	for _, name := range []string{"Fern", "Milo"} {
		k := enter(t, w, name)
		c := w.save.Slots[k]
		c.Tile = Tile{3, 11}
		w.save.Slots[k] = c
		issue(t, w, k, "engage", "glimmer")
	}
	notices, err := w.Advance(epoch)
	k := w.fighter("glimmer")
	if err != nil || len(notices) != 1 || k == "" || notices[0].Key == k {
		t.Fatal(k, notices, err)
	}
	for range 80 {
		if w.active[k].battle.pulseIn == 2 {
			issue(t, w, k, "technique", "ward")
		}
		steps(t, w, 1)
	}
	if w.fighter("glimmer") != "" || w.save.Slots[k].XP != (XP{}) {
		t.Fatal("stalled encounter")
	}
}

func TestMonsterAtomicRareAndFailure(t *testing.T) {
	w := memory(t)
	k := enter(t, w, "Fern")
	w.roll = func(int) int { return 0 }
	engage(t, w, k, "glimmer")
	before := w.save.Slots[k]
	for range 2 {
		issue(t, w, k, "technique", "power")
		steps(t, w, 6)
	}
	issue(t, w, k, "technique", "power")
	w.commit = func(s Save) error {
		c := s.Slots[k]
		if c.XP.Strength != 10 || c.Inventory.Dust != 1 || c.Inventory.MoonGlass != 1 || s.MonsterReadyAt["glimmer"] == 0 {
			t.Fatal("incomplete transaction", c)
		}
		return errors.New("disk offline")
	}
	if _, err := w.Advance(epoch); !errors.Is(err, ErrStorage) {
		t.Fatal(err)
	}
	if !reflect.DeepEqual(w.save.Slots[k], before) || len(w.save.MonsterReadyAt) > 0 || w.fighter("glimmer") != "" {
		t.Fatal("leaked failed victory")
	}
	w.commit = func(s Save) error { return s.Validate() }
	engage(t, w, k, "glimmer")
	for range 3 {
		issue(t, w, k, "technique", "power")
		steps(t, w, 6)
	}
	c := w.save.Slots[k]
	if c.Inventory.Dust != 1 || c.Inventory.MoonGlass != 1 || c.XP.Strength != 10 {
		t.Fatal(c)
	}
	reject(t, w, k, "engage", "glimmer")
	reject(t, w, k, "technique", "power")
	steps(t, w, int(monsterRest/Step))
	c.Inventory.Dust = MaxStack
	w.save.Slots[k] = c
	reject(t, w, k, "engage", "glimmer")
}

func TestMonsterGearAndLevelEffects(t *testing.T) {
	for _, tc := range []struct {
		badge            bool
		rank, hp, player int
	}{{false, 1, 9, 9}, {true, 1, 9, 10}, {true, 2, 8, 11}} {
		w := memory(t)
		k := enter(t, w, "Fern")
		c := w.save.Slots[k]
		if tc.badge {
			c.Equipped = "badge"
		}
		c.XP.Defence = threshold(tc.rank)
		c.XP.Magic = threshold(tc.rank)
		w.save.Slots[k] = c
		engage(t, w, k, "glimmer")
		issue(t, w, k, "technique", "spark")
		steps(t, w, 10)
		state := w.Snapshot(k, time.Now()).Monsters[0]
		if state.HP != tc.hp || state.PlayerHP != tc.player || state.PulseDamage != 12-tc.player {
			t.Fatal(state)
		}
	}
}
