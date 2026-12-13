package millrace

import "errors"

// Skills is the challenger's combat XP. Gear is left out: the encounter
// must be winnable without it, and gear bonuses are unchanged by this quest.
type Skills struct{ Attack, Strength, Defence, Magic int }

func level(xp int) int {
	l := 1
	for 20*l*l <= xp {
		l++
	}
	return l
}

// Battle follows playBattle on main at 947fa9d, without equipment.
// Each Tick resolves the pending technique, then advances the pulse.
type Battle struct {
	C        Creature
	S        Skills
	HP       int
	PlayerHP int
	PulseIn  int
	Beat     int
	Recovery int
	Pending  string
	Guarding bool
	Inactive int
	Used     map[string]bool
	Over     string // "", "victory", "defeat" or "slipped"
	Tick     int
	Knocks   []int // ticks on which a knock was shown
	Pulses   []int // ticks on which a pulse landed
	Wards    int   // pulses blocked
}

var (
	ErrWait   = errors.New("Wait for your next move.")
	ErrWindow = errors.New("Ward during the pulse warning.")
	ErrOver   = errors.New("The encounter is over.")
	ErrMove   = errors.New("Unknown technique.")
)

// Engage starts a duel. The first pulse uses beat 0, which on the server
// is the creature's base PulseSteps. Steps(0) must equal it.
func Engage(c Creature, s Skills) *Battle {
	return &Battle{C: c, S: s, HP: c.MaxHP, PlayerHP: c.PlayerMaxHP, PulseIn: c.Steps(0), Used: map[string]bool{}}
}

// Knocking reports whether the creature knocks on a beat with this many
// ticks left. Knocks fall on every multiple of the gap below the beat's
// length, so a beat of n knocks shows exactly n and the pulse lands on
// the beat where the next one would be.
func (c Creature) Knocking(beat, pulseIn int) bool {
	return pulseIn > 0 && pulseIn < c.Steps(beat) && pulseIn%c.KnockGap == 0
}

// Use queues a technique, with the server's checks.
func (b *Battle) Use(move string) error {
	switch {
	case b.Over != "":
		return ErrOver
	case b.Pending != "" || b.Recovery > 0:
		return ErrWait
	}
	switch move {
	case "quick", "power", "spark":
	case "ward":
		if b.PulseIn > b.C.GuardSteps || b.Guarding {
			return ErrWindow
		}
	default:
		return ErrMove
	}
	b.Pending = move
	return nil
}

// Step advances one server tick.
func (b *Battle) Step() {
	if b.Over != "" {
		return
	}
	b.Tick++
	b.Inactive++
	if b.Pending != "" && b.Pending != "ward" {
		b.Inactive = 0
	}
	if b.Inactive >= 80 {
		b.Over = "slipped"
		return
	}
	if b.Recovery > 0 {
		b.Recovery--
	}
	if b.Pending != "" {
		move := b.Pending
		b.Pending = ""
		switch move {
		case "quick":
			b.HP -= 2 + min(3, level(b.S.Attack)/2)
			b.Recovery = 2
		case "power":
			b.HP -= 4 + min(4, level(b.S.Strength)/2)
			b.Recovery = 5
		case "spark":
			b.HP -= 3 + min(4, level(b.S.Magic)/2)
			b.Recovery = 3
		case "ward":
			b.Guarding = true
			b.Recovery = 1
		}
		if move != "ward" {
			b.Used[move] = true
		}
	}
	if b.HP <= 0 {
		b.Over = "victory"
		return
	}
	b.PulseIn--
	if b.PulseIn == 0 {
		b.Pulses = append(b.Pulses, b.Tick)
		if b.Guarding {
			b.Used["ward"] = true
			b.Wards++
		} else {
			protection := min(2, level(b.S.Defence)/2)
			b.PlayerHP -= max(1, b.C.Damage-protection)
		}
		b.Guarding = false
		b.Beat++
		b.PulseIn = b.C.Steps(b.Beat)
		if b.PlayerHP <= 0 {
			b.Over = "defeat"
		}
		return
	}
	if b.C.Knocking(b.Beat, b.PulseIn) {
		b.Knocks = append(b.Knocks, b.Tick)
	}
}

// Reward is what a victory pays on the server: the common item and one
// XP award per technique used, however often it was pressed.
func (b *Battle) Reward() (item string, xp map[string]int) {
	if b.Over != "victory" {
		return "", nil
	}
	xp = map[string]int{}
	for move, skill := range map[string]string{"quick": "attack", "power": "strength", "ward": "defence", "spark": "magic"} {
		if b.Used[move] {
			xp[skill] = b.C.XP
		}
	}
	return b.C.Common, xp
}

// Player picks a technique each tick from what the panel shows, or "".
type Player func(b *Battle) string

// Fight runs a whole duel, at most limit ticks.
func Fight(b *Battle, p Player, limit int) *Battle {
	for b.Over == "" && b.Tick < limit {
		if move := p(b); move != "" {
			_ = b.Use(move)
		}
		b.Step()
	}
	return b
}
