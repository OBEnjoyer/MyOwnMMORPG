// Package keeping is a standalone prototype of the optional story
// "Where the Rain Stands". It is a separate module so the game's own
// `go test ./...` never builds it. Nothing here is wired into the server.
package keeping

import (
	"bufio"
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"math"
	"os"
	"slices"
	"strings"
)

type Tile struct {
	X int `json:"x"`
	Y int `json:"y"`
}

func (t Tile) adjacent(o Tile) bool {
	dx, dy := t.X-o.X, t.Y-o.Y
	return dx*dx+dy*dy == 1
}

type Line struct {
	Speaker string `json:"speaker"`
	Text    string `json:"text"`
	When    string `json:"when,omitempty"`
}

type Choice struct {
	Text  string `json:"text"`
	Next  string `json:"next"`
	Event string `json:"event,omitempty"`
}

type Node struct {
	Lines   []Line   `json:"lines"`
	Choices []Choice `json:"choices"`
}

type Action struct {
	Label string `json:"label"`
	Skill string `json:"skill"`
	Steps int    `json:"steps"`
	From  string `json:"from"`
	To    string `json:"to"`
	At    string `json:"at"`
}

type CornerText struct {
	Hover string `json:"hover"`
	Dry   string `json:"dry"`
	Rain  string `json:"rain"`
}

type Barks struct {
	Default []string `json:"default"`
	Rain    []string `json:"rain"`
	Bell    []string `json:"bell"`
}

type Avoid struct {
	X   int    `json:"x"`
	Y   int    `json:"y"`
	W   int    `json:"w"`
	H   int    `json:"h"`
	Why string `json:"why"`
}

type Story struct {
	ID           string `json:"id"`
	Title        string `json:"title"`
	Journal      string `json:"journal"`
	CompleteNote string `json:"complete_note"`
	Fixture      struct {
		Map    string `json:"map"`
		Source string `json:"source"`
		Spawn  Tile   `json:"spawn"`
	} `json:"fixture"`
	Places struct {
		Corner struct {
			Tile    Tile   `json:"tile"`
			Service []Tile `json:"service"`
		} `json:"corner"`
		Wenna struct {
			Bench   [2]float64 `json:"bench"`
			Service []Tile     `json:"service"`
			Hearing int        `json:"hearing"`
		} `json:"wenna"`
	} `json:"places"`
	Integration struct {
		Flags bool `json:"flags"`
	} `json:"integration"`
	Avoid        []Avoid               `json:"avoid"`
	AvoidRegions []Avoid               `json:"avoid_regions"`
	Stages       []string              `json:"stages"`
	Actions      map[string]Action     `json:"actions"`
	Rewards      map[string]int        `json:"rewards"`
	Corner       map[string]CornerText `json:"corner"`
	Results      map[string]string     `json:"results"`
	Dialogue     map[string]Node       `json:"dialogue"`
	BarkSets     struct {
		Ambient   []string `json:"ambient"`
		Noticed   Barks    `json:"noticed"`
		Outlined  Barks    `json:"outlined"`
		Turf      Barks    `json:"turf"`
		Delivered Barks    `json:"delivered"`
		Complete  Barks    `json:"complete"`
	} `json:"barks"`
	Dressing []struct {
		Stage string `json:"stage"`
		What  string `json:"what"`
	} `json:"dressing"`
}

// Skills mirrors the 19 independent server tracks at 08312a2.
var Skills = []string{"woodcutting", "mining", "fishing", "foraging", "crafting", "harmony",
	"cooking", "gardening", "weaving", "carpentry", "smithing", "engraving", "boatbuilding",
	"navigation", "restoration", "attack", "strength", "defence", "magic"}

var stageOrder = []string{"unnoticed", "noticed", "outlined", "turf", "uncovered", "delivered", "called", "complete"}

// The longest overhead speech the client wraps comfortably.
const maxLine = 240

func Load(path string) (Story, error) {
	var s Story
	raw, err := os.ReadFile(path)
	if err != nil {
		return s, err
	}
	d := json.NewDecoder(bytes.NewReader(raw))
	d.DisallowUnknownFields()
	if err := d.Decode(&s); err != nil {
		return s, err
	}
	return s, nil
}

// Map is the valley's walkability from the server at the fixture revision.
// '.' open, '#' solid, '~' river, 'o' occupied, 'G' personal gate, ' ' off grid.
type Map struct{ rows []string }

func LoadMap(path string) (Map, error) {
	f, err := os.Open(path)
	if err != nil {
		return Map{}, err
	}
	defer f.Close()
	var m Map
	sc := bufio.NewScanner(f)
	for sc.Scan() {
		m.rows = append(m.rows, strings.TrimRight(sc.Text(), "\r"))
	}
	if len(m.rows) != 29 {
		return m, fmt.Errorf("map has %d rows, want 29", len(m.rows))
	}
	for i, r := range m.rows {
		if len(r) != 33 {
			return m, fmt.Errorf("map row %d has %d columns, want 33", i, len(r))
		}
	}
	return m, sc.Err()
}

func (m Map) at(t Tile) byte {
	if t.Y < 0 || t.Y >= len(m.rows) || t.X < 0 || t.X >= len(m.rows[t.Y]) {
		return ' '
	}
	return m.rows[t.Y][t.X]
}

// Open reports ground any character can stand on without a story gate.
func (m Map) Open(t Tile) bool { return m.at(t) == '.' }

// Route returns the length of a shortest walk from start to goal, never
// passing a personal gate, or -1.
func (m Map) Route(start, goal Tile) int {
	if !m.Open(start) || !m.Open(goal) {
		return -1
	}
	dist := map[Tile]int{start: 0}
	queue := []Tile{start}
	for len(queue) > 0 {
		p := queue[0]
		queue = queue[1:]
		if p == goal {
			return dist[p]
		}
		for _, n := range []Tile{{p.X + 1, p.Y}, {p.X - 1, p.Y}, {p.X, p.Y + 1}, {p.X, p.Y - 1}} {
			if _, seen := dist[n]; seen || !m.Open(n) {
				continue
			}
			dist[n] = dist[p] + 1
			queue = append(queue, n)
		}
	}
	return -1
}

func ascii(s string) bool {
	for _, r := range s {
		if r < 0x20 || r > 0x7e {
			return false
		}
	}
	return true
}

func (s Story) barks(stage string) (Barks, bool) {
	switch stage {
	case "unnoticed", "noticed":
		return s.BarkSets.Noticed, true
	case "outlined":
		return s.BarkSets.Outlined, true
	case "turf":
		return s.BarkSets.Turf, true
	case "delivered":
		return s.BarkSets.Delivered, true
	case "complete":
		return s.BarkSets.Complete, true
	}
	return Barks{}, false
}

// Validate checks the catalog against the map and its own references.
func (s Story) Validate(m Map) error {
	var errs []error
	fail := func(format string, a ...any) { errs = append(errs, fmt.Errorf(format, a...)) }
	if s.ID == "" || s.Title == "" || s.Journal == "" || s.CompleteNote == "" {
		fail("missing id, title or journal text")
	}
	if !slices.Equal(s.Stages, stageOrder) {
		fail("stages must be %v", stageOrder)
	}

	avoided := func(t Tile) string {
		for _, a := range s.Avoid {
			if a.X == t.X && a.Y == t.Y {
				return a.Why
			}
		}
		for _, r := range s.AvoidRegions {
			if t.X >= r.X && t.X < r.X+r.W && t.Y >= r.Y && t.Y < r.Y+r.H {
				return r.Why
			}
		}
		return ""
	}
	place := func(name string, t Tile) {
		if why := avoided(t); why != "" {
			fail("%s %v collides with %s", name, t, why)
		}
		if !m.Open(t) {
			fail("%s %v is not open ground", name, t)
		} else if m.Route(s.Fixture.Spawn, t) < 0 {
			fail("%s %v cannot be reached from spawn", name, t)
		}
	}
	corner := s.Places.Corner.Tile
	place("corner", corner)
	// The integration plan works on the corner tile itself, like a
	// recipe station. Side tiles stay allowed for a later revision.
	if len(s.Places.Corner.Service) == 0 {
		fail("corner has no service tile")
	}
	for _, t := range s.Places.Corner.Service {
		if t == corner {
			continue
		}
		place("corner service", t)
		if !t.adjacent(corner) {
			fail("corner service %v is not on or beside %v", t, corner)
		}
	}
	w := s.Places.Wenna
	if w.Hearing < 1 || w.Hearing > 6 || len(w.Service) == 0 {
		fail("wenna needs service tiles and a hearing range of 1-6")
	}
	// The bench is off the grid, north of row 0, so it adds no solid tile.
	if w.Bench[1] >= -0.5 || w.Bench[1] < -2.4 {
		fail("bench %v must sit between the square house and row 0", w.Bench)
	}
	for _, t := range w.Service {
		place("wenna service", t)
		if d := math.Hypot(float64(t.X)-w.Bench[0], float64(t.Y)-w.Bench[1]); d > 2.5 {
			fail("wenna service %v is %.1f m from the bench", t, d)
		}
	}

	known := map[string]bool{}
	for _, k := range Skills {
		known[k] = true
	}
	total := 0
	for skill, xp := range s.Rewards {
		if !known[skill] || xp <= 0 || xp > 100 {
			fail("bad reward %s=%d", skill, xp)
		}
		total += xp
	}
	if len(s.Rewards) == 0 || total > 200 {
		fail("rewards must exist and total at most 200, got %d", total)
	}

	index := map[string]int{}
	for i, st := range stageOrder {
		index[st] = i
	}
	for name, a := range s.Actions {
		if !known[a.Skill] || a.Steps < 1 || a.Steps > 60 || a.At != "corner" || a.Label == "" {
			fail("bad action %s", name)
		}
		from, ok1 := index[a.From]
		to, ok2 := index[a.To]
		if !ok1 || !ok2 || to != from+1 {
			fail("action %s must advance exactly one stage", name)
		}
		if _, rewarded := s.Rewards[a.Skill]; !rewarded {
			fail("action %s trains %s, which the story never rewards", name, a.Skill)
		}
	}
	for _, need := range []string{"search", "peel", "lift", "play"} {
		if _, ok := s.Actions[need]; !ok {
			fail("missing action %s", need)
		}
	}

	for _, st := range stageOrder {
		c, ok := s.Corner[st]
		if !ok || c.Hover == "" || c.Dry == "" || c.Rain == "" {
			fail("corner text for %s is incomplete", st)
		}
	}
	for _, k := range []string{"inspect_rain", "search", "peel", "lift", "lift_unmet", "open", "play"} {
		if s.Results[k] == "" {
			fail("missing result %s", k)
		}
	}

	for _, need := range []string{"first", "oatcake", "byre", "hope", "jar_unmet", "jar", "played"} {
		if _, ok := s.Dialogue[need]; !ok {
			fail("missing dialogue node %s", need)
		}
	}
	reached := map[string]bool{}
	var walk func(string)
	walk = func(id string) {
		if id == "" || reached[id] {
			return
		}
		reached[id] = true
		for _, c := range s.Dialogue[id].Choices {
			walk(c.Next)
		}
	}
	for _, entry := range []string{"first", "jar_unmet", "jar", "played"} {
		walk(entry)
	}
	conds := map[string]bool{"": true, "opened": true, "sealed": true, "bell": true, "no_bell": true}
	events := map[string]bool{"": true, "met": true, "give": true}
	for id, n := range s.Dialogue {
		if !reached[id] {
			fail("dialogue node %s is unreachable", id)
		}
		if len(n.Lines) == 0 || len(n.Choices) == 0 {
			fail("dialogue node %s needs lines and a way out", id)
		}
		for _, l := range n.Lines {
			if (l.Speaker != "wenna" && l.Speaker != "narration") || !conds[l.When] {
				fail("bad line in %s", id)
			}
		}
		for _, c := range n.Choices {
			if _, ok := s.Dialogue[c.Next]; c.Next != "" && !ok {
				fail("%s points to missing node %s", id, c.Next)
			}
			if !events[c.Event] || c.Text == "" {
				fail("bad choice in %s", id)
			}
		}
	}
	jar := s.Dialogue["jar"]
	for _, cond := range []string{"opened", "sealed", "bell", "no_bell"} {
		if !slices.ContainsFunc(jar.Lines, func(l Line) bool { return l.When == cond }) {
			fail("jar has no %s line", cond)
		}
	}
	if !slices.ContainsFunc(jar.Choices, func(c Choice) bool { return c.Event == "give" }) {
		fail("jar never hands over the call")
	}

	if len(s.BarkSets.Ambient) == 0 {
		fail("no ambient barks")
	}
	for _, st := range []string{"noticed", "outlined", "turf", "delivered", "complete"} {
		b, _ := s.barks(st)
		if len(b.Default) < 2 || len(b.Rain) < 1 {
			fail("%s needs at least two return barks and one for rain", st)
		}
	}
	if len(s.BarkSets.Complete.Bell) == 0 {
		fail("complete needs a bark for the rung bell")
	}

	for _, text := range s.texts() {
		if !ascii(text) || len(text) > maxLine || strings.TrimSpace(text) != text {
			fail("text must be trimmed ASCII under %d characters: %q", maxLine, text)
		}
	}
	return errors.Join(errs...)
}

func (s Story) texts() []string {
	out := []string{s.Title, s.Journal, s.CompleteNote}
	for _, c := range s.Corner {
		out = append(out, c.Hover, c.Dry, c.Rain)
	}
	for _, r := range s.Results {
		out = append(out, r)
	}
	for _, a := range s.Actions {
		out = append(out, a.Label)
	}
	for _, n := range s.Dialogue {
		for _, l := range n.Lines {
			out = append(out, l.Text)
		}
		for _, c := range n.Choices {
			out = append(out, c.Text)
		}
	}
	out = append(out, s.BarkSets.Ambient...)
	for _, st := range []string{"noticed", "outlined", "turf", "delivered", "complete"} {
		b, _ := s.barks(st)
		out = append(append(append(out, b.Default...), b.Rain...), b.Bell...)
	}
	return out
}
