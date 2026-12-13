package game

import (
	"errors"
	"reflect"
	"testing"
	"time"
)

func millraceStart(t *testing.T, w *World) string {
	t.Helper()
	k := measureStart(t, w)
	reject(t, w, k, "accept", "millrace")
	for _, action := range [][2]string{
		{"accept", "survey"}, {"forage", "herbs"}, {"fish", "pool"}, {"complete", "survey"},
		{"accept", "colours"}, {"forage", "herbs2"}, {"craft", "flax"}, {"forage", "herbs"}, {"craft", "flax"}, {"craft", "cloth"}, {"complete", "colours"},
		{"accept", "millrace"},
	} {
		issue(t, w, k, action[0], action[1])
		steps(t, w, 64)
	}
	if w.Snapshot(k, epoch).Quests[10].Status != "active" {
		t.Fatal("missing quest")
	}
	return k
}

func TestMillraceNight(t *testing.T) {
	for _, tc := range []struct {
		ms    int64
		found bool
	}{{0, true}, {299999, true}, {300000, false}, {1259999, false}, {1260000, true}, {1439999, true}, {1740000, false}} {
		w := memory(t)
		k := millraceStart(t, w)
		before := w.save.Slots[k]
		if err := w.Order(k, Command{Type: "move", Tile: Tile{14, 1}}, epoch); err != nil {
			t.Fatal(err)
		}
		steps(t, w, len(w.active[k].path)-1)
		pending := w.save.Slots[k]
		if len(pending.Quests["millrace"].Counts) != 0 {
			t.Fatal("credited before arriving")
		}
		commit := w.commit
		w.commit = func(Save) error { return errors.New("disk") }
		now := time.UnixMilli(tc.ms)
		if _, err := w.Advance(now); !errors.Is(err, ErrStorage) || !reflect.DeepEqual(w.save.Slots[k], pending) {
			t.Fatal("failed step", err)
		}
		w.commit = commit
		if err := w.Order(k, Command{Type: "move", Tile: Tile{14, 1}}, epoch); err != nil {
			t.Fatal(err)
		}
		if _, err := w.Advance(now); err != nil {
			t.Fatal(err)
		}
		c := w.save.Slots[k]
		counts := c.Quests["millrace"].Counts
		if counts["thread"] != 1 || (counts["den"] == 1) != tc.found || w.Snapshot(k, now).Monsters[4].Locked == tc.found || before.XP != c.XP {
			t.Fatal(tc, counts)
		}
	}
}

func TestMillraceFishingAndBattle(t *testing.T) {
	w := memory(t)
	k := millraceStart(t, w)
	pip := enter(t, w, "Pip")
	for player, want := range map[string]string{k: "millrace", pip: "colours"} {
		if m := w.Snapshot(player, epoch).Monsters[4]; !m.Locked || m.Requires != want {
			t.Fatal("wrong personal field guide step", player, m.Requires)
		}
	}
	w.roll = func(n int) int { return n - 1 }
	reject(t, w, k, "engage", "racehob")
	issue(t, w, k, "fish", "pool2")
	steps(t, w, 70)
	if len(w.save.Slots[k].Quests["millrace"].Counts) > 0 {
		t.Fatal("skipped thread")
	}
	// Arrive by daylight, then use the alternative route to discover the den.
	now := time.Unix(12*60, 0)
	if err := w.Order(k, Command{Type: "move", Tile: Tile{14, 1}}, now); err != nil {
		t.Fatal(err)
	}
	for range 30 {
		now = now.Add(Step)
		if _, err := w.Advance(now); err != nil {
			t.Fatal(err)
		}
	}
	reject(t, w, k, "engage", "racehob")
	issue(t, w, k, "fish", "pool2")
	steps(t, w, 50)
	reject(t, w, pip, "engage", "racehob")
	reject(t, w, k, "complete", "millrace")
	if w.Snapshot(k, epoch).Monsters[4].Locked || !w.Snapshot(pip, epoch).Monsters[4].Locked {
		t.Fatal("personal access")
	}
	w.Leave(k)
	enter(t, w, "Fern")
	engage(t, w, k, "racehob")
	before := w.save.Slots[k]
	rhythms := []string{"knock3", "knock2", "knock3", "knock1"}
	periods := []int{12, 9, 12, 6}
	for i, r := range rhythms {
		m := w.Snapshot(k, epoch).Monsters[4]
		if m.Rhythm != r || m.PulseIn != periods[i] || m.PulseSteps != periods[i] {
			t.Fatal(m)
		}
		steps(t, w, m.PulseIn-1)
		issue(t, w, k, "technique", "ward")
		steps(t, w, 1)
		if w.Snapshot(k, epoch).Monsters[4].PlayerHP != 12 {
			t.Fatal("late ward failed")
		}
	}
	for range 100 {
		m := w.Snapshot(k, epoch).Monsters[4]
		if m.Phase == "rest" {
			break
		}
		if m.Recovery == 0 {
			if m.PulseIn <= m.GuardSteps && !m.Guarding {
				issue(t, w, k, "technique", "ward")
			} else {
				issue(t, w, k, "technique", "quick")
			}
		}
		steps(t, w, 1)
	}
	won := w.save.Slots[k]
	if won.Inventory.Perch != before.Inventory.Perch+1 || won.XP.Attack != before.XP.Attack+20 || won.XP.Defence != before.XP.Defence+20 || won.Quests["millrace"].Counts["racehob"] != 1 {
		t.Fatal("victory", won.XP)
	}
	issue(t, w, k, "complete", "millrace")
	reject(t, w, k, "complete", "millrace")
	reject(t, w, k, "accept", "millrace")
	after := w.save.Slots[k]
	xp := won.XP
	xp.Fishing += 25
	xp.Defence += 35
	xp.Attack += 20
	if after.XP != xp || after.Inventory != won.Inventory || !w.Snapshot(pip, epoch).Monsters[4].Locked || w.Snapshot(k, epoch).Monsters[4].Locked {
		t.Fatal("wrong claim")
	}
	// A new session can hunt after rest. Even the best possible loot
	// roll must leave the one-time reward untouched.
	reopened, err := New(w.save, w.commit)
	if err != nil {
		t.Fatal(err)
	}
	k = enter(t, reopened, "Fern")
	rolls := 0
	reopened.roll = func(n int) int {
		if n != 10000 {
			t.Fatal("wrong Racehob roll", n)
		}
		rolls++
		return 0
	}
	start := time.UnixMilli(reopened.save.MonsterReadyAt["racehob"])
	order := Command{Type: "engage", ID: "racehob"}
	if reopened.Order(k, order, start.Add(-time.Millisecond)) == nil {
		t.Fatal("lost rest deadline")
	}
	if err := reopened.Order(k, order, start); err != nil {
		t.Fatal(err)
	}
	for turn := range 128 {
		when := start.Add(time.Duration(turn) * Step)
		m := reopened.Snapshot(k, when).Monsters[4]
		if m.Phase == "rest" {
			break
		}
		if m.Phase == "duel" && m.Recovery == 0 && !m.Guarding {
			move := "spark"
			if m.PulseIn <= m.GuardSteps {
				move = "ward"
			}
			if err := reopened.Order(k, Command{Type: "technique", ID: move}, when); err != nil {
				t.Fatal(err)
			}
		}
		if _, err := reopened.Advance(when); err != nil {
			t.Fatal(err)
		}
	}
	reject(t, reopened, k, "accept", "millrace")
	reject(t, reopened, k, "complete", "millrace")
	second := reopened.save.Slots[k]
	xp.Defence += 20
	xp.Magic += 20
	bag := after.Inventory
	bag.Perch++
	bag.Heartwood++
	if rolls != 1 || second.Inventory != bag || second.XP != xp || second.Quests["millrace"].Status != "complete" {
		t.Fatal("repeat encounter replayed the quest or lost the rare reward", second.XP, xp)
	}
}

func TestMillracePerchLastTick(t *testing.T) {
	for _, action := range []string{"cancel", "leave", "disk", "finish"} {
		t.Run(action, func(t *testing.T) {
			w := memory(t)
			k := millraceStart(t, w)
			now := time.Unix(12*60, 0)
			advance := func() {
				t.Helper()
				now = now.Add(Step)
				if _, err := w.Advance(now); err != nil {
					t.Fatal(err)
				}
			}
			if err := w.Order(k, Command{Type: "move", Tile: Tile{14, 1}}, now); err != nil {
				t.Fatal(err)
			}
			for range len(w.active[k].path) {
				advance()
			}
			if err := w.Order(k, Command{Type: "fish", ID: "pool2"}, now); err != nil {
				t.Fatal(err)
			}
			for range 64 {
				if p := w.active[k]; p.duration > 1 && p.elapsed+1 == p.duration {
					break
				}
				advance()
			}
			p := w.active[k]
			before := w.Snapshot(k, now)
			if p.target != "pool2" || p.elapsed+1 != p.duration || !before.Monsters[4].Locked || before.Quests[10].Objectives[0].Current != 1 {
				t.Fatal("missing final tick")
			}
			switch action {
			case "cancel":
				issue(t, w, k, "stop", "")
				advance()
			case "leave":
				w.Leave(k)
				advance()
				k = enter(t, w, "Fern")
			case "disk":
				w.commit = func(Save) error { return errors.New("disk") }
				if _, err := w.Advance(now.Add(Step)); !errors.Is(err, ErrStorage) {
					t.Fatal("missing commit failure")
				}
			case "finish":
				advance()
			}
			got := w.Snapshot(k, now)
			earned := action == "finish"
			if earned {
				before.Inventory.Perch++
				before.XP.Fishing += 25
			}
			if got.Inventory != before.Inventory || got.XP != before.XP || got.Monsters[4].Locked == earned || (got.Quests[10].Objectives[1].Current == 1) != earned {
				t.Fatal("discovery and award diverged")
			}
		})
	}
}

func TestMillraceIntegrity(t *testing.T) {
	w := memory(t)
	k := millraceStart(t, w)
	c := w.save.Slots[k]
	s := w.save
	s.Version = 28
	if s.MigrateOccupancy() == nil {
		t.Fatal("early quest")
	}
	old := NewSave()
	old.Version = 28
	old.MonsterReadyAt["racehob"] = 10
	if old.MigrateOccupancy() == nil {
		t.Fatal("early deadline")
	}
	for _, counts := range []map[string]int{{"den": 1}, {"racehob": 1}, {"thread": 1, "racehob": 1}} {
		c.Quests["millrace"] = Progress{Status: "active", Counts: counts}
		if c.Quests.validate() == nil {
			t.Fatal("skipped step", counts)
		}
	}
}
