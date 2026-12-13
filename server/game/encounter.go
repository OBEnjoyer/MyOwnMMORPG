package game

import (
	"errors"
	"time"
)

// A reed sprite hovers above an open square. A player can walk through it
// or start a duel from a neighboring tile. No collision map change is needed.
type Sprite struct {
	Tile
	ID          string `json:"id"`
	Name        string `json:"name"`
	MaxHP       int    `json:"max_hp"`
	PlayerMaxHP int    `json:"player_max_hp"`
	StrikeSteps int    `json:"strike_steps"`
	PulseSteps  int    `json:"pulse_steps"`
	GuardSteps  int    `json:"guard_steps"`
	PulseDamage int    `json:"pulse_damage"`
	RestSeconds int    `json:"rest_seconds"`
	XP          int    `json:"xp"`
}

func (s Sprite) valid() bool {
	return s.ID == "reed" && s.Name != "" && s.MaxHP >= 2 && s.MaxHP <= 100 &&
		s.PlayerMaxHP > 0 && s.PlayerMaxHP <= 100 && s.StrikeSteps > 0 && s.StrikeSteps <= 16 &&
		s.PulseSteps > s.GuardSteps && s.PulseSteps <= 40 && s.GuardSteps > 0 &&
		s.PulseDamage > 0 && s.PulseDamage <= s.PlayerMaxHP &&
		s.RestSeconds >= 1 && s.RestSeconds <= 300 && s.XP > 0 && s.XP <= 1000
}

type duel struct {
	elapsed, hp, playerHP int
	guarding              bool
}

type Encounter struct {
	Sprite
	Phase    string `json:"phase"`
	Opponent string `json:"opponent"`
	HP       int    `json:"hp"`
	PlayerHP int    `json:"player_hp"`
	PulseIn  int    `json:"pulse_in"`
	Guarding bool   `json:"guarding"`
	RestMS   int64  `json:"rest_ms"`
}

// Only an adjacent, engaged player owns the encounter. A new valid action,
// a disconnect or a failed save clears the plan and releases that claim.
func (w *World) opponent() string {
	for key, p := range w.active {
		if p.duel.hp > 0 {
			return key
		}
	}
	return ""
}

func (w *World) encounter(now time.Time) Encounter {
	e := Encounter{Sprite: sprite, Phase: "ready", HP: sprite.MaxHP}
	if ms := w.save.ReedReadyAt - now.UnixMilli(); ms > 0 {
		e.Phase = "rest"
		e.HP = 0
		e.RestMS = ms
	} else if k := w.opponent(); k != "" {
		d := w.active[k].duel
		e.Opponent = w.save.Slots[k].Name
		e.Phase = "duel"
		e.HP = d.hp
		e.PlayerHP = d.playerHP
		e.PulseIn = sprite.PulseSteps - d.elapsed%sprite.PulseSteps
		e.GuardSteps = w.save.Slots[k].guardWindow()
		e.Guarding = d.guarding
	}
	return e
}

func (w *World) guard(k string) error {
	p := w.active[k]
	if p.duel.hp == 0 {
		return errors.New("Challenge the reed sprite first.")
	}
	if sprite.PulseSteps-p.duel.elapsed%sprite.PulseSteps > w.save.Slots[k].guardWindow() {
		return errors.New("Guard when the sprite starts to glow.")
	}
	p.duel.guarding = true
	w.active[k] = p
	return nil
}

// fight advances one adjacent duel. Damage is transient until a decisive
// step. The village records a prize and rest timer together, or a safe return.
func fight(p *plan, c *Character, next *Save, now time.Time) bool {
	if !c.Tile.adjacent(sprite.Tile) {
		*p = plan{}
		return false
	}
	d := &p.duel
	if d.hp == 0 {
		d.hp = sprite.MaxHP
		d.playerHP = sprite.PlayerMaxHP
	}
	d.elapsed++
	if d.elapsed%sprite.StrikeSteps == 0 {
		d.hp--
		if c.Equipped == "badge" {
			d.hp--
		}
		if d.hp <= 0 {
			c.Inventory.Chime++
			c.record("duel")
			c.XP.Harmony += sprite.XP
			next.ReedReadyAt = now.Add(time.Duration(sprite.RestSeconds) * time.Second).UnixMilli()
			*p = plan{}
			return true
		}
	}
	if d.elapsed%sprite.PulseSteps == 0 {
		if !d.guarding {
			d.playerHP -= sprite.PulseDamage
		}
		d.guarding = false
		if d.playerHP <= 0 {
			c.Tile = Tile{10, 8}
			*p = plan{}
			return true
		}
	}
	return false
}
