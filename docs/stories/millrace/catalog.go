// Package millrace is a standalone prototype of the quest "A Knock in
// the Millrace" and its secret encounter. It is a separate module, so the
// game's own `go test ./...` never builds it. Nothing here is in the game.
package millrace

import (
	"bufio"
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"os"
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

type Creature struct {
	ID          string `json:"id"`
	Name        string `json:"name"`
	MaxHP       int    `json:"max_hp"`
	PlayerMaxHP int    `json:"player_max_hp"`
	GuardSteps  int    `json:"guard_steps"`
	Damage      int    `json:"damage"`
	KnockGap    int    `json:"knock_gap"`
	Phrase      []int  `json:"phrase"`
	Common      string `json:"common"`
	Rare        string `json:"rare"`
	XP          int    `json:"xp"`
	Look        string `json:"look"`
	Warning     string `json:"warning"`
	Guide       string `json:"guide"`
}

type Story struct {
	ID           string `json:"id"`
	Title        string `json:"title"`
	Requires     string `json:"requires"`
	Journal      string `json:"journal"`
	CompleteNote string `json:"complete_note"`
	Fixture      struct {
		Map          string         `json:"map"`
		Spawn        Tile           `json:"spawn"`
		PrereqFishXP map[string]int `json:"prerequisite_fishing_xp"`
	} `json:"fixture"`
	Objectives []struct {
		Event string `json:"event"`
		Label string `json:"label"`
	} `json:"objectives"`
	Rewards map[string]int `json:"rewards"`
	Night   struct {
		From int `json:"from"`
		To   int `json:"to"`
	} `json:"night"`
	Places struct {
		Iven   Tile   `json:"iven"`
		Trail  []Tile `json:"trail"`
		Den    Tile   `json:"den"`
		Sluice Tile   `json:"sluice"`
		Fight  []Tile `json:"fight"`
		Shoal  struct {
			Tile
			Item  string `json:"item"`
			Level int    `json:"level"`
		} `json:"shoal"`
	} `json:"places"`
	Avoid []struct {
		X   int    `json:"x"`
		Y   int    `json:"y"`
		Why string `json:"why"`
	} `json:"avoid"`
	Creature Creature          `json:"creature"`
	Text     map[string]string `json:"text"`
	Iven     struct {
		Detail        string   `json:"detail"`
		Available     []string `json:"available"`
		Thread        []string `json:"thread"`
		Den           []string `json:"den"`
		Racehob       []string `json:"racehob"`
		Complete      []string `json:"complete"`
		CompleteNight []string `json:"complete_night"`
	} `json:"iven"`
	Dressing []struct {
		Stage string `json:"stage"`
		What  string `json:"what"`
	} `json:"dressing"`
}

// Skills mirrors the 19 independent server tracks.
var SkillNames = []string{"woodcutting", "mining", "fishing", "foraging", "crafting", "harmony",
	"cooking", "gardening", "weaving", "carpentry", "smithing", "engraving", "boatbuilding",
	"navigation", "restoration", "attack", "strength", "defence", "magic"}

// Existing creatures' pulse lengths per beat on main at 947fa9d, used to
// prove the new rhythm is distinct. Glimmer 10, Mireback 8, Veilfin
// swell 10 then rush 7, Cairnweaver toll 12, echo 7, aftertone 6.
var existingRhythms = map[string][]int{
	"glimmer": {10}, "mire": {8}, "veil": {10, 7}, "weaver": {12, 7, 6},
}

// Items Nella Vey already buys on main. Every creature drop must have a
// buyer (TestMerchantCatalogAndReachability), and the quest adds no item.
var nellaBuys = map[string]bool{"dust": true, "peat": true, "wood": true, "ore": true, "fish": true,
	"herbs": true, "willow": true, "tin": true, "perch": true, "sage": true, "stew": true, "rowan": true,
	"heather": true, "dace": true, "yew": true, "shale": true, "eel": true, "myrtle": true}

func Load(path string) (Story, error) {
	var s Story
	raw, err := os.ReadFile(path)
	if err != nil {
		return s, err
	}
	d := json.NewDecoder(bytes.NewReader(raw))
	d.DisallowUnknownFields()
	return s, d.Decode(&s)
}

// Map is the valley's walkability from the server.
// '.' open, '#' solid, '~' river, 'o' occupied, 'G' personal gate.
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
		return m, fmt.Errorf("map has %d rows", len(m.rows))
	}
	return m, sc.Err()
}

func (m Map) at(t Tile) byte {
	if t.Y < 0 || t.Y >= len(m.rows) || t.X < 0 || t.X >= len(m.rows[t.Y]) {
		return ' '
	}
	return m.rows[t.Y][t.X]
}

func (m Map) Open(t Tile) bool { return m.at(t) == '.' }

// Route is the length of a shortest gate-free walk, or -1.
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
			if _, seen := dist[n]; !seen && m.Open(n) {
				dist[n] = dist[p] + 1
				queue = append(queue, n)
			}
		}
	}
	return -1
}

// Steps is the creature's pulse length for one beat: one knock gap per
// knock, then one more gap to the beat where the next knock would fall.
func (c Creature) Steps(beat int) int {
	n := c.Phrase[beat%len(c.Phrase)]
	return c.KnockGap * (n + 1)
}

func sameCycle(a []int, b []int) bool {
	for shift := range b {
		match := true
		for i := range max(len(a), len(b)) * 2 {
			if a[i%len(a)] != b[(i+shift)%len(b)] {
				match = false
				break
			}
		}
		if match {
			return true
		}
	}
	return false
}

func ascii(s string) bool {
	for _, r := range s {
		if r < 0x20 || r > 0x7e {
			return false
		}
	}
	return true
}

func (s Story) Validate(m Map) error {
	var errs []error
	fail := func(format string, a ...any) { errs = append(errs, fmt.Errorf(format, a...)) }
	if s.ID == "" || s.Title == "" || s.Journal == "" || s.CompleteNote == "" || s.Requires == "" {
		fail("missing id, title, requirement or journal text")
	}
	known := map[string]bool{}
	for _, k := range SkillNames {
		known[k] = true
	}
	total := 0
	for skill, xp := range s.Rewards {
		if !known[skill] || xp <= 0 || xp > 100 {
			fail("bad reward %s=%d", skill, xp)
		}
		total += xp
	}
	if total == 0 || total > 200 {
		fail("reward total %d", total)
	}
	want := []string{"thread", "den", s.Creature.ID}
	if len(s.Objectives) != len(want) {
		fail("objectives must be %v", want)
	} else {
		for i, o := range s.Objectives {
			if o.Event != want[i] || o.Label == "" {
				fail("objective %d must be %s", i, want[i])
			}
		}
	}

	avoided := func(t Tile) string {
		for _, a := range s.Avoid {
			if a.X == t.X && a.Y == t.Y {
				return a.Why
			}
		}
		if t.X >= 33 && t.Y <= 16 {
			return "Larkcross"
		}
		return ""
	}
	walk := func(name string, t Tile) {
		if why := avoided(t); why != "" {
			fail("%s %v collides with %s", name, t, why)
		}
		if !m.Open(t) || m.Route(s.Fixture.Spawn, t) < 0 {
			fail("%s %v is not reachable open ground", name, t)
		}
	}
	p := s.Places
	walk("iven", p.Iven)
	walk("den", p.Den)
	for _, t := range p.Trail {
		walk("trail", t)
	}
	if len(p.Trail) == 0 || p.Trail[len(p.Trail)-1] != p.Den {
		fail("the trail must end at the den")
	}
	for i := 1; i < len(p.Trail); i++ {
		if d := abs(p.Trail[i].X-p.Trail[i-1].X) + abs(p.Trail[i].Y-p.Trail[i-1].Y); d > 2 {
			fail("trail gap of %d tiles between %v and %v", d, p.Trail[i-1], p.Trail[i])
		}
	}
	if d := abs(p.Trail[0].X-p.Iven.X) + abs(p.Trail[0].Y-p.Iven.Y); d > 2 {
		fail("the trail must start at Iven's window")
	}
	// The creature lives on river water, so it adds no solid tile.
	if m.at(p.Sluice) != '~' {
		fail("sluice %v must be river water", p.Sluice)
	}
	for _, t := range p.Fight {
		walk("fight", t)
		if !t.adjacent(p.Sluice) {
			fail("fight tile %v is not beside the sluice", t)
		}
	}
	if !contains(p.Fight, p.Den) {
		fail("the den must be a fight tile")
	}
	if m.at(p.Shoal.Tile) != '~' || p.Shoal.Item == "" || p.Shoal.Level < 1 {
		fail("bad shoal")
	}
	fishXP := 0
	for _, xp := range s.Fixture.PrereqFishXP {
		fishXP += xp
	}
	if 20*(p.Shoal.Level-1)*(p.Shoal.Level-1) > fishXP {
		fail("the shoal needs fishing level %d but the prerequisite only guarantees %d XP", p.Shoal.Level, fishXP)
	}

	night := s.Night
	if night.From < 0 || night.From >= 1440 || night.To < 0 || night.To >= 1440 {
		fail("night window out of range")
	}
	length := (night.To - night.From + 1440) % 1440
	if length < 360 || length > 720 {
		fail("night lasts %d game minutes, want 6 to 12 hours", length)
	}

	c := s.Creature
	if c.ID == "" || c.Name == "" || c.MaxHP < 1 || c.PlayerMaxHP < 1 || c.Damage < 1 || c.KnockGap < 2 || c.XP < 1 || c.XP > 100 {
		fail("bad creature stats")
	}
	if c.Rare != "" || !nellaBuys[c.Common] {
		fail("the creature must drop one item Nella already buys, and no rare")
	}
	if c.GuardSteps < c.KnockGap || c.GuardSteps >= 2*c.KnockGap {
		fail("the Ward window must open on the last knock and not before the one before it")
	}
	if len(c.Phrase) == 0 {
		fail("empty knock phrase")
	}
	for _, n := range c.Phrase {
		if n < 1 || n > 3 {
			fail("a beat has 1 to 3 knocks, got %d", n)
		}
	}
	var cycle []int
	for beat := range c.Phrase {
		cycle = append(cycle, c.Steps(beat))
	}
	for id, other := range existingRhythms {
		if sameCycle(cycle, other) {
			fail("rhythm %v repeats the %s", cycle, id)
		}
	}
	for _, need := range []string{"trail", "trail_end", "den_night", "den_perch", "first_sight", "victory", "defeat"} {
		if s.Text[need] == "" {
			fail("missing text %s", need)
		}
	}
	iv := s.Iven
	for name, set := range map[string][]string{"available": iv.Available, "thread": iv.Thread, "den": iv.Den, "racehob": iv.Racehob, "complete": iv.Complete} {
		if len(set) < 2 {
			fail("Iven needs at least two %s lines", name)
		}
	}
	if len(iv.CompleteNight) == 0 || iv.Detail == "" {
		fail("Iven needs a night line and a personal detail")
	}
	for _, text := range s.texts() {
		if !ascii(text) || len(text) > 240 || strings.TrimSpace(text) != text {
			fail("text must be trimmed ASCII under 240 characters: %q", text)
		}
	}
	return errors.Join(errs...)
}

func (s Story) texts() []string {
	out := []string{s.Title, s.Journal, s.CompleteNote, s.Creature.Name, s.Creature.Look, s.Creature.Warning, s.Creature.Guide, s.Iven.Detail}
	for _, t := range s.Text {
		out = append(out, t)
	}
	for _, o := range s.Objectives {
		out = append(out, o.Label)
	}
	iv := s.Iven
	for _, set := range [][]string{iv.Available, iv.Thread, iv.Den, iv.Racehob, iv.Complete, iv.CompleteNight} {
		out = append(out, set...)
	}
	return out
}

func abs(v int) int {
	if v < 0 {
		return -v
	}
	return v
}

func contains(tiles []Tile, t Tile) bool {
	for _, x := range tiles {
		if x == t {
			return true
		}
	}
	return false
}
