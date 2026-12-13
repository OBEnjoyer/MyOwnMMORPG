package game

import (
	"errors"
	"math/rand/v2"
	"time"
)

// A monster is shared by one village. It has one challenger at a time.
// Transient health, pending techniques and earned practice stay in the plan
// until victory commits the items, XP and rest deadline together.
type Monster struct {
	ID   string `json:"id"`
	Name string `json:"name"`
	Tile
	MaxHP       int    `json:"max_hp"`
	PlayerMaxHP int    `json:"player_max_hp"`
	PulseSteps  int    `json:"pulse_steps"`
	GuardSteps  int    `json:"guard_steps"`
	Damage      int    `json:"damage"`
	Common      string `json:"common"`
	Rare        string `json:"rare"`
	RareOneIn   int    `json:"rare_one_in"`
	XP          int    `json:"xp"`
}

var monsters = []Monster{
	{"glimmer", "Glimmer moth", Tile{3, 12}, 12, 12, 10, 4, 3, "dust", "moon_glass", 100000, 10},
	{"mire", "Mireback", Tile{18, 11}, 30, 12, 8, 4, 5, "peat", "heartwood", 5000, 25},
	{"veil", "Veilfin", Tile{31, 4}, 48, 12, 10, 4, 7, "veil_scale", "night_pearl", 1250, 45},
	{"weaver", "Cairnweaver", Tile{41, 23}, 60, 12, 12, 4, 8, "chitin", "star_opal", 625, 65},
	{"racehob", "Racehob", Tile{15, 1}, 28, 12, 12, 4, 4, "perch", "heartwood", 10000, 20},
}

func (m Monster) access(j Journal) error {
	if m.ID == "racehob" && j["millrace"].Counts["den"] == 0 {
		return errors.New("Find the den in A Knock in the Millrace first.")
	}
	return j.restricted(m.Tile)
}

// Impact captures the actual contact tile and HP changes before a
// terminal turn clears the opponent or sends the player back to safety.
type Impact struct {
	Tick      uint64 `json:"tick"`
	MonsterID string `json:"monster_id"`
	Player    string `json:"player"`
	Kind      string `json:"kind"`
	Amount    int    `json:"amount"`
	Absorbed  int    `json:"absorbed"`
	Healed    int    `json:"healed"`
	Final     bool   `json:"final"`
	Tile
}

type MonsterState struct {
	Monster
	Requires    string `json:"requires,omitempty"`
	Locked      bool   `json:"locked"`
	Rhythm      string `json:"rhythm,omitempty"`
	WardChain   int    `json:"ward_chain,omitempty"`
	RainNotes   int    `json:"rain_notes,omitempty"`
	Charged     bool   `json:"charged"`
	GuardReady  bool   `json:"guard_ready"`
	Phase       string `json:"phase"`
	Opponent    string `json:"opponent"`
	HP          int    `json:"hp"`
	PlayerHP    int    `json:"player_hp"`
	PulseIn     int    `json:"pulse_in"`
	PulseDamage int    `json:"pulse_damage,omitempty"`
	Guarding    bool   `json:"guarding"`
	Recovery    int    `json:"recovery"`
	RestMS      int64  `json:"rest_ms"`
}

type battle struct {
	id                                        string
	hp, playerHP, pulseIn, recovery, inactive int
	pending, last                             string
	guarding, mend                            bool
	beat, wardChain                           int
	rainNotes                                 int
	charged, guardReady                       bool
	usedQuick, usedPower, usedWard, usedSpark bool
	overtone                                  bool
}

func beast(id string) (Monster, bool) {
	for _, m := range monsters {
		if m.ID == id {
			return m, true
		}
	}
	return Monster{}, false
}

func (w *World) fighter(id string) string {
	for k, p := range w.active {
		if p.battle.id == id && p.battle.hp > 0 {
			return k
		}
	}
	return ""
}

// Apply the challenger's worn bonuses to a copy. The fields shown to a
// spectator must describe this fight even when their own gear differs.
func (m Monster) facing(c Character) Monster {
	switch c.Boots {
	case "fen_boots":
		m.PlayerMaxHP += 2
	case "briar_boots":
		m.PlayerMaxHP += 4
	}
	if c.Cape == "wake_cape" {
		m.GuardSteps++
	}
	return m
}

// Unwarded damage before clipping to remaining HP. Previewing the next
// pulse must never consume the guard's one-use protection.
func (m Monster) pulseDamage(c Character, guardReady bool) int {
	protection := min(2, skillLevel(c.XP.Defence)/2)
	if c.Equipped == "badge" {
		protection++
	}
	if c.Body == "reed_coat" {
		protection++
	}
	if c.Cape == "star_cape" {
		protection++
	}
	if guardReady {
		protection += 2
	}
	return max(1, m.Damage-protection)
}

// The server resolves the same beat the player and spectators see.
func (m Monster) rhythm(beat int) (string, int) {
	switch m.ID {
	case "racehob":
		return [...]string{"knock3", "knock2", "knock3", "knock1"}[beat%4], [...]int{12, 9, 12, 6}[beat%4]
	case "veil":
		if beat%2 == 1 {
			return "rush", 7
		}
		return "swell", m.PulseSteps
	case "weaver":
		switch beat % 3 {
		case 1:
			return "echo", 7
		case 2:
			return "aftertone", 6
		}
		return "toll", m.PulseSteps
	}
	return "", m.PulseSteps
}

func (w *World) opponents(now time.Time, journal Journal) []MonsterState {
	out := make([]MonsterState, 0, len(monsters))
	for _, m := range monsters {
		view := MonsterState{Monster: m, Phase: "ready", HP: m.MaxHP}
		switch m.ID {
		case "veil":
			view.Requires = "lantern"
		case "weaver":
			view.Requires = "coldlight"
		case "racehob":
			view.Requires = "colours"
			if journal["colours"].Status == "complete" {
				view.Requires = "millrace"
			}
		}
		view.Locked = m.access(journal) != nil
		view.Rhythm, view.PulseSteps = m.rhythm(0)
		if left := w.save.MonsterReadyAt[m.ID] - now.UnixMilli(); left > 0 {
			view.Phase = "rest"
			view.RestMS = left
			view.HP = 0
		} else if k := w.fighter(m.ID); k != "" {
			b := w.active[k].battle
			fighter := w.save.Slots[k]
			view.Monster = m.facing(fighter)
			view.PulseDamage = m.pulseDamage(fighter, b.guardReady)
			view.Rhythm, view.PulseSteps = m.rhythm(b.beat)
			view.WardChain = b.wardChain
			view.RainNotes = b.rainNotes
			view.Phase = "duel"
			view.Opponent = fighter.Name
			view.HP = b.hp
			view.PlayerHP = b.playerHP
			view.PulseIn = b.pulseIn
			view.Guarding = b.guarding
			view.Charged = b.charged
			view.GuardReady = b.guardReady
			view.Recovery = b.recovery
		}
		out = append(out, view)
	}
	return out
}

func (w *World) technique(k, id string) error {
	p := w.active[k]
	b := &p.battle
	if b.hp <= 0 {
		return errors.New("Engage a creature first.")
	}
	if b.pending != "" || b.recovery > 0 {
		return errors.New("Wait for your next move.")
	}
	switch id {
	case "quick", "power", "spark":
	case "ward":
		m, _ := beast(b.id)
		if b.pulseIn > m.facing(w.save.Slots[k]).GuardSteps || b.guarding {
			return errors.New("Ward during the pulse warning.")
		}
	default:
		return errors.New("Unknown technique.")
	}
	b.pending = id
	w.active[k] = p
	return nil
}

func (m Monster) space(b Inventory) bool {
	return *b.stack(m.Common) < MaxStack && *b.stack(m.Rare) < MaxStack
}

func (m Monster) reward(c *Character, b battle, roll func(int) int) {
	*c.Inventory.stack(m.Common)++
	if roll(m.RareOneIn) == 0 {
		*c.Inventory.stack(m.Rare)++
	}
	// One award per technique used, however many times the player pressed it.
	if b.usedQuick {
		c.XP.Attack += m.XP
	}
	if b.usedPower {
		c.XP.Strength += m.XP
	}
	if b.usedWard {
		c.XP.Defence += m.XP
	}
	if b.usedSpark {
		c.XP.Magic += m.XP
	}
	c.record(m.ID)
	if m.ID == "weaver" && b.overtone {
		c.record("counter")
	}
}

const monsterRest = 15 * time.Second

// Return true only for durable outcomes. A player's input resolves before
// the pulse, so a ward sent on the final warning tick still protects them.
func (w *World) playBattle(k string, p *plan, c *Character, next *Save, now time.Time, hits *[]Impact) (bool, string) {
	b := &p.battle
	m, ok := beast(b.id)
	if !ok || !c.Tile.adjacent(m.Tile) || m.access(c.Quests) != nil {
		*p = plan{}
		return false, "Move within reach first."
	}
	if owner := w.fighter(m.ID); (owner != "" && owner != k) || next.MonsterReadyAt[m.ID] > now.UnixMilli() {
		*p = plan{}
		return false, "Another villager finished or claimed this encounter."
	}
	m = m.facing(*c)
	if b.hp == 0 {
		b.hp = m.MaxHP
		b.playerHP = m.PlayerMaxHP
		b.guardReady = c.Shield == "bracken_guard"
		b.pulseIn = m.PulseSteps
		return false, ""
	}
	b.inactive++
	// Warding alone must not reserve a shared encounter indefinitely.
	if b.pending != "" && b.pending != "ward" {
		b.inactive = 0
	}
	if b.inactive >= 80 {
		*p = plan{}
		return false, "The creature slipped away."
	}
	if b.recovery > 0 {
		b.recovery--
	}
	contact := Impact{Tick: w.tick, MonsterID: m.ID, Player: c.Name, Tile: c.Tile}
	priorHP := b.hp
	if b.pending != "" {
		b.last, b.pending = b.pending, ""
		switch b.last {
		case "quick":
			b.hp -= 2 + min(3, skillLevel(c.XP.Attack)/2)
			if c.Gloves == "kiln_gloves" || c.Gloves == "pearl_gloves" {
				b.hp--
			}
			if b.wardChain == 3 {
				b.hp -= 6
				b.wardChain = 0
				// Accepting between the counter and victory cannot
				// turn an earlier move into story credit.
				b.overtone = c.Quests["overtone"].Status == "active"
			}
			b.recovery = 2
			b.usedQuick = true
		case "power":
			b.hp -= 4 + min(4, skillLevel(c.XP.Strength)/2)
			if c.Hand == "tidebrand" {
				b.hp -= 2
			}
			if c.Gloves == "pearl_gloves" {
				b.hp -= 2
			}
			b.recovery = 5
			b.usedPower = true
		case "spark":
			b.hp -= 3 + min(4, skillLevel(c.XP.Magic)/2)
			switch c.Hand {
			case "reed_staff":
				b.hp -= 2
			case "rain_staff":
				// Count only resolved casts. The third spends both notes.
				if b.rainNotes == 2 {
					b.hp -= 6
					b.rainNotes = 0
				} else {
					b.hp--
					b.rainNotes++
				}
			}
			switch c.Amulet {
			case "toll_amulet":
				b.hp--
			case "moon_pendant":
				b.hp -= 2
			}
			if b.charged {
				b.hp -= 2
				b.charged = false
			}
			b.recovery = 3
			b.usedSpark = true
		case "ward":
			b.guarding = true
			// The server timestamps the Ward. Resolve the heal only if
			// the pulse actually lands while the challenger is guarding.
			b.mend = c.Cape == "chime_mantle" && b.pulseIn <= 2
			b.recovery = 1
		}
	}
	if b.hp <= 0 && !m.space(c.Inventory) {
		*p = plan{}
		return false, "Make space for the reward."
	}
	if b.hp < priorHP {
		strike := contact
		strike.Kind = b.last
		strike.Amount = priorHP - max(0, b.hp)
		strike.Final = b.hp <= 0
		*hits = append(*hits, strike)
	}
	if b.hp <= 0 {
		roll := w.roll
		if roll == nil {
			roll = rand.IntN
		}
		m.reward(c, *b, roll)
		next.MonsterReadyAt[m.ID] = now.Add(monsterRest).UnixMilli()
		*p = plan{}
		return true, ""
	}
	b.pulseIn--
	if b.pulseIn == 0 {
		before := b.playerHP
		if b.guarding {
			b.usedWard = true
			if b.mend {
				b.playerHP = min(m.PlayerMaxHP, b.playerHP+2)
			}
			contact.Kind = "ward"
			contact.Absorbed = m.Damage
			contact.Healed = b.playerHP - before
			// A single stored charge. Unused charges disappear with the duel.
			b.charged = c.Head == "dusk_circlet"
			if m.ID == "weaver" {
				b.wardChain = min(3, b.wardChain+1)
			}
		} else {
			b.wardChain = 0
			damage := m.pulseDamage(*c, b.guardReady)
			b.guardReady = false
			b.playerHP -= damage
			contact.Kind = "hurt"
			contact.Amount = min(before, damage)
			contact.Absorbed = m.Damage - damage
			contact.Final = b.playerHP <= 0
		}
		*hits = append(*hits, contact)
		b.guarding, b.mend = false, false
		b.beat++
		_, b.pulseIn = m.rhythm(b.beat)
		if b.playerHP <= 0 {
			c.Tile = Tile{10, 8}
			*p = plan{}
			return true, ""
		}
	}
	return false, ""
}
