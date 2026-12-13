package keeping

import (
	"encoding/json"
	"errors"
	"maps"
	"reflect"
	"strings"
	"testing"
)

func load(t *testing.T) (Story, Map) {
	t.Helper()
	s, err := Load("keeping.json")
	if err != nil {
		t.Fatal(err)
	}
	m, err := LoadMap(s.Fixture.Map)
	if err != nil {
		t.Fatal(err)
	}
	return s, m
}

var (
	corner = Tile{1, 1}
	bench  = Tile{2, 0}
	beside = Tile{2, 1}
	spawn  = Tile{10, 8}
	dry    = World{Weather: "clear"}
	wet    = World{Weather: "rain"}
)

func fresh(name string) Character {
	return Character{Name: name, Tile: spawn, XP: map[string]int{"harmony": 55, "mining": 20}}
}

func at(c Character, tile Tile, progress *Progress) Character {
	c.Tile, c.Keeping = tile, progress
	return c
}

func record(events ...string) *Progress {
	p := &Progress{"active", map[string]int{}}
	for _, e := range events {
		p.Counts[e] = 1
	}
	return p
}

func start(t *testing.T, s Story, c Character, kind string, w World) Character {
	t.Helper()
	c, err := s.Start(c, kind, w)
	if err != nil {
		t.Fatalf("%s: %v", kind, err)
	}
	return c
}

// work starts and finishes one timed action at the corner.
func work(t *testing.T, s Story, c Character, kind string, w World) Character {
	t.Helper()
	c = start(t, s, c, kind, w)
	w.Tick = c.Work.Done
	c, _, err := s.Finish(c, w)
	if err != nil {
		t.Fatalf("%s: %v", kind, err)
	}
	return c
}

func choose(t *testing.T, s Story, c Character, text string) Character {
	t.Helper()
	for i, ch := range s.Dialogue[c.Talking].Choices {
		if ch.Text == text {
			c, _, err := s.Choose(c, i)
			if err != nil {
				t.Fatalf("%q: %v", text, err)
			}
			return c
		}
	}
	t.Fatalf("no choice %q in %s", text, c.Talking)
	return c
}

func talk(t *testing.T, s Story, c Character, w World) Character {
	t.Helper()
	c, _, _, err := s.Talk(s.Move(c, bench, w), w, 0)
	if err != nil {
		t.Fatal(err)
	}
	return c
}

// playThrough runs every step from a fresh character in one weather.
func playThrough(t *testing.T, s Story, c Character, w World) Character {
	t.Helper()
	c = s.Move(c, corner, w)
	if c.stage() == "noticed" {
		c = work(t, s, c, "search", w)
	}
	c = work(t, s, c, "peel", w)
	c = work(t, s, c, "lift", w)
	c = talk(t, s, c, w)
	if c.Talking == "jar_unmet" {
		c = choose(t, s, c, "Shall we open it?")
	}
	c = choose(t, s, c, "I'll play it from the floor.")
	c = work(t, s, s.Move(c, corner, w), "play", w)
	c, err := s.Claim(c)
	if err != nil {
		t.Fatal(err)
	}
	return c
}

func TestCatalogIsValid(t *testing.T) {
	s, m := load(t)
	if err := s.Validate(m); err != nil {
		t.Fatal(err)
	}
}

func TestEveryPlaceIsReachableWithoutAGate(t *testing.T) {
	s, m := load(t)
	tiles := append([]Tile{s.Places.Corner.Tile}, s.Places.Wenna.Service...)
	for _, tile := range tiles {
		if n := m.Route(s.Fixture.Spawn, tile); n < 0 || n > 20 {
			t.Errorf("%v is %d steps from spawn", tile, n)
		}
	}
	if n := m.Route(bench, corner); n != 2 {
		t.Errorf("bench to corner is %d steps", n)
	}
	for _, beyond := range []Tile{{30, 2}, {5, 20}} {
		if m.Route(s.Fixture.Spawn, beyond) >= 0 {
			t.Errorf("%v was reached through a closed gate", beyond)
		}
	}
}

func TestValidateRejectsImpossibleOrCollidingData(t *testing.T) {
	s, m := load(t)
	cases := map[string]func(*Story){
		"cottage tile":  func(s *Story) { s.Places.Corner.Tile = Tile{4, 4} },
		"river tile":    func(s *Story) { s.Places.Corner.Tile = Tile{15, 3} },
		"occupied":      func(s *Story) { s.Places.Corner.Tile = Tile{7, 7} },
		"behind a gate": func(s *Story) { s.Places.Corner.Tile = Tile{30, 3} },
		"trader":        func(s *Story) { s.Places.Wenna.Service = []Tile{{8, 5}, {8, 4}} },
		"larkcross":     func(s *Story) { s.Avoid = nil; s.Places.Corner.Tile = Tile{34, 5} },
		"far service":   func(s *Story) { s.Places.Corner.Service = []Tile{{3, 1}} },
		"bench on grid": func(s *Story) { s.Places.Wenna.Bench = [2]float64{2, 0} },
		"unknown skill": func(s *Story) { s.Rewards = map[string]int{"luck": 10} },
		"stage skip":    func(s *Story) { a := s.Actions["peel"]; a.To = "uncovered"; s.Actions["peel"] = a },
		"dangling choice": func(s *Story) {
			n := s.Dialogue["byre"]
			n.Choices = []Choice{{Text: "On", Next: "nowhere"}}
			s.Dialogue["byre"] = n
		},
		"missing bark": func(s *Story) { s.BarkSets.Turf.Default = s.BarkSets.Turf.Default[:1] },
		"non-ascii":    func(s *Story) { s.Results["open"] = "Bryony\u2019s" },
		"orphan node": func(s *Story) {
			s.Dialogue["extra"] = Node{Lines: []Line{{"wenna", "Hm.", ""}}, Choices: []Choice{{"Bye", "", ""}}}
		},
		"no called text": func(s *Story) { delete(s.Corner, "called") },
	}
	for name, mutate := range cases {
		t.Run(name, func(t *testing.T) {
			c := s
			c.Places.Corner.Service = append([]Tile(nil), s.Places.Corner.Service...)
			c.Places.Wenna.Service = append([]Tile(nil), s.Places.Wenna.Service...)
			c.Actions, c.Rewards, c.Results, c.Dialogue, c.Corner = maps.Clone(s.Actions), maps.Clone(s.Rewards), maps.Clone(s.Results), maps.Clone(s.Dialogue), maps.Clone(s.Corner)
			mutate(&c)
			if err := c.Validate(m); err == nil {
				t.Fatal("accepted")
			}
		})
	}
}

// The rain route: stepping onto the square of standing water skips the search.
func TestRainRouteNeedsNoSearch(t *testing.T) {
	s, _ := load(t)
	c := s.Move(fresh("Fern"), corner, wet)
	if c.stage() != "outlined" || c.Keeping.Counts["noticed"] != 1 {
		t.Fatalf("rain visit left %q %v", c.stage(), c.Keeping)
	}
	if _, err := s.Start(c, "search", dry); !errors.Is(err, ErrOrder) {
		t.Fatalf("search after outline: %v", err)
	}
	again := s.Move(s.Move(c, beside, wet), corner, wet)
	if !reflect.DeepEqual(again.Keeping, c.Keeping) {
		t.Fatalf("revisit changed the record: %v", again.Keeping)
	}
}

// The fair alternative: a timed Foraging search in any dry weather.
// Every route ends with the same reward, and the claim is separate.
func TestEveryWeatherGivesTheSameReward(t *testing.T) {
	s, _ := load(t)
	want := maps.Clone(fresh("").XP)
	for skill, xp := range s.Rewards {
		want[skill] += xp
	}
	for _, weather := range []string{"rain", "clear", "cloudy", "mist"} {
		c := playThrough(t, s, fresh("Fern"), World{Weather: weather})
		if !reflect.DeepEqual(c.XP, want) || c.stage() != "complete" {
			t.Errorf("%s: %v %q", weather, c.XP, c.stage())
		}
		if err := s.ValidateRecord(c.Keeping); err != nil {
			t.Errorf("%s: %v", weather, err)
		}
	}
}

// Without the optional flags, the story still plays and degrades its lines.
func TestPlaysWithoutOptionalFlags(t *testing.T) {
	s, _ := load(t)
	s.Integration.Flags = false
	c := playThrough(t, s, fresh("Fern"), dry)
	if c.stage() != "complete" || len(c.Keeping.Counts) != len(Objectives) {
		t.Fatalf("%q %v", c.stage(), c.Keeping.Counts)
	}
	if _, _, err := s.OpenJar(at(fresh("Pip"), corner, record("noticed", "outline", "turf", "slate"))); !errors.Is(err, ErrOrder) {
		t.Fatalf("open without flags: %v", err)
	}
	if err := s.ValidateRecord(record("noticed", "met")); err == nil {
		t.Fatal("accepted a flag the server does not store")
	}
	p := talk(t, s, fresh("Pip"), dry)
	p = choose(t, s, p, "Who is it for?")
	p = choose(t, s, p, "I hope she comes.")
	if p.stage() != "noticed" {
		t.Fatalf("talking left %q", p.stage())
	}
}

func TestWennaRouteAndProgressBarks(t *testing.T) {
	s, _ := load(t)
	c, node, bark, err := s.Talk(s.Move(fresh("Fern"), bench, dry), dry, 0)
	if err != nil || node != "first" || bark != "" || c.Keeping != nil {
		t.Fatalf("first talk: %v %q %q %v", err, node, bark, c.Keeping)
	}
	c = choose(t, s, c, "Who is it for?")
	c = choose(t, s, c, "Where did the two of you used to go?")
	if c.Talking != "byre" || !c.Keeping.flag("met") || c.stage() != "noticed" {
		t.Fatalf("byre: %q %v", c.Talking, c.Keeping)
	}
	c = choose(t, s, c, "I'll take a look.")

	seen := map[string]bool{}
	expect := func(stage string, pool []string) {
		t.Helper()
		_, node, bark, err := s.Talk(s.Move(c, bench, dry), dry, 0)
		if err != nil || node != "" || !contains(pool, bark) {
			t.Fatalf("%s: %v %q %q", stage, err, node, bark)
		}
		seen[bark] = true
	}
	expect("noticed", s.BarkSets.Noticed.Default)
	c = work(t, s, s.Move(c, corner, dry), "search", dry)
	expect("outlined", s.BarkSets.Outlined.Default)
	c = work(t, s, s.Move(c, corner, dry), "peel", dry)
	expect("turf", s.BarkSets.Turf.Default)
	c = work(t, s, s.Move(c, corner, dry), "lift", dry)
	c = talk(t, s, c, dry)
	if c.Talking != "jar" {
		t.Fatalf("met character opened %q", c.Talking)
	}
	c = choose(t, s, c, "Not yet.")
	if c.stage() != "uncovered" {
		t.Fatal("declining handed over the jar")
	}
	c = talk(t, s, c, dry)
	c = choose(t, s, c, "I'll play it from the floor.")
	expect("delivered", s.BarkSets.Delivered.Default)
	c = work(t, s, s.Move(c, corner, dry), "play", dry)
	if c = talk(t, s, c, dry); c.Talking != "played" {
		t.Fatalf("after the call Wenna opened %q", c.Talking)
	}
	c, err = s.Claim(c)
	if err != nil {
		t.Fatal(err)
	}
	expect("complete", s.BarkSets.Complete.Default)
	if len(seen) != 5 {
		t.Fatalf("barks repeated across stages: %v", seen)
	}
	days := map[string]bool{}
	for day := range 6 {
		_, _, bark, _ := s.Talk(s.Move(c, bench, dry), dry, day)
		days[bark] = true
	}
	if len(days) != len(s.BarkSets.Complete.Default) {
		t.Errorf("rotation covered %d of %d lines", len(days), len(s.BarkSets.Complete.Default))
	}
	if _, _, b, _ := s.Talk(s.Move(c, bench, wet), wet, 3); !contains(s.BarkSets.Complete.Rain, b) {
		t.Errorf("rain bark %q", b)
	}
	bell := World{Weather: "clear", BellDone: true}
	if _, _, b, _ := s.Talk(s.Move(c, bench, bell), bell, 1); !contains(s.BarkSets.Complete.Bell, b) {
		t.Errorf("bell bark %q", b)
	}
	if s.Hover(c) != "Wenna's seat" {
		t.Errorf("hover %q", s.Hover(c))
	}
}

func contains(pool []string, s string) bool {
	for _, p := range pool {
		if p == s {
			return true
		}
	}
	return false
}

func TestStrangerHearsAmbientOnly(t *testing.T) {
	s, _ := load(t)
	c := s.Move(fresh("Pip"), bench, dry)
	for day := range 4 {
		if b := s.Bark(c, dry, day); !contains(s.BarkSets.Ambient, b) {
			t.Fatalf("stranger heard %q", b)
		}
	}
	c = s.Move(c, corner, dry)
	if b := s.Bark(c, dry, 0); !contains(s.BarkSets.Ambient, b) {
		t.Fatalf("unmet character heard %q", b)
	}
}

func TestJarLinesFollowChoiceAndSharedBell(t *testing.T) {
	s, _ := load(t)
	c := at(fresh("Fern"), corner, record("noticed", "met", "outline", "turf", "slate"))
	has := func(lines []Line, fragment string) bool {
		for _, l := range lines {
			if strings.Contains(l.Text, fragment) {
				return true
			}
		}
		return false
	}
	sealed := s.Lines("jar", c, World{})
	if !has(sealed, "Still sealed") || has(sealed, "wax is broken") || !has(sealed, "still cracked") || has(sealed, "The bell's rung") {
		t.Fatalf("sealed, silent bell: %v", sealed)
	}
	c, _, err := s.OpenJar(c)
	if err != nil {
		t.Fatal(err)
	}
	if _, _, err := s.OpenJar(c); !errors.Is(err, ErrOrder) {
		t.Fatalf("opened twice: %v", err)
	}
	opened := s.Lines("jar", c, World{BellDone: true})
	if has(opened, "Still sealed") || !has(opened, "wax is broken") || has(opened, "still cracked") || !has(opened, "The bell's rung") {
		t.Fatalf("opened, rung bell: %v", opened)
	}
}

// Every out-of-order or replayed request fails and leaves the record as it was.
func TestOutOfOrderRequestsChangeNothing(t *testing.T) {
	s, _ := load(t)
	records := []*Progress{nil}
	for i := 1; i <= len(Objectives); i++ {
		records = append(records, record(Objectives[:i]...))
	}
	done := record(Objectives...)
	done.Status = "complete"
	records = append(records, done)
	for _, p := range records {
		c := at(fresh("Fern"), corner, p)
		stage := c.stage()
		before, _ := json.Marshal(c)
		for kind, a := range s.Actions {
			if a.From == stage {
				continue
			}
			if out, err := s.Start(c, kind, dry); err == nil {
				t.Errorf("%s accepted %s", stage, kind)
			} else if got, _ := json.Marshal(out); string(got) != string(before) {
				t.Errorf("%s/%s changed the record", stage, kind)
			}
		}
		if stage != "uncovered" {
			if _, _, err := s.OpenJar(c); err == nil {
				t.Errorf("%s opened the jar", stage)
			}
		}
		if stage != "called" {
			if _, err := s.Claim(c); err == nil {
				t.Errorf("%s claimed", stage)
			}
		}
		if _, _, err := s.Choose(c, 0); !errors.Is(err, ErrTalk) {
			t.Errorf("%s chose without a conversation: %v", stage, err)
		}
		if _, _, err := s.Finish(c, World{Tick: 1 << 30}); !errors.Is(err, ErrNoWork) {
			t.Errorf("%s finished nothing: %v", stage, err)
		}
	}
	c := at(fresh("Fern"), bench, nil)
	c.Talking = "jar"
	if _, _, err := s.Choose(c, 0); !errors.Is(err, ErrOrder) {
		t.Fatalf("forged give: %v", err)
	}
}

func TestRequestsFromTheWrongTileFail(t *testing.T) {
	s, _ := load(t)
	far := at(fresh("Fern"), beside, record("noticed"))
	if _, err := s.Start(far, "search", dry); !errors.Is(err, ErrTooFar) {
		t.Errorf("search beside the corner: %v", err)
	}
	if _, _, _, err := s.Talk(far, dry, 0); !errors.Is(err, ErrTooFar) {
		t.Errorf("talk: %v", err)
	}
	c, _, _, _ := s.Talk(s.Move(fresh("Fern"), bench, dry), dry, 0)
	c = s.Move(c, Tile{3, 1}, dry)
	if _, _, err := s.Choose(c, 0); !errors.Is(err, ErrTalk) {
		t.Errorf("choice after leaving: %v", err)
	}
}

func TestInterruptedOrEarlyWorkGivesNothing(t *testing.T) {
	s, _ := load(t)
	c := at(fresh("Fern"), corner, record(Objectives[:5]...))
	c = start(t, s, c, "play", World{Tick: 100})
	if _, err := s.Start(c, "play", World{Tick: 101}); !errors.Is(err, ErrBusy) {
		t.Fatalf("double start: %v", err)
	}
	if _, _, err := s.Finish(c, World{Tick: c.Work.Done - 1}); !errors.Is(err, ErrEarly) {
		t.Fatalf("early: %v", err)
	}
	moved := s.Move(s.Move(c, beside, dry), corner, dry)
	if _, _, err := s.Finish(moved, World{Tick: c.Work.Done}); !errors.Is(err, ErrNoWork) {
		t.Fatalf("after moving: %v", err)
	}
	forged := s.Move(c, beside, dry)
	forged.Work = c.Work
	if _, _, err := s.Finish(forged, World{Tick: c.Work.Done}); !errors.Is(err, ErrTooFar) {
		t.Fatalf("forged work: %v", err)
	}
	if moved.XP["harmony"] != 55 || moved.stage() != "delivered" {
		t.Fatal("interrupted work changed progress")
	}
}

func TestRecordValidation(t *testing.T) {
	s, _ := load(t)
	done := record(Objectives...)
	done.Status = "complete"
	good := []*Progress{nil, record("noticed"), record("noticed", "met"), record("noticed", "outline", "turf", "slate", "opened"), done}
	for _, p := range good {
		if err := s.ValidateRecord(p); err != nil {
			t.Errorf("%v: %v", p, err)
		}
	}
	bad := []*Progress{
		record(), record("outline"), record("noticed", "turf"), record("noticed", "opened"),
		{Status: "complete", Counts: map[string]int{"noticed": 1}},
		{Status: "done", Counts: map[string]int{"noticed": 1}},
		{Status: "active", Counts: map[string]int{"noticed": 2}},
		{Status: "active", Counts: map[string]int{"noticed": 1, "outline": 0}},
		{Status: "active", Counts: map[string]int{"noticed": 1, "luck": 1}},
		{Status: "active"},
	}
	for _, p := range bad {
		if err := s.ValidateRecord(p); err == nil {
			t.Errorf("%v accepted", p)
		}
	}
}

func TestOnlyTheMatchingSkillShortensWork(t *testing.T) {
	s, _ := load(t)
	cases := []struct {
		kind string
		xp   map[string]int
		want int
	}{
		{"search", nil, 12},
		{"search", map[string]int{"foraging": 19}, 12},
		{"search", map[string]int{"foraging": 20}, 11},
		{"search", map[string]int{"woodcutting": 5000, "harmony": 5000}, 12},
		{"lift", map[string]int{"mining": 500}, 12},
		{"play", map[string]int{"harmony": 1000000}, 4},
	}
	for _, tc := range cases {
		a := s.Actions[tc.kind]
		if got := Steps(a.Steps, tc.xp[a.Skill]); got != tc.want {
			t.Errorf("%s with %v: %d ticks, want %d", tc.kind, tc.xp, got, tc.want)
		}
	}
}
