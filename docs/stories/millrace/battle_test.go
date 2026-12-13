package millrace

import (
	"errors"
	"reflect"
	"testing"
)

func creature(t *testing.T) Creature {
	t.Helper()
	s, err := Load("millrace.json")
	if err != nil {
		t.Fatal(err)
	}
	return s.Creature
}

func recoveryOf(move string) int {
	return map[string]int{"quick": 2, "power": 5, "spark": 3}[move]
}

// attentive counts the knocks: Ward in the window, attack only when the
// attack's recovery still leaves time to Ward.
func attentive(move string) Player {
	return func(b *Battle) string {
		if b.PulseIn <= b.C.GuardSteps {
			if !b.Guarding {
				return "ward"
			}
			return ""
		}
		if b.PulseIn-recoveryOf(move)-1 >= 1 {
			return move
		}
		return ""
	}
}

// careless ignores the creature and attacks whenever it can.
func careless(move string) Player { return func(*Battle) string { return move } }

// The pulse length on the server's first beat is PulseSteps. The knock
// phrase must start with the beat that matches it.
func TestFirstBeatIsTheBasePulse(t *testing.T) {
	c := creature(t)
	if got := Engage(c, Skills{}).PulseIn; got != 12 || c.Steps(0) != 12 {
		t.Fatalf("first beat %d, want the base pulse of 12", got)
	}
}

// Each beat shows exactly as many knocks as its count, one gap apart, and
// the pulse lands one gap after the last knock.
func TestKnocksTellTheTiming(t *testing.T) {
	c := creature(t)
	b := Fight(Engage(c, Skills{}), attentive("quick"), 400)
	if b.Over != "victory" || len(b.Pulses) < len(c.Phrase) {
		t.Fatalf("fight ended %q after %d pulses", b.Over, len(b.Pulses))
	}
	start := 0
	for beat, pulse := range b.Pulses {
		var knocks []int
		for _, k := range b.Knocks {
			if k > start && k < pulse {
				knocks = append(knocks, k)
			}
		}
		want := c.Phrase[beat%len(c.Phrase)]
		if len(knocks) != want {
			t.Fatalf("beat %d showed %d knocks, want %d", beat, len(knocks), want)
		}
		for i := 1; i < len(knocks); i++ {
			if knocks[i]-knocks[i-1] != c.KnockGap {
				t.Fatalf("beat %d knocks %v are not one gap apart", beat, knocks)
			}
		}
		if pulse-knocks[len(knocks)-1] != c.KnockGap {
			t.Fatalf("beat %d: pulse at %d, last knock at %d", beat, pulse, knocks[len(knocks)-1])
		}
		// The first knock gives at least one full gap of warning before
		// the Ward window closes, even on a single-knock beat.
		if pulse-knocks[0] < c.KnockGap {
			t.Fatalf("beat %d: only %d ticks from first knock to pulse", beat, pulse-knocks[0])
		}
		start = pulse
	}
}

func TestRhythmIsDistinctFromEveryOtherCreature(t *testing.T) {
	c := creature(t)
	var cycle []int
	for beat := range c.Phrase {
		cycle = append(cycle, c.Steps(beat))
	}
	if !reflect.DeepEqual(cycle, []int{12, 9, 12, 6}) {
		t.Fatalf("cycle %v", cycle)
	}
	for id, other := range existingRhythms {
		if sameCycle(cycle, other) {
			t.Fatalf("same rhythm as %s", id)
		}
	}
	if !sameCycle([]int{9, 12, 6, 12}, cycle) || sameCycle([]int{12, 6, 9, 12}, cycle) {
		t.Fatal("sameCycle compares rotations only")
	}
}

// Fair at zero combat XP and with no gear: counting the knocks wins with
// any attack. Ignoring them loses.
func TestCountingWinsAndIgnoringLoses(t *testing.T) {
	c := creature(t)
	for _, move := range []string{"quick", "spark", "power"} {
		b := Fight(Engage(c, Skills{}), attentive(move), 2000)
		if b.Over != "victory" || b.PlayerHP != c.PlayerMaxHP {
			t.Errorf("attentive %s: %q with %d HP after %d ticks", move, b.Over, b.PlayerHP, b.Tick)
		}
		if b.Tick > 240 {
			t.Errorf("attentive %s took %d ticks (%.0f s)", move, b.Tick, float64(b.Tick)/4)
		}
		t.Logf("attentive %s: won in %d ticks (%.1f s), %d wards", move, b.Tick, float64(b.Tick)/4, b.Wards)
	}
	for _, move := range []string{"quick", "spark", "power"} {
		b := Fight(Engage(c, Skills{}), careless(move), 2000)
		if b.Over != "defeat" {
			t.Errorf("careless %s: %q with creature at %d HP", move, b.Over, b.HP)
		}
	}
	// A trained fighter can win carelessly, as with the other creatures.
	if b := Fight(Engage(c, Skills{Attack: 1000, Defence: 1000}), careless("quick"), 2000); b.Over != "victory" {
		t.Errorf("trained careless fighter: %q", b.Over)
	}
}

func TestLateOrEarlyWardIsRefused(t *testing.T) {
	c := creature(t)
	b := Engage(c, Skills{})
	for b.PulseIn > c.GuardSteps+1 {
		b.Step()
	}
	if err := b.Use("ward"); !errors.Is(err, ErrWindow) {
		t.Fatalf("ward at %d: %v", b.PulseIn, err)
	}
	b.Step()
	if err := b.Use("ward"); err != nil {
		t.Fatalf("ward at %d: %v", b.PulseIn, err)
	}
	if err := b.Use("quick"); !errors.Is(err, ErrWait) {
		t.Fatalf("second move in one tick: %v", err)
	}
	if err := b.Use("sing"); !errors.Is(err, ErrWait) && !errors.Is(err, ErrMove) {
		t.Fatalf("unknown move: %v", err)
	}
}

// Warding alone cannot hold the shared creature forever.
func TestWardingAloneLetsItSlipAway(t *testing.T) {
	c := creature(t)
	b := Fight(Engage(c, Skills{}), func(b *Battle) string { return "ward" }, 2000)
	if b.Over != "slipped" || b.Tick != 80 {
		t.Fatalf("%q after %d ticks", b.Over, b.Tick)
	}
	if item, xp := b.Reward(); item != "" || xp != nil {
		t.Fatal("slipping away paid a reward")
	}
}

func TestVictoryPaysOneAwardPerTechnique(t *testing.T) {
	c := creature(t)
	b := Fight(Engage(c, Skills{}), attentive("quick"), 2000)
	item, xp := b.Reward()
	if item != "perch" || !reflect.DeepEqual(xp, map[string]int{"attack": 20, "defence": 20}) {
		t.Fatalf("%q %v", item, xp)
	}
}

// Observers and the challenger must see the same fight from the same inputs.
func TestSameInputsSameFight(t *testing.T) {
	c := creature(t)
	a := Fight(Engage(c, Skills{Attack: 80}), attentive("spark"), 2000)
	b := Fight(Engage(c, Skills{Attack: 80}), attentive("spark"), 2000)
	if !reflect.DeepEqual(a, b) {
		t.Fatal("two identical duels differed")
	}
}
