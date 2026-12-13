package millrace

import (
	"errors"
	"maps"
	"slices"
)

// Progress has the shape of the server's journal entry.
type Progress struct {
	Status string         `json:"status"`
	Counts map[string]int `json:"counts"`
}

// Character holds what the quest reads or writes. ColoursDone stands in
// for the prerequisite journal entry, which this quest never changes.
type Character struct {
	Name        string         `json:"name"`
	Tile        Tile           `json:"tile"`
	XP          map[string]int `json:"xp"`
	Items       map[string]int `json:"items"`
	ColoursDone bool           `json:"colours_done"`
	Millrace    *Progress      `json:"millrace,omitempty"`
}

var (
	ErrLocked   = errors.New("Finish A Colour for the Crossing first.")
	ErrActive   = errors.New("This story is already active.")
	ErrComplete = errors.New("This story is already complete.")
	ErrHidden   = errors.New("There's nothing there you can reach.")
	ErrReach    = errors.New("Move within reach first.")
	ErrClaimed  = errors.New("Another villager finished or claimed this encounter.")
	ErrUnready  = errors.New("Finish the objectives first.")
)

func (c Character) clone() Character {
	c.XP, c.Items = maps.Clone(c.XP), maps.Clone(c.Items)
	if c.Millrace != nil {
		p := *c.Millrace
		p.Counts = maps.Clone(p.Counts)
		c.Millrace = &p
	}
	return c
}

func (s Story) done(c Character) int {
	if c.Millrace == nil {
		return 0
	}
	n := 0
	for _, o := range s.Objectives {
		if c.Millrace.Counts[o.Event] != 1 {
			break
		}
		n++
	}
	return n
}

// Stage names what the character has done, for dressing and Iven's lines.
func (s Story) Stage(c Character) string {
	switch {
	case c.Millrace == nil && c.ColoursDone:
		return "available"
	case c.Millrace == nil:
		return "locked"
	case c.Millrace.Status == "complete":
		return "complete"
	}
	return []string{"active", "thread", "den", "racehob"}[s.done(c)]
}

// record writes the next ordered objective only, and only while active.
func (s Story) record(c *Character, event string) bool {
	p := c.Millrace
	if p == nil || p.Status != "active" {
		return false
	}
	next := s.done(*c)
	if next >= len(s.Objectives) || s.Objectives[next].Event != event {
		return false
	}
	p.Counts[event] = 1
	return true
}

// ValidateRecord is the journal check: ordered single counts.
func (s Story) ValidateRecord(c Character) error {
	p := c.Millrace
	if p == nil {
		return nil
	}
	if !c.ColoursDone {
		return errors.New("millrace without its prerequisite")
	}
	if (p.Status != "active" && p.Status != "complete") || p.Counts == nil {
		return errors.New("bad millrace status")
	}
	done := s.done(c)
	if len(p.Counts) != done {
		return errors.New("millrace counts out of order")
	}
	for _, v := range p.Counts {
		if v != 1 {
			return errors.New("bad millrace count")
		}
	}
	if p.Status == "complete" && done != len(s.Objectives) {
		return errors.New("completed with objectives left")
	}
	return nil
}

func (s Story) Accept(c Character) (Character, error) {
	switch {
	case !c.ColoursDone:
		return c, ErrLocked
	case c.Millrace != nil && c.Millrace.Status == "complete":
		return c, ErrComplete
	case c.Millrace != nil:
		return c, ErrActive
	}
	c = c.clone()
	c.Millrace = &Progress{"active", map[string]int{}}
	return c, nil
}

// IsNight reads the server minute, never the client's.
func (s Story) IsNight(minute int) bool {
	if s.Night.From > s.Night.To {
		return minute >= s.Night.From || minute < s.Night.To
	}
	return minute >= s.Night.From && minute < s.Night.To
}

// Visit runs when a step ends on a cell, as Character.visit does on main.
// The end of the thread is the den tile. At night the knocking gives the
// den away at once.
func (s Story) Visit(c Character, minute int) (Character, string) {
	if c.Tile != s.Places.Den || c.Millrace == nil || c.Millrace.Status != "active" {
		return c, ""
	}
	c = c.clone()
	text := ""
	if s.record(&c, "thread") {
		text = s.Text["trail_end"]
	}
	if s.IsNight(minute) && s.record(&c, "den") {
		text = s.Text["den_night"]
	}
	return c, text
}

// Catch runs after a successful harvest, as record(info.Item) does on
// main. A perch from the shoal below the wheel finds the den at any hour,
// but only once the player has followed the thread.
func (s Story) Catch(c Character, item string) (Character, string) {
	if item != s.Places.Shoal.Item {
		return c, ""
	}
	c = c.clone()
	if s.record(&c, "den") {
		return c, s.Text["den_perch"]
	}
	return c, ""
}

// Unlocked is personal and permanent once the den is found.
func (s Story) Unlocked(c Character) bool { return s.done(c) >= 2 }

// Encounter is the creature's shared state: one challenger at a time,
// then a rest, as for every monster on main.
type Encounter struct {
	Owner     string
	Battle    *Battle
	RestUntil int
}

const restTicks = 60 // 15 seconds at 250 ms

func (s Story) Engage(c Character, e *Encounter, tick int) error {
	switch {
	case !s.Unlocked(c):
		return ErrHidden
	case !slices.Contains(s.Places.Fight, c.Tile):
		return ErrReach
	case e.Owner != "" && e.Owner != c.Name || tick < e.RestUntil:
		return ErrClaimed
	}
	if e.Owner == "" {
		e.Owner = c.Name
		e.Battle = Engage(s.Creature, Skills{c.XP["attack"], c.XP["strength"], c.XP["defence"], c.XP["magic"]})
	}
	return nil
}

// Settle applies a finished duel. A victory pays the item and practice XP
// and, while the story waits for it, records the objective in the same save.
func (s Story) Settle(c Character, e *Encounter, tick int) (Character, string) {
	b := e.Battle
	if b == nil || b.Over == "" || e.Owner != c.Name {
		return c, ""
	}
	c = c.clone()
	text := s.Text["defeat"]
	if item, xp := b.Reward(); item != "" {
		if c.Items == nil {
			c.Items = map[string]int{}
		}
		if c.XP == nil {
			c.XP = map[string]int{}
		}
		c.Items[item]++
		for skill, n := range xp {
			c.XP[skill] += n
		}
		s.record(&c, s.Creature.ID)
		e.RestUntil = tick + restTicks
		text = s.Text["victory"]
	} else if b.Over == "slipped" {
		text = ""
	}
	e.Owner, e.Battle = "", nil
	return c, text
}

// Claim is the existing journal completion.
func (s Story) Claim(c Character) (Character, error) {
	switch {
	case c.Millrace == nil:
		return c, ErrUnready
	case c.Millrace.Status == "complete":
		return c, ErrComplete
	case s.done(c) < len(s.Objectives):
		return c, ErrUnready
	}
	c = c.clone()
	c.Millrace.Status = "complete"
	if c.XP == nil {
		c.XP = map[string]int{}
	}
	for skill, xp := range s.Rewards {
		c.XP[skill] += xp
	}
	return c, nil
}

// IvenLine is what Iven says when this character passes her window.
func (s Story) IvenLine(c Character, minute, day int) string {
	iv := s.Iven
	var pool []string
	switch s.Stage(c) {
	case "locked":
		return ""
	case "available", "active":
		pool = iv.Available
	case "thread":
		pool = iv.Thread
	case "den":
		pool = iv.Den
	case "racehob":
		pool = iv.Racehob
	case "complete":
		pool = iv.Complete
		if s.IsNight(minute) {
			pool = iv.CompleteNight
		}
	}
	return pool[((day%len(pool))+len(pool))%len(pool)]
}

// ThreadOnFinger is Iven's personal detail. It goes for good once the
// character has finished the story.
func (s Story) ThreadOnFinger(c Character) bool { return s.Stage(c) != "complete" }
