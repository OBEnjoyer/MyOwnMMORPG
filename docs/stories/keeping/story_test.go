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
	cornerSide = Tile{2, 1}
	bench      = Tile{2, 0}
	dry        = World{Weather: "clear"}
	wet        = World{Weather: "rain"}
)

func fresh(name string) Character {
	return Character{Name: name, Tile: Tile{10, 8}, XP: map[string]int{"harmony": 55, "mining": 20}}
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

func TestCatalogIsValid(t *testing.T) {
	s, m := load(t)
	if err := s.Validate(m); err != nil {
		t.Fatal(err)
	}
}

func TestEveryPlaceIsReachableWithoutAGate(t *testing.T) {
	s, m := load(t)
	spawn := s.Fixture.Spawn
	tiles := append([]Tile{s.Places.Corner.Tile}, s.Places.Corner.Service...)
	tiles = append(tiles, s.Places.Wenna.Service...)
	for _, tile := range tiles {
		n := m.Route(spawn, tile)
		if n < 0 || n > 20 {
			t.Errorf("%v is %d steps from spawn", tile, n)
		}
	}
	// Bench to corner is a short, natural glance and walk.
	if n := m.Route(bench, cornerSide); n != 1 {
		t.Errorf("bench to corner is %d steps", n)
	}
	// The gates stay shut in the fixture: nothing beyond them is reachable.
	for _, beyond := range []Tile{{30, 2}, {5, 20}} {
		if m.Route(spawn, beyond) >= 0 {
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
	}
	for name, mutate := range cases {
		t.Run(name, func(t *testing.T) {
			c := s
			c.Places.Corner.Service = append([]Tile(nil), s.Places.Corner.Service...)
			c.Places.Wenna.Service = append([]Tile(nil), s.Places.Wenna.Service...)
			c.Actions, c.Rewards, c.Results, c.Dialogue = maps.Clone(s.Actions), maps.Clone(s.Rewards), maps.Clone(s.Results), maps.Clone(s.Dialogue)
			mutate(&c)
			if err := c.Validate(m); err == nil {
				t.Fatal("accepted")
			}
		})
	}
}

// The rain route: noticing the square of standing water skips the search.
func TestRainRouteCompletesOnce(t *testing.T) {
	s, _ := load(t)
	c := Move(fresh("Fern"), cornerSide)
	c, text, err := s.Inspect(c, wet)
	if err != nil || c.Keeping.Stage != "outlined" || !strings.Contains(text, "standing water") && !strings.Contains(text, "Rain stands") {
		t.Fatalf("rain inspect: %v %q %q", err, c.Keeping.Stage, text)
	}
	if _, err := s.Start(c, "search", dry); !errors.Is(err, ErrOrder) {
		t.Fatalf("search after outline: %v", err)
	}
	c = work(t, s, c, "peel", wet)
	c = work(t, s, c, "lift", wet)
	c = Move(c, bench)
	c, node, _, err := s.Talk(c, wet, 0)
	if err != nil || node != "jar_unmet" {
		t.Fatalf("talk: %v %q", err, node)
	}
	c = choose(t, s, c, "Shall we open it?")
	c = choose(t, s, c, "I'll play it from the floor.")
	if c.Keeping.Stage != "delivered" || !c.Keeping.Met {
		t.Fatalf("after give: %+v", c.Keeping)
	}
	before := maps.Clone(c.XP)
	c = work(t, s, Move(c, cornerSide), "play", dry)
	if c.Keeping.Stage != "complete" {
		t.Fatal(c.Keeping.Stage)
	}
	for skill, xp := range s.Rewards {
		if c.XP[skill] != before[skill]+xp {
			t.Errorf("%s: %d, want %d", skill, c.XP[skill], before[skill]+xp)
		}
	}
}

// The fair alternative: a timed Foraging search in any dry weather.
func TestDryRouteMatchesRainReward(t *testing.T) {
	s, _ := load(t)
	run := func(w World) map[string]int {
		c := Move(fresh("Fern"), cornerSide)
		c = must3(t, s.Inspect, c, w)
		if w.Weather != "rain" {
			if c.Keeping.Stage != "noticed" {
				t.Fatalf("dry inspect left %q", c.Keeping.Stage)
			}
			if _, err := s.Start(c, "peel", w); !errors.Is(err, ErrOrder) {
				t.Fatalf("peel before search: %v", err)
			}
			c = work(t, s, c, "search", w)
		}
		c = work(t, s, c, "peel", w)
		c = work(t, s, c, "lift", w)
		c = Move(c, bench)
		c, _, _, _ = s.Talk(c, w, 0)
		c = choose(t, s, c, "Shall we open it?")
		c = choose(t, s, c, "I'll play it from the floor.")
		c = work(t, s, Move(c, cornerSide), "play", w)
		return c.XP
	}
	rain := run(wet)
	for _, weather := range []string{"clear", "cloudy", "mist"} {
		if got := run(World{Weather: weather}); !reflect.DeepEqual(got, rain) {
			t.Errorf("%s route gave %v, rain gave %v", weather, got, rain)
		}
	}
}

func must3(t *testing.T, f func(Character, World) (Character, string, error), c Character, w World) Character {
	t.Helper()
	c, _, err := f(c, w)
	if err != nil {
		t.Fatal(err)
	}
	return c
}

// Meeting Wenna first, then following her hint. Barks track progress.
func TestWennaRouteAndProgressBarks(t *testing.T) {
	s, _ := load(t)
	c := Move(fresh("Fern"), bench)
	c, node, bark, err := s.Talk(c, dry, 0)
	if err != nil || node != "first" || bark != "" {
		t.Fatalf("first talk: %v %q %q", err, node, bark)
	}
	c = choose(t, s, c, "Who is it for?")
	c = choose(t, s, c, "Where did the two of you used to go?")
	if c.Talking != "byre" || !c.Keeping.Met {
		t.Fatalf("byre: %q %+v", c.Talking, c.Keeping)
	}
	c = choose(t, s, c, "I'll take a look.")

	seen := map[string]bool{}
	expect := func(stage string, pool []string) {
		t.Helper()
		_, node, bark, err := s.Talk(Move(c, bench), dry, 0)
		if err != nil || node != "" {
			t.Fatalf("%s: %v %q", stage, err, node)
		}
		if !contains(pool, bark) {
			t.Fatalf("%s bark %q is not from its own set", stage, bark)
		}
		seen[bark] = true
	}
	expect("unnoticed", s.BarkSets.Noticed.Default)
	c = Move(c, cornerSide)
	c = must3(t, s.Inspect, c, dry)
	c = work(t, s, c, "search", dry)
	expect("outlined", s.BarkSets.Outlined.Default)
	c = work(t, s, Move(c, cornerSide), "peel", dry)
	expect("turf", s.BarkSets.Turf.Default)
	c = work(t, s, Move(c, cornerSide), "lift", dry)
	c, node, _, _ = s.Talk(Move(c, bench), dry, 0)
	if node != "jar" {
		t.Fatalf("met character opened %q", node)
	}
	c = choose(t, s, c, "Not yet.")
	if c.Keeping.Stage != "uncovered" {
		t.Fatal("declining handed over the jar")
	}
	c, _, _, _ = s.Talk(c, dry, 0)
	c = choose(t, s, c, "I'll play it from the floor.")
	expect("delivered", s.BarkSets.Delivered.Default)
	c = work(t, s, Move(c, cornerSide), "play", dry)
	expect("complete", s.BarkSets.Complete.Default)
	if len(seen) != 5 {
		t.Fatalf("barks repeated across stages: %v", seen)
	}

	// Return visits rotate by day and respond to rain and the rung bell.
	days := map[string]bool{}
	for day := range 6 {
		_, _, bark, _ := s.Talk(Move(c, bench), dry, day)
		days[bark] = true
	}
	if len(days) != len(s.BarkSets.Complete.Default) {
		t.Errorf("rotation covered %d of %d lines", len(days), len(s.BarkSets.Complete.Default))
	}
	if _, _, b, _ := s.Talk(Move(c, bench), wet, 3); !contains(s.BarkSets.Complete.Rain, b) {
		t.Errorf("rain bark %q", b)
	}
	if _, _, b, _ := s.Talk(Move(c, bench), World{Weather: "clear", BellDone: true}, 1); !contains(s.BarkSets.Complete.Bell, b) {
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

// A stranger hears only her ambient lines, never progress hints.
func TestStrangerHearsAmbientOnly(t *testing.T) {
	s, _ := load(t)
	c := Move(fresh("Pip"), bench)
	for day := range 4 {
		if b := s.Bark(c, dry, day); !contains(s.BarkSets.Ambient, b) {
			t.Fatalf("stranger heard %q", b)
		}
	}
}

func TestJarLinesFollowChoiceAndSharedBell(t *testing.T) {
	s, _ := load(t)
	c := fresh("Fern")
	c.Keeping = State{Stage: "uncovered", Met: true}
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
	c = Move(c, cornerSide)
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
	for _, stage := range stageOrder {
		c := Move(fresh("Fern"), cornerSide)
		c.Keeping = State{Stage: stage, Met: true}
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
		if _, _, err := s.Choose(c, 0); !errors.Is(err, ErrTalk) {
			t.Errorf("%s chose without a conversation: %v", stage, err)
		}
		if _, _, err := s.Finish(c, World{Tick: 1 << 30}); !errors.Is(err, ErrNoWork) {
			t.Errorf("%s finished nothing: %v", stage, err)
		}
	}
	// A forged conversation cannot hand over a jar that was never found.
	c := Move(fresh("Fern"), bench)
	c.Talking = "jar"
	if _, _, err := s.Choose(c, 0); !errors.Is(err, ErrOrder) {
		t.Fatalf("forged give: %v", err)
	}
}

func TestRequestsFromTheWrongTileFail(t *testing.T) {
	s, _ := load(t)
	far := fresh("Fern") // standing at spawn
	if _, _, err := s.Inspect(far, wet); !errors.Is(err, ErrTooFar) {
		t.Errorf("inspect: %v", err)
	}
	far.Keeping.Stage = "noticed"
	if _, err := s.Start(far, "search", dry); !errors.Is(err, ErrTooFar) {
		t.Errorf("search: %v", err)
	}
	if _, _, _, err := s.Talk(far, dry, 0); !errors.Is(err, ErrTooFar) {
		t.Errorf("talk: %v", err)
	}
	onTop := Move(fresh("Fern"), s.Places.Corner.Tile)
	if _, _, err := s.Inspect(onTop, wet); !errors.Is(err, ErrTooFar) {
		t.Errorf("standing on the slab: %v", err)
	}
	// Walking away from Wenna ends the conversation.
	c := Move(fresh("Fern"), bench)
	c, _, _, _ = s.Talk(c, dry, 0)
	c = Move(c, Tile{3, 1})
	if _, _, err := s.Choose(c, 0); !errors.Is(err, ErrTalk) {
		t.Errorf("choice after leaving: %v", err)
	}
}

func TestInterruptedOrEarlyWorkGivesNothing(t *testing.T) {
	s, _ := load(t)
	c := Move(fresh("Fern"), cornerSide)
	c.Keeping.Stage = "delivered"
	c = start(t, s, c, "play", World{Tick: 100})
	if _, err := s.Start(c, "play", World{Tick: 101}); !errors.Is(err, ErrBusy) {
		t.Fatalf("double start: %v", err)
	}
	if _, _, err := s.Finish(c, World{Tick: c.Work.Done - 1}); !errors.Is(err, ErrEarly) {
		t.Fatalf("early: %v", err)
	}
	moved := Move(c, Tile{1, 2}) // still beside the corner, but the work was interrupted
	if _, _, err := s.Finish(moved, World{Tick: c.Work.Done}); !errors.Is(err, ErrNoWork) {
		t.Fatalf("after moving: %v", err)
	}
	// A forged record that kept the work after a step is rejected too.
	forged := moved
	forged.Work = c.Work
	if _, _, err := s.Finish(forged, World{Tick: c.Work.Done}); !errors.Is(err, ErrTooFar) {
		t.Fatalf("forged work: %v", err)
	}
	if moved.XP["harmony"] != 55 || moved.Keeping.Stage != "delivered" {
		t.Fatal("interrupted work changed progress")
	}
}

// A failed write keeps the old record. The retry succeeds exactly once,
// and the reward cannot be claimed again after a restart.
func TestFailedCommitRetryAndRestart(t *testing.T) {
	s, _ := load(t)
	saved := Move(fresh("Fern"), cornerSide)
	saved.Keeping = State{Stage: "delivered", Met: true}
	saved = start(t, s, saved, "play", World{Tick: 10})
	done := World{Tick: saved.Work.Done}

	attempt, _, err := s.Finish(saved, done)
	if err != nil || attempt.Keeping.Stage != "complete" {
		t.Fatal(err)
	}
	if saved.Keeping.Stage != "delivered" || saved.XP["harmony"] != 55 || saved.Work == nil {
		t.Fatal("the uncommitted attempt leaked into the saved record")
	}
	saved, _, err = s.Finish(saved, done) // retry after the failed write
	if err != nil {
		t.Fatal(err)
	}
	want := map[string]int{"harmony": 90, "mining": 40, "foraging": 15, "gardening": 30}
	if !reflect.DeepEqual(saved.XP, want) {
		t.Fatalf("XP %v, want %v", saved.XP, want)
	}

	raw, _ := json.Marshal(saved)
	var restored Character
	if err := json.Unmarshal(raw, &restored); err != nil {
		t.Fatal(err)
	}
	if err := ValidateState(restored.Keeping); err != nil {
		t.Fatal(err)
	}
	if _, err := s.Start(restored, "play", done); !errors.Is(err, ErrComplete) {
		t.Fatalf("replay after restart: %v", err)
	}
	stale := restored
	stale.Work = &Work{"play", 0, cornerSide}
	if _, _, err := s.Finish(stale, done); !errors.Is(err, ErrComplete) {
		t.Fatalf("stale work after restart: %v", err)
	}
	if _, text, err := s.Inspect(restored, wet); err != nil || !strings.Contains(text, "cornflowers") {
		t.Fatalf("completed corner: %v %q", err, text)
	}
	if !reflect.DeepEqual(restored.XP, want) {
		t.Fatal("restart changed XP")
	}
}

func TestCharactersProgressSeparately(t *testing.T) {
	s, _ := load(t)
	fern := Move(fresh("Fern"), cornerSide)
	fern.Keeping = State{Stage: "complete", Met: true}
	pip := Move(fresh("Pip"), Tile{1, 0})
	if s.Hover(fern) == s.Hover(pip) {
		t.Fatal("both characters see the same corner")
	}
	pip, _, err := s.Inspect(pip, wet)
	if err != nil || pip.Keeping.Stage != "outlined" || fern.Keeping.Stage != "complete" {
		t.Fatalf("pip %+v, fern %+v, %v", pip.Keeping, fern.Keeping, err)
	}
	if pip.XP["harmony"] != 55 {
		t.Fatal("noticing granted XP")
	}
}

func TestSaveValidation(t *testing.T) {
	good := []State{{}, {Stage: "noticed", Met: true}, {Stage: "uncovered", Opened: true}, {Stage: "complete", Opened: true, Met: true}}
	for _, st := range good {
		if err := ValidateState(st); err != nil {
			t.Errorf("%+v: %v", st, err)
		}
	}
	for _, st := range []State{{Stage: "found"}, {Stage: "turf", Opened: true}, {Opened: true}} {
		if err := ValidateState(st); err == nil {
			t.Errorf("%+v accepted", st)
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
		{"lift", map[string]int{"mining": 500}, 12}, // level 6
		{"play", map[string]int{"harmony": 1000000}, 4},
	}
	for _, tc := range cases {
		a := s.Actions[tc.kind]
		if got := Steps(a.Steps, tc.xp[a.Skill]); got != tc.want {
			t.Errorf("%s with %v: %d ticks, want %d", tc.kind, tc.xp, got, tc.want)
		}
	}
}
