package keeping

import (
	"errors"
	"maps"
	"slices"
)

// Progress has the same shape as the server's journal entry, so the
// story needs no new save field. A nil record means the story is still
// hidden for this character.
type Progress struct {
	Status string         `json:"status"`
	Counts map[string]int `json:"counts"`
}

// Objectives are recorded strictly in this order, each exactly once.
var Objectives = []string{"noticed", "outline", "turf", "slate", "give", "call"}

// Flags are optional single counts. With Story.Integration.Flags off
// they are never written and the story still plays end to end.
var Flags = []string{"met", "opened"}

// stageFor maps the number of completed objectives to a stage.
var stageFor = []string{"unnoticed", "noticed", "outlined", "turf", "uncovered", "delivered", "called"}

// Work is a timed action in progress. Only the server sets Done.
type Work struct {
	Kind string `json:"kind"`
	Done int    `json:"done"`
	At   Tile   `json:"at"`
}

// Character holds just what the story reads or writes. Work and Talking
// are transient: a disconnect or restart drops them.
type Character struct {
	Name    string         `json:"name"`
	Tile    Tile           `json:"tile"`
	XP      map[string]int `json:"xp"`
	Keeping *Progress      `json:"keeping,omitempty"`
	Work    *Work          `json:"-"`
	Talking string         `json:"-"`
}

// World is the shared, server-owned context for one tick.
type World struct {
	Tick     int
	Weather  string // clear, cloudy, rain or mist
	BellDone bool   // the shared ferry bell project is complete
}

var (
	ErrComplete = errors.New("This story is already complete.")
	ErrTooFar   = errors.New("Move closer first.")
	ErrOrder    = errors.New("That isn't possible yet.")
	ErrBusy     = errors.New("Finish or cancel your current work first.")
	ErrNoWork   = errors.New("There is no work to finish.")
	ErrEarly    = errors.New("The work isn't finished.")
	ErrTalk     = errors.New("You aren't talking to anyone.")
)

func stageIndex(stage string) int { return slices.Index(stageOrder, stage) }

func (p *Progress) done() int {
	if p == nil {
		return 0
	}
	n := 0
	for _, o := range Objectives {
		if p.Counts[o] != 1 {
			break
		}
		n++
	}
	return n
}

func (p *Progress) stage() string {
	if p != nil && p.Status == "complete" {
		return "complete"
	}
	return stageFor[p.done()]
}

func (p *Progress) flag(name string) bool { return p != nil && p.Counts[name] == 1 }

func (c Character) stage() string { return c.Keeping.stage() }

// clone copies everything the story may modify, so a failed commit
// leaves the caller's previous character untouched.
func (c Character) clone() Character {
	c.XP = maps.Clone(c.XP)
	if c.Keeping != nil {
		p := *c.Keeping
		p.Counts = maps.Clone(p.Counts)
		c.Keeping = &p
	}
	if c.Work != nil {
		w := *c.Work
		c.Work = &w
	}
	return c
}

// record writes one count on a clone, creating the journal entry on
// first notice. It never skips ahead and never counts twice.
func (c *Character) record(event string) {
	if c.Keeping == nil {
		c.Keeping = &Progress{"active", map[string]int{}}
	}
	c.Keeping.Counts[event] = 1
}

// ValidateRecord rejects a tampered or impossible save record, in the
// same way the server's journal validation would.
func (s Story) ValidateRecord(p *Progress) error {
	if p == nil {
		return nil
	}
	if (p.Status != "active" && p.Status != "complete") || p.Counts == nil {
		return errors.New("bad keeping status")
	}
	done := p.done()
	known := 0
	for i, o := range Objectives {
		v, ok := p.Counts[o]
		if ok {
			known++
		}
		if v < 0 || v > 1 || (v == 1 && i >= done) || (ok && v == 0) {
			return errors.New("keeping objectives out of order")
		}
	}
	if done == 0 {
		return errors.New("a keeping record starts with notice")
	}
	for _, f := range Flags {
		v, ok := p.Counts[f]
		if ok {
			known++
		}
		if ok && (v != 1 || !s.Integration.Flags) {
			return errors.New("bad keeping flag")
		}
	}
	if p.flag("opened") && done < 4 {
		return errors.New("jar opened before it was found")
	}
	if p.Status == "complete" && done != len(Objectives) {
		return errors.New("completed with objectives left")
	}
	if known != len(p.Counts) {
		return errors.New("unknown keeping count")
	}
	return nil
}

// Move is any accepted step. It interrupts work and ends a conversation.
// Every cell entered passes through Visit first, as with the server's
// existing visit hook.
func (s Story) Move(c Character, to Tile, w World) Character {
	c = c.clone()
	c.Tile = to
	c.Work = nil
	c.Talking = ""
	c, _ = s.Visit(c, w)
	return c
}

// Hover is the label the client shows on the corner tile for this character.
func (s Story) Hover(c Character) string { return s.Corner[c.stage()].Hover }

// Visit runs when a character's step ends on a cell, mirroring
// Character.visit on main. Stepping onto the corner notices it; in rain
// the standing water reveals the outline at once.
func (s Story) Visit(c Character, w World) (Character, string) {
	if c.Tile != s.Places.Corner.Tile {
		return c, ""
	}
	stage := c.stage()
	text := s.Corner[stage].Dry
	if w.Weather == "rain" {
		text = s.Corner[stage].Rain
	}
	switch {
	case stage == "unnoticed" && w.Weather == "rain":
		c.record("noticed")
		c.record("outline")
		text += " " + s.Results["inspect_rain"]
	case stage == "unnoticed":
		c.record("noticed")
	case stage == "noticed" && w.Weather == "rain":
		c.record("outline")
		text += " " + s.Results["inspect_rain"]
	}
	return c, text
}

// Steps applies the existing gathering rule: only the matching level
// shortens the work, by one tick at levels 2, 6, 10 and so on, to half.
func Steps(base, xp int) int {
	level := 1
	for 20*level*level <= xp {
		level++
	}
	return base - min(base/2, (level+2)/4)
}

func (s Story) atCorner(c Character) bool { return c.Tile == s.Places.Corner.Tile }

func (s Story) atWenna(c Character) bool { return slices.Contains(s.Places.Wenna.Service, c.Tile) }

// Start begins a timed action. The client never chooses its duration.
func (s Story) Start(c Character, kind string, w World) (Character, error) {
	a, ok := s.Actions[kind]
	switch {
	case !ok:
		return c, ErrOrder
	case c.stage() == "complete":
		return c, ErrComplete
	case c.Work != nil:
		return c, ErrBusy
	case c.stage() != a.From:
		return c, ErrOrder
	case !s.atCorner(c):
		return c, ErrTooFar
	}
	c = c.clone()
	c.Talking = ""
	c.Work = &Work{kind, w.Tick + Steps(a.Steps, c.XP[a.Skill]), c.Tile}
	return c, nil
}

// Finish resolves a timed action on or after its deadline and records
// its single objective. No action gives practice XP.
func (s Story) Finish(c Character, w World) (Character, string, error) {
	if c.Work == nil {
		return c, "", ErrNoWork
	}
	a := s.Actions[c.Work.Kind]
	switch {
	case c.stage() == "complete":
		return c, "", ErrComplete
	case w.Tick < c.Work.Done:
		return c, "", ErrEarly
	case c.Tile != c.Work.At || !s.atCorner(c):
		return c, "", ErrTooFar
	case c.stage() != a.From:
		return c, "", ErrOrder
	}
	kind := c.Work.Kind
	c = c.clone()
	c.Work = nil
	c.record(Objectives[stageIndex(a.To)-1])
	text := s.Results[kind]
	if kind == "lift" && !c.Keeping.flag("met") {
		text += " " + s.Results["lift_unmet"]
	}
	return c, text, nil
}

// Claim is the existing journal completion: every objective done, then
// status and all rewards in one record.
func (s Story) Claim(c Character) (Character, error) {
	switch c.stage() {
	case "complete":
		return c, ErrComplete
	case "called":
	default:
		return c, ErrOrder
	}
	c = c.clone()
	c.Keeping.Status = "complete"
	if c.XP == nil {
		c.XP = map[string]int{}
	}
	for skill, xp := range s.Rewards {
		c.XP[skill] += xp
	}
	return c, nil
}

// OpenJar is the optional choice to read the jar before Wenna does.
func (s Story) OpenJar(c Character) (Character, string, error) {
	if !s.Integration.Flags {
		return c, "", ErrOrder
	}
	if !s.atCorner(c) {
		return c, "", ErrTooFar
	}
	if c.stage() != "uncovered" || c.Keeping.flag("opened") {
		return c, "", ErrOrder
	}
	c = c.clone()
	c.record("opened")
	return c, s.Results["open"], nil
}

func (s Story) met(c Character) bool {
	if s.Integration.Flags {
		return c.Keeping.flag("met")
	}
	return c.Keeping != nil
}

// Talk opens Wenna's conversation, or returns a bark when there is
// nothing new to say. day rotates barks so returning players hear a
// different line on a different game day.
func (s Story) Talk(c Character, w World, day int) (Character, string, string, error) {
	if !s.atWenna(c) {
		return c, "", "", ErrTooFar
	}
	c = c.clone()
	switch {
	case c.stage() == "uncovered" && s.Integration.Flags && c.Keeping.flag("met"):
		c.Talking = "jar"
	case c.stage() == "uncovered":
		c.Talking = "jar_unmet"
	case c.stage() == "called":
		c.Talking = "played"
	case !s.met(c) && c.stage() != "complete":
		c.Talking = "first"
	default:
		c.Talking = ""
		return c, "", s.Bark(c, w, day), nil
	}
	return c, c.Talking, "", nil
}

// Choose follows a choice in the open conversation. Events change state
// only after the server rechecks the stage and the character's position.
func (s Story) Choose(c Character, index int) (Character, string, error) {
	n, ok := s.Dialogue[c.Talking]
	if c.Talking == "" || !ok {
		return c, "", ErrTalk
	}
	if index < 0 || index >= len(n.Choices) {
		return c, "", ErrOrder
	}
	if !s.atWenna(c) {
		return c, "", ErrTooFar
	}
	ch := n.Choices[index]
	c = c.clone()
	switch ch.Event {
	case "met":
		// Hearing her story counts as noticing: she points to the corner.
		if c.Keeping == nil {
			c.record("noticed")
		}
		if s.Integration.Flags {
			c.record("met")
		}
	case "give":
		if c.stage() != "uncovered" {
			return c, "", ErrOrder
		}
		c.record("give")
	}
	c.Talking = ch.Next
	return c, ch.Next, nil
}

// Lines filters a node for this character and the shared world.
func (s Story) Lines(node string, c Character, w World) []Line {
	var out []Line
	for _, l := range s.Dialogue[node].Lines {
		show := true
		switch l.When {
		case "opened":
			show = c.Keeping.flag("opened")
		case "sealed":
			show = !c.Keeping.flag("opened")
		case "bell":
			show = w.BellDone
		case "no_bell":
			show = !w.BellDone
		}
		if show {
			out = append(out, l)
		}
	}
	return out
}

// Bark picks Wenna's return line for this character's progress.
func (s Story) Bark(c Character, w World, day int) string {
	b, ok := s.barks(c.stage())
	if !ok || !s.met(c) && c.stage() != "complete" {
		return s.BarkSets.Ambient[mod(day, len(s.BarkSets.Ambient))]
	}
	pool := b.Default
	if w.Weather == "rain" && len(b.Rain) > 0 {
		pool = b.Rain
	} else if w.BellDone && len(b.Bell) > 0 && day%2 == 1 {
		pool = b.Bell
	}
	return pool[mod(day, len(pool))]
}

func mod(a, n int) int { return ((a % n) + n) % n }
