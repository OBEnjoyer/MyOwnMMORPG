package millrace

import (
	"encoding/json"
	"errors"
	"maps"
	"reflect"
	"testing"
)

func load(t *testing.T) (Story, Map) {
	t.Helper()
	s, err := Load("millrace.json")
	if err != nil {
		t.Fatal(err)
	}
	m, err := LoadMap(s.Fixture.Map)
	if err != nil {
		t.Fatal(err)
	}
	return s, m
}

const (
	noon     = 720
	midnight = 0
)

var (
	den   = Tile{14, 1}
	east  = Tile{16, 1}
	ivens = Tile{12, 4}
)

func villager(name string) Character {
	return Character{Name: name, Tile: Tile{10, 8}, XP: map[string]int{"fishing": 25}, Items: map[string]int{}, ColoursDone: true}
}

func accepted(t *testing.T, s Story, c Character) Character {
	t.Helper()
	c, err := s.Accept(c)
	if err != nil {
		t.Fatal(err)
	}
	return c
}

func walk(s Story, c Character, to Tile, minute int) Character {
	c = c.clone()
	c.Tile = to
	c, _ = s.Visit(c, minute)
	return c
}

// win fights to victory and settles the duel.
func win(t *testing.T, s Story, c Character, e *Encounter, tick int) Character {
	t.Helper()
	if err := s.Engage(c, e, tick); err != nil {
		t.Fatal(err)
	}
	Fight(e.Battle, attentive("quick"), 2000)
	c, _ = s.Settle(c, e, tick)
	return c
}

func TestCatalogIsValid(t *testing.T) {
	s, m := load(t)
	if err := s.Validate(m); err != nil {
		t.Fatal(err)
	}
}

func TestPlacesAreCloseAndReachable(t *testing.T) {
	s, m := load(t)
	if n := m.Route(s.Places.Iven, s.Places.Den); n < 0 || n > 6 {
		t.Errorf("Iven's window to the den is %d steps", n)
	}
	// The far bank is a second approach over the ferry bridge.
	if n := m.Route(s.Places.Den, east); n < 10 || n > 20 {
		t.Errorf("the far bank is %d steps from the den, want the walk over the bridge", n)
	}
	if n := m.Route(s.Fixture.Spawn, east); n < 0 || n > 20 {
		t.Errorf("the east fight tile is %d steps from spawn", n)
	}
}

func TestValidateRejectsBadData(t *testing.T) {
	s, m := load(t)
	cases := map[string]func(*Story){
		"creature on land":  func(s *Story) { s.Places.Sluice = Tile{14, 2} },
		"fight not beside":  func(s *Story) { s.Places.Fight = []Tile{{13, 1}, {14, 1}} },
		"trail gap":         func(s *Story) { s.Places.Trail = []Tile{{12, 3}, {14, 1}} },
		"trail misses den":  func(s *Story) { s.Places.Trail = []Tile{{12, 3}, {13, 2}} },
		"rare roll":         func(s *Story) { s.Creature.Rare = "star_opal" },
		"new item":          func(s *Story) { s.Creature.Common = "blue_skein" },
		"unsold item":       func(s *Story) { s.Creature.Common = "flax" },
		"same as mireback":  func(s *Story) { s.Creature.Phrase = []int{1}; s.Creature.KnockGap = 4 },
		"early ward window": func(s *Story) { s.Creature.GuardSteps = 7 },
		"short night":       func(s *Story) { s.Night.From, s.Night.To = 1380, 60 },
		"shoal too hard":    func(s *Story) { s.Places.Shoal.Level = 3 },
		"wenna's corner":    func(s *Story) { s.Places.Iven = Tile{1, 1} },
		"one iven line":     func(s *Story) { s.Iven.Den = s.Iven.Den[:1] },
		"objective order":   func(s *Story) { s.Objectives[0], s.Objectives[1] = s.Objectives[1], s.Objectives[0] },
	}
	for name, mutate := range cases {
		t.Run(name, func(t *testing.T) {
			c := s
			c.Places.Fight = append([]Tile(nil), s.Places.Fight...)
			c.Places.Trail = append([]Tile(nil), s.Places.Trail...)
			c.Objectives = append(c.Objectives[:0:0], s.Objectives...)
			c.Creature.Phrase = append([]int(nil), s.Creature.Phrase...)
			mutate(&c)
			if err := c.Validate(m); err == nil {
				t.Fatal("accepted")
			}
		})
	}
}

func TestOnlyAfterTheColourStory(t *testing.T) {
	s, _ := load(t)
	c := villager("Fern")
	c.ColoursDone = false
	if _, err := s.Accept(c); !errors.Is(err, ErrLocked) {
		t.Fatalf("accepted early: %v", err)
	}
	if s.IvenLine(c, noon, 0) != "" {
		t.Fatal("Iven hinted before the colour story")
	}
	c = accepted(t, s, villager("Fern"))
	if _, err := s.Accept(c); !errors.Is(err, ErrActive) {
		t.Fatalf("accepted twice: %v", err)
	}
}

// Night route: at night the knocking reveals the den the moment the
// player reaches the end of the thread.
func TestNightRoute(t *testing.T) {
	s, _ := load(t)
	c := accepted(t, s, villager("Fern"))
	for _, step := range s.Places.Trail[:len(s.Places.Trail)-1] {
		c = walk(s, c, step, midnight)
	}
	if s.Stage(c) != "active" {
		t.Fatalf("the trail before its end recorded %q", s.Stage(c))
	}
	c, text := s.Visit(func() Character { c.Tile = den; return c }(), midnight)
	if s.Stage(c) != "den" || text != s.Text["den_night"] {
		t.Fatalf("night visit: %q %q", s.Stage(c), text)
	}
}

// Daytime alternative: follow the thread, then catch a perch below the wheel.
func TestPerchRouteNeedsNoWaiting(t *testing.T) {
	s, _ := load(t)
	c := accepted(t, s, villager("Fern"))
	c, text := s.Catch(c, "perch")
	if s.Stage(c) != "active" || text != "" {
		t.Fatalf("a perch before the thread counted: %q", s.Stage(c))
	}
	c = walk(s, c, den, noon)
	if s.Stage(c) != "thread" {
		t.Fatalf("daytime visit: %q", s.Stage(c))
	}
	if c, _ = s.Catch(c, "silverfin"); s.Stage(c) != "thread" {
		t.Fatal("the wrong fish counted")
	}
	c, text = s.Catch(c, "perch")
	if s.Stage(c) != "den" || text != s.Text["den_perch"] {
		t.Fatalf("perch: %q %q", s.Stage(c), text)
	}
	if c2, _ := s.Catch(c, "perch"); !reflect.DeepEqual(c2.Millrace, c.Millrace) {
		t.Fatal("a second perch changed the record")
	}
}

// The prerequisite chain always leaves Fishing at level 2 for the perch.
func TestPerchIsWithinReach(t *testing.T) {
	s, _ := load(t)
	xp := 0
	for _, n := range s.Fixture.PrereqFishXP {
		xp += n
	}
	if xp != 25 || level(xp) < s.Places.Shoal.Level {
		t.Fatalf("guaranteed fishing XP %d is level %d", xp, level(xp))
	}
}

func TestEncounterIsSecretUntilTheDen(t *testing.T) {
	s, _ := load(t)
	e := &Encounter{}
	c := walk(s, accepted(t, s, villager("Fern")), den, noon)
	if err := s.Engage(c, e, 0); !errors.Is(err, ErrHidden) {
		t.Fatalf("engaged before the den: %v", err)
	}
	c, _ = s.Catch(c, "perch")
	c.Tile = Tile{14, 2}
	if err := s.Engage(c, e, 0); !errors.Is(err, ErrReach) {
		t.Fatalf("engaged from a distance: %v", err)
	}
	c.Tile = east
	if err := s.Engage(c, e, 0); err != nil {
		t.Fatalf("from the east bank: %v", err)
	}
}

// Complete the quest once. Later victories pay practice and flax only.
func TestCompleteOnceThenPracticeOnly(t *testing.T) {
	s, _ := load(t)
	e := &Encounter{}
	c := walk(s, accepted(t, s, villager("Fern")), den, midnight)
	if _, err := s.Claim(c); !errors.Is(err, ErrUnready) {
		t.Fatalf("early claim: %v", err)
	}
	c = win(t, s, c, e, 0)
	if s.Stage(c) != "racehob" || c.Items["perch"] != 1 || c.XP["attack"] != 20 || c.XP["defence"] != 20 {
		t.Fatalf("after the win: %q %v %v", s.Stage(c), c.Items, c.XP)
	}
	before := maps.Clone(c.XP)
	c, err := s.Claim(c)
	if err != nil {
		t.Fatal(err)
	}
	for skill, xp := range s.Rewards {
		if c.XP[skill] != before[skill]+xp {
			t.Errorf("%s %d, want %d", skill, c.XP[skill], before[skill]+xp)
		}
	}
	if _, err := s.Claim(c); !errors.Is(err, ErrComplete) {
		t.Fatalf("second claim: %v", err)
	}
	if _, err := s.Accept(c); !errors.Is(err, ErrComplete) {
		t.Fatalf("accept after completion: %v", err)
	}
	// The encounter stays open to this character for practice.
	settled := c
	if err := s.Engage(c, e, 10); !errors.Is(err, ErrClaimed) {
		t.Fatalf("engaged during the rest: %v", err)
	}
	c = win(t, s, c, e, restTicks)
	if c.Items["perch"] != 2 || c.XP["attack"] != settled.XP["attack"]+20 || !reflect.DeepEqual(c.Millrace, settled.Millrace) {
		t.Fatalf("practice win: %v %v %v", c.Items, c.XP, c.Millrace)
	}
	if err := s.ValidateRecord(c); err != nil {
		t.Fatal(err)
	}
}

// One creature, two villagers: one challenger at a time, a shared rest,
// and story credit only for the character who earned the den.
func TestTwoVillagersShareOneCreature(t *testing.T) {
	s, _ := load(t)
	e := &Encounter{}
	fern := walk(s, accepted(t, s, villager("Fern")), den, midnight)
	pip := walk(s, accepted(t, s, villager("Pip")), east, midnight)
	if err := s.Engage(pip, e, 0); !errors.Is(err, ErrHidden) {
		t.Fatalf("Pip without the den: %v", err)
	}
	pip = walk(s, pip, den, midnight)
	pip.Tile = east
	if err := s.Engage(fern, e, 0); err != nil {
		t.Fatal(err)
	}
	if err := s.Engage(pip, e, 0); !errors.Is(err, ErrClaimed) {
		t.Fatalf("Pip joined Fern's duel: %v", err)
	}
	Fight(e.Battle, attentive("spark"), 2000)
	if p, text := s.Settle(pip, e, 100); text != "" || !reflect.DeepEqual(p, pip) {
		t.Fatal("Pip settled Fern's duel")
	}
	fern, _ = s.Settle(fern, e, 100)
	if s.Stage(fern) != "racehob" || s.Stage(pip) != "den" || fern.XP["magic"] != 20 || pip.XP["magic"] != 0 {
		t.Fatalf("fern %q %v, pip %q %v", s.Stage(fern), fern.XP, s.Stage(pip), pip.XP)
	}
	if err := s.Engage(pip, e, 100+restTicks-1); !errors.Is(err, ErrClaimed) {
		t.Fatalf("Pip during the rest: %v", err)
	}
	if pip = win(t, s, pip, e, 100+restTicks); s.Stage(pip) != "racehob" {
		t.Fatalf("Pip after the rest: %q", s.Stage(pip))
	}
}

// A lost duel pays nothing and keeps progress; the record survives a restart.
func TestDefeatAndRestartKeepProgress(t *testing.T) {
	s, _ := load(t)
	e := &Encounter{}
	c := walk(s, accepted(t, s, villager("Fern")), den, midnight)
	if err := s.Engage(c, e, 0); err != nil {
		t.Fatal(err)
	}
	Fight(e.Battle, careless("quick"), 2000)
	after, text := s.Settle(c, e, 50)
	if text != s.Text["defeat"] || !reflect.DeepEqual(after, c) || e.Owner != "" || e.RestUntil != 0 {
		t.Fatalf("defeat changed %v %v %q", after.XP, after.Items, text)
	}
	raw, _ := json.Marshal(after)
	var back Character
	if err := json.Unmarshal(raw, &back); err != nil || !reflect.DeepEqual(back, after) {
		t.Fatalf("round trip: %v", err)
	}
	if err := s.ValidateRecord(back); err != nil || !s.Unlocked(back) {
		t.Fatalf("restored record: %v", err)
	}
}

func TestRecordValidation(t *testing.T) {
	s, _ := load(t)
	ok := villager("Fern")
	ok.Millrace = &Progress{"active", map[string]int{"thread": 1, "den": 1}}
	if err := s.ValidateRecord(ok); err != nil {
		t.Fatal(err)
	}
	for name, p := range map[string]*Progress{
		"skips the thread": {"active", map[string]int{"den": 1}},
		"counts twice":     {"active", map[string]int{"thread": 2}},
		"early complete":   {"complete", map[string]int{"thread": 1}},
		"bad status":       {"done", map[string]int{"thread": 1}},
		"unknown count":    {"active", map[string]int{"thread": 1, "luck": 1}},
	} {
		c := villager("Fern")
		c.Millrace = p
		if err := s.ValidateRecord(c); err == nil {
			t.Errorf("%s accepted", name)
		}
	}
	early := villager("Fern")
	early.ColoursDone = false
	early.Millrace = &Progress{"active", map[string]int{}}
	if err := s.ValidateRecord(early); err == nil {
		t.Error("accepted without the prerequisite")
	}
}

// Iven's lines follow progress. Her thread comes off for good at the end.
func TestIvenRemembers(t *testing.T) {
	s, _ := load(t)
	e := &Encounter{}
	c := villager("Fern")
	seen := map[string]bool{}
	expect := func(stage string, pool []string) {
		t.Helper()
		if s.Stage(c) != stage {
			t.Fatalf("stage %q, want %q", s.Stage(c), stage)
		}
		line := s.IvenLine(c, noon, 0)
		if !contains2(pool, line) || seen[line] {
			t.Fatalf("%s line %q", stage, line)
		}
		seen[line] = true
		if !s.ThreadOnFinger(c) {
			t.Fatalf("thread gone at %s", stage)
		}
	}
	expect("available", s.Iven.Available)
	c = walk(s, accepted(t, s, c), den, noon)
	expect("thread", s.Iven.Thread)
	c, _ = s.Catch(c, "perch")
	expect("den", s.Iven.Den)
	c = win(t, s, c, e, 0)
	expect("racehob", s.Iven.Racehob)
	c, _ = s.Claim(c)
	if s.ThreadOnFinger(c) {
		t.Fatal("the thread stayed on her finger")
	}
	days := map[string]bool{}
	for day := range len(s.Iven.Complete) {
		days[s.IvenLine(c, noon, day)] = true
	}
	if len(days) != len(s.Iven.Complete) {
		t.Fatalf("rotation covered %d lines", len(days))
	}
	if !contains2(s.Iven.CompleteNight, s.IvenLine(c, 1300, 0)) {
		t.Fatal("no night line")
	}
	other := villager("Pip")
	if !s.ThreadOnFinger(other) || s.IvenLine(other, noon, 0) != s.Iven.Available[0] {
		t.Fatal("another character saw Fern's ending")
	}
}

func contains2(pool []string, s string) bool {
	for _, p := range pool {
		if p == s {
			return true
		}
	}
	return false
}

func TestNightWindowWrapsMidnight(t *testing.T) {
	s, _ := load(t)
	for minute, want := range map[int]bool{1259: false, 1260: true, 1439: true, 0: true, 299: true, 300: false, 720: false} {
		if s.IsNight(minute) != want {
			t.Errorf("minute %d night=%v", minute, !want)
		}
	}
	// One game day is 24 real minutes, so the longest wait for night is
	// 16 real minutes. The perch route avoids it entirely.
	if wait := (s.Night.From - s.Night.To + 1440) % 1440; wait != 960 {
		t.Errorf("longest daytime is %d game minutes", wait)
	}
}
