package keeping

import (
	"errors"
	"maps"
	"slices"
)

// State is the per-character save record. The proposed server mapping
// stores it in the existing journal: see README.md#server-integration.
type State struct {
	Stage  string `json:"stage"`
	Met    bool   `json:"met"`
	Opened bool   `json:"opened"`
}

// Work is a timed action in progress. Only the server sets Done.
type Work struct {
	Kind string `json:"kind"`
	Done int    `json:"done"`
	At   Tile   `json:"at"`
}

// Character holds just what the story reads or writes.
type Character struct {
	Name    string         `json:"name"`
	Tile    Tile           `json:"tile"`
	XP      map[string]int `json:"xp"`
	Keeping State          `json:"keeping"`
	Work    *Work          `json:"work,omitempty"`
	Talking string         `json:"talking,omitempty"`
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

func (c Character) stage() string {
	if c.Keeping.Stage == "" {
		return "unnoticed"
	}
	return c.Keeping.Stage
}

// clone copies everything the story may modify, so a failed commit
// leaves the caller's previous character untouched.
func (c Character) clone() Character {
	c.XP = maps.Clone(c.XP)
	if c.Work != nil {
		w := *c.Work
		c.Work = &w
	}
	return c
}

func (s Story) atCorner(c Character) bool {
	return slices.Contains(s.Places.Corner.Service, c.Tile)
}

func (s Story) atWenna(c Character) bool {
	return slices.Contains(s.Places.Wenna.Service, c.Tile)
}

// ValidateState rejects a tampered or impossible save record.
func ValidateState(st State) error {
	i := stageIndex(st.Stage)
	if st.Stage == "" {
		i = 0
	}
	if i < 0 {
		return errors.New("unknown keeping stage")
	}
	if st.Opened && i < stageIndex("uncovered") {
		return errors.New("jar opened before it was found")
	}
	return nil
}

// Move is any accepted step. It interrupts work and ends a conversation.
func Move(c Character, to Tile) Character {
	c = c.clone()
	c.Tile = to
	c.Work = nil
	c.Talking = ""
	return c
}

// Hover is the label the client shows on the corner tile for this character.
func (s Story) Hover(c Character) string { return s.Corner[c.stage()].Hover }

// Inspect reads the corner. Noticing it in rain reveals the outline at once.
func (s Story) Inspect(c Character, w World) (Character, string, error) {
	if !s.atCorner(c) {
		return c, "", ErrTooFar
	}
	c = c.clone()
	stage := c.stage()
	text := s.Corner[stage].Dry
	if w.Weather == "rain" {
		text = s.Corner[stage].Rain
	}
	switch {
	case (stage == "unnoticed" || stage == "noticed") && w.Weather == "rain":
		c.Keeping.Stage = "outlined"
		text += " " + s.Results["inspect_rain"]
	case stage == "unnoticed":
		c.Keeping.Stage = "noticed"
	}
	return c, text, nil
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

// Finish resolves a timed action on or after its deadline. The final
// action completes the story and adds every reward in the same record.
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
	c.Keeping.Stage = a.To
	text := s.Results[kind]
	if kind == "lift" && !c.Keeping.Met {
		text += " " + s.Results["lift_unmet"]
	}
	if a.To == "complete" {
		if c.XP == nil {
			c.XP = map[string]int{}
		}
		for skill, xp := range s.Rewards {
			c.XP[skill] += xp
		}
	}
	return c, text, nil
}

// OpenJar is the optional choice to read the jar before Wenna does.
func (s Story) OpenJar(c Character) (Character, string, error) {
	if !s.atCorner(c) {
		return c, "", ErrTooFar
	}
	if c.stage() != "uncovered" || c.Keeping.Opened {
		return c, "", ErrOrder
	}
	c = c.clone()
	c.Keeping.Opened = true
	return c, s.Results["open"], nil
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
	case c.stage() == "uncovered" && c.Keeping.Met:
		c.Talking = "jar"
	case c.stage() == "uncovered":
		c.Talking = "jar_unmet"
	case !c.Keeping.Met:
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
		c.Keeping.Met = true
	case "give":
		if c.stage() != "uncovered" {
			return c, "", ErrOrder
		}
		c.Keeping.Stage = "delivered"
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
			show = c.Keeping.Opened
		case "sealed":
			show = !c.Keeping.Opened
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
	if !ok || !c.Keeping.Met && c.stage() != "complete" {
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
