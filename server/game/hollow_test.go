package game

import (
	"errors"
	"reflect"
	"slices"
	"testing"
)

func hollowJournal(star bool) Journal {
	j := lowmereJournal(star, true)
	j["coldlight"] = Progress{"complete", map[string]int{"yew": 1, "myrtle": 1, "eel": 1, "shale": 1}}
	return j
}

func TestHollowEveryGateCombination(t *testing.T) {
	for _, star := range []bool{false, true} {
		for stage, j := range []Journal{lowmereJournal(star, false), lowmereJournal(star, true), hollowJournal(star)} {
			if err := j.validate(); err != nil {
				t.Fatal(err)
			}
			blocks := j.blocked()
			if len(Scenery()) != 207 || slices.Contains(blocks, hollowDoor) == (stage == 2) {
				t.Fatal("manifest", stage)
			}
			for i, p := range blocks {
				if !p.InBounds() || i > 0 && (blocks[i-1].Y > p.Y || blocks[i-1].Y == p.Y && blocks[i-1].X >= p.X) {
					t.Fatal("unordered", i, p)
				}
			}
			queue := []Tile{{10, 8}}
			seen := map[Tile]bool{queue[0]: true}
			for len(queue) > 0 {
				for _, p := range queue[0].neighbors() {
					if !seen[p] && p.open() && !slices.Contains(blocks, p) {
						seen[p] = true
						queue = append(queue, p)
					}
				}
				queue = queue[1:]
			}
			count := 0
			for y := range Height {
				for x := range Width {
					p := Tile{x, y}
					if seen[p] != j.walkable(p) {
						t.Fatal("preview disagrees with access", p, stage, star)
					}
					if x < ValleyWidth || y < 17 {
						continue
					}
					if p.InBounds() != (x <= 42 && y >= 19 && y <= 27) {
						t.Fatal("outside chamber", p)
					}
					if !seen[p] {
						continue
					}
					count++
					if p == hollowDoor && p.region() != "lowmere" || p != hollowDoor && p.region() != "hollow" {
						t.Fatal("region", p)
					}
				}
			}
			if stage == 2 && count != 71 || stage != 2 && count != 0 {
				t.Fatal("chamber reachability", count)
			}
		}
	}
}

func TestHollowRefusesEarlyProgress(t *testing.T) {
	for _, c := range []Character{
		{Tile: hollowDoor}, {Tile: Tile{42, 27}},
		{Inventory: Inventory{Chitin: 1}}, {Inventory: Inventory{StarOpal: 1}},
		{Bank: Bank{Revision: 1, Items: Inventory{Chitin: 1}}},
		{Bank: Bank{Revision: 1, Items: Inventory{StarOpal: 1}}},
	} {
		c.Name = "Fern"
		c.Quests = hollowJournal(false)
		s := NewSave()
		s.Slots["fern"] = c
		if err := s.Validate(); err != nil {
			t.Fatal("invalid current record", err)
		}
		s.Version = 21
		if s.MigrateOccupancy() == nil {
			t.Fatal("accepted cave progress in format 21", c)
		}
	}
	s := NewSave()
	s.Version = 21
	s.MonsterReadyAt["weaver"] = 1
	if s.MigrateOccupancy() == nil {
		t.Fatal("early timer")
	}
}

func TestHollowEntranceClaimAndRestart(t *testing.T) {
	w := memory(t)
	k := enter(t, w, "Fern")
	pip := enter(t, w, "Pip")
	c := w.save.Slots[k]
	c.Tile = Tile{31, 23}
	c.Quests = hollowJournal(false)
	p := c.Quests["coldlight"]
	p.Status = "active"
	c.Quests["coldlight"] = p
	w.save.Slots[k] = c
	step := Command{Type: "step", Tile: Tile{1, 0}}
	if err := w.Order(k, Command{Type: "run", Enabled: true}, epoch); err != nil {
		t.Fatal(err)
	}
	if err := w.Order(k, step, epoch); err != nil {
		t.Fatal(err)
	}
	steps(t, w, 1)
	if w.save.Slots[k].Tile != (Tile{32, 23}) || w.Order(k, step, epoch) == nil {
		t.Fatal("ran past sealed entrance")
	}
	for _, cmd := range []Command{{Type: "move", Tile: hollowDoor}, {Type: "move", Tile: Tile{42, 27}}, {Type: "engage", ID: "weaver"}} {
		if !errors.Is(w.Order(k, cmd, epoch), errHollowLocked) {
			t.Fatal("access", cmd)
		}
	}
	before := w.Snapshot(k, epoch)
	if before.Map.HollowGate.Open || before.Map.HollowGate.Quest != "coldlight" || !before.Monsters[3].Locked {
		t.Fatal("gate metadata")
	}
	real := w.commit
	w.commit = func(Save) error { return errors.New("storage") }
	reject(t, w, k, "complete", "coldlight")
	if w.Snapshot(k, epoch).Map.HollowGate.Open || w.Order(k, step, epoch) == nil {
		t.Fatal("unsaved gate")
	}
	w.commit = real
	issue(t, w, k, "complete", "coldlight")
	if err := w.Order(k, step, epoch); err != nil {
		t.Fatal(err)
	}
	steps(t, w, 1)
	s := w.Snapshot(k, epoch)
	if s.Players[0].Tile != (Tile{34, 23}) || s.Map.Region != "hollow" || !s.Map.HollowGate.Open || s.Monsters[3].Locked || !w.Snapshot(pip, epoch).Monsters[3].Locked {
		t.Fatal("wrong access")
	}
	w.Leave(k)
	back, err := New(w.save, real)
	if err != nil {
		t.Fatal(err)
	}
	enter(t, back, "Fern")
	reject(t, back, k, "complete", "coldlight")
	got := back.Snapshot(k, epoch)
	if s.XP != got.XP || got.Players[0].Tile != s.Players[0].Tile || got.Players[0].Running {
		t.Fatal("restore")
	}
	if err := back.Order(k, Command{Type: "move", Tile: Tile{10, 8}}, epoch); err != nil {
		t.Fatal(err)
	}
	path := back.active[k].path
	for _, p := range []Tile{hollowDoor, {15, 23}, lowmereDoor} {
		if !slices.Contains(path, p) {
			t.Fatal("missing return crossing", p)
		}
	}
}

func newWeaver(t *testing.T) (*World, string, string) {
	t.Helper()
	w := memory(t)
	k := enter(t, w, "Fern")
	p := enter(t, w, "Pip")
	c := w.save.Slots[k]
	c.Quests = hollowJournal(false)
	w.save.Slots[k] = c
	engage(t, w, k, "weaver")
	return w, k, p
}

func TestCairnweaverCounterAndMiss(t *testing.T) {
	w, k, p := newWeaver(t)
	for i, beat := range []struct {
		name  string
		steps int
	}{{"toll", 12}, {"echo", 7}, {"aftertone", 6}, {"toll", 12}} {
		m := w.Snapshot(k, epoch).Monsters[3]
		peer := w.Snapshot(p, epoch).Monsters[3]
		if m.Rhythm != beat.name || m.PulseSteps != beat.steps || m.PulseIn != beat.steps || m.WardChain != i || !peer.Locked || peer.WardChain != i || peer.Rhythm != m.Rhythm || peer.Opponent != "Fern" {
			t.Fatal("bad beat", i, m, peer)
		}
		if i == 3 {
			break
		}
		reject(t, w, k, "technique", "ward")
		steps(t, w, beat.steps-1)
		issue(t, w, k, "technique", "ward")
		steps(t, w, 1)
	}
	steps(t, w, 1)
	issue(t, w, k, "technique", "quick")
	steps(t, w, 1)
	m := w.Snapshot(k, epoch).Monsters[3]
	if m.WardChain != 0 || m.HP != 52 || m.PlayerHP != 12 {
		t.Fatal("counter", m)
	}
	steps(t, w, 2)
	issue(t, w, k, "technique", "quick")
	steps(t, w, 1)
	m = w.Snapshot(k, epoch).Monsters[3]
	if m.HP != 50 {
		t.Fatal("counter repeated", m)
	}
	steps(t, w, m.PulseIn-1)
	issue(t, w, k, "technique", "ward")
	steps(t, w, 1)
	if w.Snapshot(k, epoch).Monsters[3].WardChain != 1 {
		t.Fatal("ward")
	}
	steps(t, w, 7)
	if m := w.Snapshot(k, epoch).Monsters[3]; m.PlayerHP != 4 || m.WardChain != 0 {
		t.Fatal("unblocked echo", m)
	}
	steps(t, w, 6)
	if c := w.save.Slots[k]; c.Tile != (Tile{10, 8}) || c.XP != (XP{}) || c.Inventory != (Inventory{}) || w.fighter("weaver") != "" {
		t.Fatal("defeat", c)
	}
}

func TestCairnweaverVictoryAndFailure(t *testing.T) {
	for _, fail := range []bool{false, true} {
		w, k, p := newWeaver(t)
		before := w.save.Slots[k]
		w.roll = func(n int) int {
			if n != 625 {
				t.Fatal("roll", n)
			}
			return 0
		}
		if fail {
			w.commit = func(Save) error { return errors.New("disk full") }
		}
		ticks := 0
		for ; ticks < 160 && w.fighter("weaver") == k; ticks++ {
			m := w.Snapshot(k, epoch).Monsters[3]
			if m.Recovery == 0 {
				move := "quick"
				if m.PulseIn <= m.GuardSteps && !m.Guarding {
					move = "ward"
				}
				issue(t, w, k, "technique", move)
			}
			_, err := w.Advance(epoch)
			if err != nil && (!fail || !errors.Is(err, ErrStorage)) {
				t.Fatal(err)
			}
		}
		if w.fighter("weaver") != "" {
			t.Fatal("timed out")
		}
		c := w.save.Slots[k]
		if fail {
			if !reflect.DeepEqual(c, before) || w.save.MonsterReadyAt["weaver"] != 0 {
				t.Fatal("failed write")
			}
			continue
		}
		t.Log("unarmed victory in ticks", ticks)
		if c.Inventory != (Inventory{Chitin: 1, StarOpal: 1}) || c.XP != (XP{Attack: 65, Defence: 65}) || w.save.MonsterReadyAt["weaver"] <= epoch.UnixMilli() || w.save.Slots[p].XP != (XP{}) {
			t.Fatal("victory", c)
		}
	}
}

// Decide from public snapshots. Each chosen input arrives one or two
// ticks later. Waiting for a warning instead of spending recovery too
// close to the pulse should keep this possible even without equipment.
func TestCairnweaverDelayedDecisions(t *testing.T) {
	for _, delay := range []int{1, 2} {
		last := 0
		for _, gear := range []bool{false, true} {
			w := memory(t)
			w.roll = func(n int) int { return n - 1 }
			k := enter(t, w, "Fern")
			c := w.save.Slots[k]
			c.Quests = hollowJournal(false)
			if gear {
				c.Gloves = "kiln_gloves"
			}
			w.save.Slots[k] = c
			engage(t, w, k, "weaver")
			ticks, wards, counters := 0, 0, 0
			for ticks < 300 && w.fighter("weaver") == k {
				m := w.Snapshot(k, epoch).Monsters[3]
				if m.Recovery > 0 || !m.Guarding && m.PulseIn > m.GuardSteps && m.PulseIn <= 2*delay+3 {
					steps(t, w, 1)
					ticks++
					continue
				}
				move := "quick"
				if !m.Guarding && m.PulseIn <= m.GuardSteps {
					move = "ward"
					wards++
				}
				steps(t, w, delay)
				if move == "quick" && w.Snapshot(k, epoch).Monsters[3].WardChain == 3 {
					counters++
				}
				issue(t, w, k, "technique", move)
				steps(t, w, 1)
				ticks += delay + 1
			}
			if w.save.Slots[k].Inventory.Chitin != 1 || counters < 1 || gear && ticks >= last {
				t.Fatal("no victory, counter or gear benefit", delay, gear, ticks, wards, counters)
			}
			last = ticks
			t.Logf("delay %d ticks, gloves %v, won in %d ticks with %d wards and %d counters", delay, gear, ticks, wards, counters)
		}
	}
}
