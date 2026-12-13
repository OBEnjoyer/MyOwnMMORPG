package keeping

import (
	"encoding/json"
	"errors"
	"maps"
	"math/rand/v2"
	"testing"
)

var errDisk = errors.New("disk full")

var baseXP = map[string]int{"harmony": 55, "mining": 20}

// consistent checks every saved record: valid, and holding the story's
// rewards exactly when, and only when, the story is complete.
func consistent(t *testing.T, v *Village, names ...string) {
	t.Helper()
	for _, name := range names {
		c, ok := v.Saved(name)
		if !ok {
			continue
		}
		if err := v.Story.ValidateRecord(c.Keeping); err != nil {
			t.Fatalf("%s: %v %v", name, err, c.Keeping)
		}
		want := maps.Clone(baseXP)
		if c.stage() == "complete" {
			for skill, xp := range v.Story.Rewards {
				want[skill] += xp
			}
		}
		if !maps.Equal(c.XP, want) {
			t.Fatalf("%s at %q has %v, want %v", name, c.stage(), c.XP, want)
		}
	}
}

// steps lists every request of a full playthrough in the current weather.
func steps(v *Village) []func(Character) (Character, error) {
	s := v.Story
	move := func(to Tile) func(Character) (Character, error) {
		return func(c Character) (Character, error) { return s.Move(c, to, v.World), nil }
	}
	begin := func(kind string) func(Character) (Character, error) {
		return func(c Character) (Character, error) { return s.Start(c, kind, v.World) }
	}
	finish := func(c Character) (Character, error) {
		w := v.World
		if c.Work != nil {
			w.Tick = c.Work.Done
		}
		c, _, err := s.Finish(c, w)
		return c, err
	}
	pick := func(index int) func(Character) (Character, error) {
		return func(c Character) (Character, error) { c, _, err := s.Choose(c, index); return c, err }
	}
	talkTo := func(c Character) (Character, error) { c, _, _, err := s.Talk(c, v.World, 0); return c, err }
	search := []func(Character) (Character, error){}
	if v.World.Weather != "rain" {
		search = append(search, begin("search"), finish)
	}
	out := []func(Character) (Character, error){move(beside), move(corner)}
	out = append(out, search...)
	return append(out,
		begin("peel"), finish, begin("lift"), finish,
		move(bench), talkTo, pick(0), pick(0),
		move(beside), move(corner), begin("play"), finish,
		func(c Character) (Character, error) { return s.Claim(c) })
}

func join(t *testing.T, v *Village, names ...string) {
	t.Helper()
	for _, n := range names {
		if _, err := v.Join(n, baseXP); err != nil {
			t.Fatal(err)
		}
	}
}

// Two villagers stand on the same corner and send every request in the
// same tick. Each record advances on its own and pays once.
func TestTwoVillagersInTheSameTicks(t *testing.T) {
	s, _ := load(t)
	v := NewVillage(s)
	v.World = wet
	join(t, v, "Fern", "Pip")
	for i, step := range steps(v) {
		for _, name := range []string{"Fern", "Pip"} {
			if _, err := v.Do(name, step); err != nil {
				t.Fatalf("%s step %d: %v", name, i, err)
			}
		}
		consistent(t, v, "Fern", "Pip")
	}
	for _, name := range []string{"Fern", "Pip"} {
		if _, err := v.Do(name, s.Claim); !errors.Is(err, ErrComplete) {
			t.Fatalf("%s second claim: %v", name, err)
		}
		if c, _ := v.Saved(name); c.stage() != "complete" || c.Tile != corner {
			t.Fatalf("%s saved at %q on %v", name, c.stage(), c.Tile)
		}
	}
	consistent(t, v, "Fern", "Pip")
}

// One villager's work never touches another's record, even on the same tile.
func TestObserverKeepsTheirOwnCorner(t *testing.T) {
	s, _ := load(t)
	v := NewVillage(s)
	v.World = dry
	join(t, v, "Fern", "Pip")
	if _, err := v.Do("Pip", func(c Character) (Character, error) { return s.Move(c, beside, dry), nil }); err != nil {
		t.Fatal(err)
	}
	for _, step := range steps(v) {
		if _, err := v.Do("Fern", step); err != nil {
			t.Fatal(err)
		}
	}
	pip, _ := v.Saved("Pip")
	if pip.Keeping != nil || s.Hover(pip) != "Pale grass" || !maps.Equal(pip.XP, baseXP) {
		t.Fatalf("Pip changed: %v %v", pip.Keeping, pip.XP)
	}
}

func TestDisconnectDropsOnlyUnfinishedWork(t *testing.T) {
	s, _ := load(t)
	v := NewVillage(s)
	v.World = wet
	join(t, v, "Fern")
	all := steps(v)
	for _, step := range all[:5] { // up to starting the lift
		if _, err := v.Do("Fern", step); err != nil {
			t.Fatal(err)
		}
	}
	live := v.online["Fern"]
	if live.Work == nil || live.Work.Kind != "lift" {
		t.Fatalf("expected a lift in progress, got %v", live.Work)
	}
	v.Leave("Fern")
	if _, err := v.Do("Fern", s.Claim); !errors.Is(err, ErrOffline) {
		t.Fatalf("offline request: %v", err)
	}
	c, err := v.Join("Fern", nil)
	if err != nil || c.Work != nil || c.stage() != "turf" || c.Tile != corner {
		t.Fatalf("rejoined with %v at %q on %v: %v", c.Work, c.stage(), c.Tile, err)
	}
	if _, err := v.Do("Fern", all[5]); !errors.Is(err, ErrNoWork) {
		t.Fatalf("finish after reconnect: %v", err)
	}
	for _, step := range all[4:] {
		if _, err := v.Do("Fern", step); err != nil {
			t.Fatal(err)
		}
	}
	consistent(t, v, "Fern")
}

// Fail the commit at every durable request in turn. The failed request
// leaves both views unchanged; its retry succeeds; the reward lands once.
func TestFailedWriteAtEveryStep(t *testing.T) {
	s, _ := load(t)
	for _, weather := range []World{wet, dry} {
		probe := NewVillage(s)
		probe.World = weather
		n := len(steps(probe))
		for failAt := range n {
			v := NewVillage(s)
			v.World = weather
			join(t, v, "Fern")
			for i, step := range steps(v) {
				if i == failAt {
					savedBefore, _ := v.Saved("Fern")
					liveBefore := v.online["Fern"]
					v.Commit = func(map[string]Character) error { return errDisk }
					_, err := v.Do("Fern", step)
					v.Commit = nil
					savedAfter, _ := v.Saved("Fern")
					if err != nil && !errors.Is(err, errDisk) {
						t.Fatalf("%s step %d: %v", weather.Weather, i, err)
					}
					if errors.Is(err, errDisk) && (!sameDurable(savedBefore, savedAfter) || !sameDurable(liveBefore, v.online["Fern"]) || (liveBefore.Work == nil) != (v.online["Fern"].Work == nil)) {
						t.Fatalf("%s step %d: a failed write changed state", weather.Weather, i)
					}
					consistent(t, v, "Fern")
					if err == nil {
						continue
					}
				}
				if _, err := v.Do("Fern", step); err != nil {
					t.Fatalf("%s step %d after failure at %d: %v", weather.Weather, i, failAt, err)
				}
			}
			if c, _ := v.Saved("Fern"); c.stage() != "complete" {
				t.Fatalf("%s failure at %d ended at %q", weather.Weather, failAt, c.stage())
			}
			consistent(t, v, "Fern")
		}
	}
}

// Restoring a stopped backup rewinds the story and its reward together.
func TestRollbackRestoresAConsistentRecord(t *testing.T) {
	s, _ := load(t)
	v := NewVillage(s)
	v.World = wet
	join(t, v, "Fern", "Pip")
	all := steps(v)
	for _, step := range all[:len(all)-1] {
		if _, err := v.Do("Fern", step); err != nil {
			t.Fatal(err)
		}
	}
	beforeClaim := v.Backup()
	if _, err := v.Do("Fern", s.Claim); err != nil {
		t.Fatal(err)
	}
	afterClaim := v.Backup()
	consistent(t, v, "Fern")

	v.Restore(beforeClaim)
	if c, _ := v.Saved("Fern"); c.stage() != "called" || !maps.Equal(c.XP, baseXP) {
		t.Fatalf("rolled back to %q with %v", c.stage(), c.XP)
	}
	join(t, v, "Fern")
	if _, err := v.Do("Fern", s.Claim); err != nil {
		t.Fatal(err)
	}
	if _, err := v.Do("Fern", s.Claim); !errors.Is(err, ErrComplete) {
		t.Fatalf("second claim after rollback: %v", err)
	}
	consistent(t, v, "Fern", "Pip")

	v.Restore(afterClaim)
	join(t, v, "Fern")
	for _, step := range all {
		_, _ = v.Do("Fern", step)
	}
	consistent(t, v, "Fern", "Pip")
	if c, _ := v.Saved("Fern"); c.stage() != "complete" {
		t.Fatal(c.stage())
	}
}

// A save written before the story existed has no record. It loads as
// hidden, validates, and can still make the discovery.
func TestOlderSaveLoadsHidden(t *testing.T) {
	s, _ := load(t)
	var c Character
	if err := json.Unmarshal([]byte(`{"name":"Fern","tile":{"x":10,"y":8},"xp":{"harmony":55,"mining":20}}`), &c); err != nil {
		t.Fatal(err)
	}
	if c.Keeping != nil || s.ValidateRecord(c.Keeping) != nil || s.Hover(c) != "Pale grass" {
		t.Fatalf("old save loaded as %v", c.Keeping)
	}
	v := NewVillage(s)
	v.World = dry
	v.saved["Fern"] = c
	join(t, v, "Fern")
	for _, step := range steps(v) {
		if _, err := v.Do("Fern", step); err != nil {
			t.Fatal(err)
		}
	}
	consistent(t, v, "Fern")
	raw, _ := json.Marshal(durable(v.online["Fern"]))
	var back Character
	if err := json.Unmarshal(raw, &back); err != nil || !sameDurable(back, durable(v.online["Fern"])) {
		t.Fatalf("round trip: %v", err)
	}
}

// Thousands of random requests from three villagers with failing writes,
// weather changes, disconnects, restarts and restored backups. The saved
// records stay valid and nobody is ever paid twice.
func TestRandomSessionsStayConsistent(t *testing.T) {
	s, _ := load(t)
	names := []string{"Fern", "Pip", "Milo"}
	tiles := []Tile{corner, beside, bench, spawn, {1, 0}}
	weathers := []string{"clear", "cloudy", "rain", "mist"}
	claims := 0
	for seed := range uint64(20) {
		r := rand.New(rand.NewPCG(seed, 7))
		v := NewVillage(s)
		v.World = World{Weather: "clear"}
		var backup map[string]Character
		paid := map[string]int{}
		for range 1500 {
			v.World.Tick += r.IntN(4)
			if r.IntN(25) == 0 {
				v.World.Weather = weathers[r.IntN(len(weathers))]
				v.World.BellDone = r.IntN(2) == 0
			}
			fail := r.IntN(8) == 0
			v.Commit = func(map[string]Character) error {
				if fail {
					return errDisk
				}
				return nil
			}
			name := names[r.IntN(len(names))]
			switch r.IntN(14) {
			case 0:
				v.Leave(name)
			case 1:
				_, _ = v.Join(name, baseXP)
			case 2:
				if r.IntN(10) == 0 {
					v.Restart()
				}
			case 3:
				if r.IntN(20) == 0 {
					backup = v.Backup()
				} else if backup != nil && r.IntN(40) == 0 {
					v.Restore(backup)
					paid = map[string]int{}
					for n, c := range backup {
						if c.stage() == "complete" {
							paid[n] = 1
						}
					}
				}
			case 4, 5:
				to := tiles[r.IntN(len(tiles))]
				_, _ = v.Do(name, func(c Character) (Character, error) { return s.Move(c, to, v.World), nil })
			case 6:
				kinds := []string{"search", "peel", "lift", "play"}
				kind := kinds[r.IntN(len(kinds))]
				_, _ = v.Do(name, func(c Character) (Character, error) { return s.Start(c, kind, v.World) })
			case 7:
				_, _ = v.Do(name, func(c Character) (Character, error) { c, _, err := s.Finish(c, v.World); return c, err })
			case 8, 9:
				// A purposeful villager takes the next sensible step,
				// so the walk reaches every stage, the claim included.
				if c, ok := v.online[name]; ok && c.Work != nil {
					v.World.Tick = max(v.World.Tick, c.Work.Done)
				}
				if _, err := v.Do(name, nextStep(s, v.World)); err == nil && v.online[name].stage() == "complete" {
					if c, _ := v.Saved(name); c.stage() == "complete" && paid[name] == 0 {
						paid[name], claims = 1, claims+1
					}
				}
			case 10:
				day := r.IntN(9)
				_, _ = v.Do(name, func(c Character) (Character, error) { c, _, _, err := s.Talk(c, v.World, day); return c, err })
			case 11:
				i := r.IntN(3)
				_, _ = v.Do(name, func(c Character) (Character, error) { c, _, err := s.Choose(c, i); return c, err })
			case 12:
				_, _ = v.Do(name, func(c Character) (Character, error) { c, _, err := s.OpenJar(c); return c, err })
			case 13:
				if _, err := v.Do(name, s.Claim); err == nil {
					paid[name]++
					claims++
				}
			}
			v.Commit = nil
			consistent(t, v, names...)
			for n, times := range paid {
				if times > 1 {
					t.Fatalf("seed %d: %s claimed %d times", seed, n, times)
				}
			}
		}
	}
	if claims < 5 {
		t.Fatalf("only %d claims succeeded; the random walk is too weak to test payment", claims)
	}
	t.Logf("%d successful claims across all seeds", claims)
}

// nextStep is the request a purposeful player would send next.
func nextStep(s Story, w World) func(Character) (Character, error) {
	return func(c Character) (Character, error) {
		switch stage := c.stage(); stage {
		case "complete":
			return c, ErrComplete
		case "called":
			return s.Claim(c)
		case "uncovered":
			if !s.atWenna(c) {
				return s.Move(c, bench, w), nil
			}
			if c.Talking == "" {
				c, _, _, err := s.Talk(c, w, 0)
				return c, err
			}
			c, _, err := s.Choose(c, 0)
			return c, err
		default:
			if c.Tile != corner {
				return s.Move(c, corner, w), nil
			}
			if c.Work == nil {
				for kind, a := range s.Actions {
					if a.From == stage {
						return s.Start(c, kind, w)
					}
				}
				return c, ErrOrder // noticed only in rain needs no work
			}
			c, _, err := s.Finish(c, w)
			return c, err
		}
	}
}
