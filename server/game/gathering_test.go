package game

import (
	"errors"
	"testing"
	"time"
)

func TestGatherOnlyMatchingLevelChangesDuration(t *testing.T) {
	for _, r := range append(resources, activities...) {
		t.Run(r.ID, func(t *testing.T) {
			base := r.work(XP{})
			if base.Steps < 10 || base.Steps > 22 || base.Item == "" || base.Name == "" {
				t.Fatal(base)
			}
			c := Character{Equipped: "badge"}
			for _, s := range tracks {
				if s.ID != base.Skill {
					*c.XP.counter(s.ID) = threshold(LevelCap)
				}
			}
			if r.work(c.XP) != base || workshop.HarvestBonus != 0 {
				t.Fatal("unrelated speed bonus")
			}
			previous := base.Steps
			for level := 1; level <= LevelCap; level++ {
				*c.XP.counter(base.Skill) = threshold(level)
				info := r.work(c.XP)
				if (info.eligible(c) == nil) != (level >= base.Level) {
					t.Fatal("gate", level, info)
				}
				if info.Steps > previous || info.Steps < base.Steps/2 || level == 2 && info.Steps != base.Steps-1 {
					t.Fatal("duration", level, info)
				}
				previous = info.Steps
			}
			if previous != base.Steps/2 {
				t.Fatal("minimum duration", previous)
			}
		})
	}
}

func TestGatherTierProgressAndCancel(t *testing.T) {
	for _, tc := range []struct {
		kind, id, item, skill string
		level, ticks, xp      int
	}{
		{"gather", "t4", "willow", "woodcutting", 2, 15, 25}, {"gather", "r4", "tin", "mining", 2, 17, 25},
		{"fish", "pool2", "perch", "fishing", 2, 19, 25}, {"forage", "herbs2", "sage", "foraging", 2, 13, 25},
		{"gather", "t5", "rowan", "woodcutting", 3, 17, 45}, {"gather", "r5", "sunstone", "mining", 3, 19, 45},
		{"fish", "pool3", "dace", "fishing", 3, 19, 45}, {"forage", "herbs3", "heather", "foraging", 3, 15, 45},
		{"gather", "t6", "yew", "woodcutting", 4, 19, 70}, {"gather", "r6", "shale", "mining", 4, 21, 70},
		{"fish", "pool4", "eel", "fishing", 4, 21, 70}, {"forage", "herbs4", "myrtle", "foraging", 4, 17, 70},
	} {
		t.Run(tc.id, func(t *testing.T) {
			w := memory(t)
			k := enter(t, w, "Fern")
			observer := enter(t, w, "Milo")
			r, _ := resource(tc.id)
			c := w.save.Slots[k]
			c.Equipped = "badge"
			if tc.level == 4 {
				*c.XP.counter(tc.skill) = threshold(LevelCap)
				w.save.Slots[k] = c
				if !errors.Is(w.Order(k, Command{Type: tc.kind, ID: tc.id}, epoch), errLowmereLocked) {
					t.Fatal("gathering bypassed the southern pass")
				}
			}
			c.Quests = lowmereJournal(tc.level == 3, tc.level == 4)
			*c.XP.counter(tc.skill) = threshold(tc.level) - 1
			w.save.Slots[k] = c
			reject(t, w, k, tc.kind, tc.id)
			if w.active[k].action() != "idle" {
				t.Fatal("locked resource caused movement")
			}
			*c.XP.counter(tc.skill) = threshold(tc.level)
			w.save.Slots[k] = c
			issue(t, w, k, tc.kind, tc.id)
			if p := w.Snapshot(observer, epoch).Players[0]; p.Action != "walk" || p.Gather != nil {
				t.Fatal(p)
			}
			steps(t, w, len(w.active[k].path))
			for tick := 0; tick < tc.ticks; tick++ {
				if tick == 2 {
					issue(t, w, k, tc.kind, tc.id)
				}
				p := w.Snapshot(observer, epoch).Players[0]
				if !p.Tile.adjacent(r.Tile) || p.Action != "gather" || p.HarvestID != "" || p.Gather == nil || *p.Gather != (GatherProgress{tc.id, tc.skill, tick, tc.ticks}) {
					t.Fatal(tick, p, p.Gather)
				}
				if w.save.Slots[k].Inventory != (Inventory{}) {
					t.Fatal("early reward")
				}
				if tick+1 < tc.ticks {
					steps(t, w, 1)
				}
			}
			issue(t, w, k, "stop", "")
			steps(t, w, 1)
			if p := w.Snapshot(k, epoch).Players[0]; p.Gather != nil || p.HarvestID != "" || w.save.Slots[k].XP != c.XP || len(w.save.ReadyAt) != 0 {
				t.Fatal("interruption leaked progress")
			}
			issue(t, w, k, tc.kind, tc.id)
			steps(t, w, tc.ticks-1)
			w.commit = func(Save) error { return errors.New("offline") }
			if _, err := w.Advance(epoch); !errors.Is(err, ErrStorage) {
				t.Fatal(err)
			}
			if w.Snapshot(observer, epoch).Players[0].HarvestID != "" || w.save.Slots[k].Inventory != (Inventory{}) || w.save.Slots[k].XP != c.XP || len(w.save.ReadyAt) != 0 {
				t.Fatal("failed write rewarded work")
			}
			w.commit = func(s Save) error { return s.Validate() }
			issue(t, w, k, tc.kind, tc.id)
			steps(t, w, tc.ticks)
			result := w.Snapshot(k, epoch)
			if result.Players[0].HarvestID != tc.id || w.Snapshot(observer, epoch).Players[0].HarvestID != tc.id {
				t.Fatal("missing shared harvest")
			}
			if *result.Inventory.stack(tc.item) != 1 || *result.XP.counter(tc.skill) != threshold(tc.level)+tc.xp || result.Players[0].Gather != nil || w.save.Slots[observer].Inventory != (Inventory{}) {
				t.Fatal(result.Inventory, result.XP)
			}
			c = w.save.Slots[k]
			*c.Inventory.stack(tc.item) = MaxStack
			w.save.Slots[k] = c
			steps(t, w, 40)
			reject(t, w, k, tc.kind, tc.id)
		})
	}
}

func TestGatherOnlyWinnerFinishes(t *testing.T) {
	for _, stop := range []bool{false, true} {
		w := memory(t)
		a, b := enter(t, w, "Fern"), enter(t, w, "Pip")
		for _, key := range []string{a, b} {
			c := w.save.Slots[key]
			c.Tile = Tile{7, 8}
			w.save.Slots[key] = c
			issue(t, w, key, "gather", "t1")
		}
		steps(t, w, 11)
		if stop {
			issue(t, w, a, "stop", "")
		}
		steps(t, w, 1)
		winner := a
		if w.save.Slots[b].Inventory.Wood == 1 {
			winner = b
		}
		if stop && winner != b {
			t.Fatal("canceled worker won")
		}
		frames := 0
		w.Broadcast(epoch, func(k string, s State) {
			frames++
			if s.Nodes[0].Ready || (s.Inventory.Wood == 1) != (k == winner) || (s.XP.Woodcutting == HarvestXP) != (k == winner) {
				t.Fatal("contested reward", k, s.Inventory.Wood)
			}
			for _, p := range s.Players {
				want := ""
				if p.Name == w.save.Slots[winner].Name {
					want = "t1"
				}
				if p.HarvestID != want || p.Gather != nil {
					t.Fatal("wrong finisher", k, p.Name, p.HarvestID)
				}
			}
		})
		if frames != 2 {
			t.Fatal("missing spectator")
		}
		if stop {
			name := w.save.Slots[winner].Name
			w.Leave(winner)
			enter(t, w, name)
		} else {
			steps(t, w, 1)
		}
		for _, p := range w.Snapshot(a, epoch).Players {
			if p.HarvestID != "" {
				t.Fatal("stale completion")
			}
		}
	}
}

func TestGatherSnapshotIsPersonalAndDurationFixed(t *testing.T) {
	w := memory(t)
	fern := bellBuilder(t, w, "Fern")
	milo := enter(t, w, "Milo")
	for _, part := range parts {
		w.save.Contributors[part.ID] = fern
	}
	c := w.save.Slots[fern]
	c.Tile = Tile{7, 8}
	c.Equipped = "badge"
	c.XP.Woodcutting = 10
	c.Quests = Journal{"frame": {"active", map[string]int{"tree": 1, "rock": 1}}}
	w.save.Slots[fern] = c
	issue(t, w, fern, "gather", "t1")
	steps(t, w, 2)
	issue(t, w, fern, "complete", "frame")
	fs, ms := w.Snapshot(fern, epoch), w.Snapshot(milo, epoch)
	if fs.Nodes[0].Steps != 11 || ms.Nodes[0].Steps != 12 || fs.Activities[0].Steps != 16 || fs.Players[0].Gather.Steps != 12 || ms.Players[0].Gather.Steps != 12 {
		t.Fatal("personal duration or in-flight work changed")
	}
	steps(t, w, 9)
	if w.save.Slots[fern].Inventory.Wood != 0 {
		t.Fatal("early finish")
	}
	steps(t, w, 1)
	if w.save.Slots[fern].Inventory.Wood != 1 || w.save.Slots[fern].XP.Woodcutting != 30 {
		t.Fatal("missing award")
	}
}

func TestVisibleProductionIDs(t *testing.T) {
	for _, id := range []string{"badge", "inlay", "stew", "flax", "cloth", "board", "rivets", "plate", "skiff", "chart", "bellwork", "contribute"} {
		w, k := provision(t)
		c := w.save.Slots[k]
		c.Inventory = Inventory{Wood: 1, Ore: 1, Fish: 1, Herbs: 1, Inlay: 1, Board: 1, Rivets: 1, Cloth: 1, Flax: 1, Skiff: 1, Stew: 1, Chart: 1, Plate: 1}
		w.save.Slots[k] = c
		kind, target := "craft", id
		if id == "contribute" {
			kind, target = "contribute", "board"
		}
		issue(t, w, k, kind, target)
		if len(w.active[k].path) > 0 && w.Snapshot(k, epoch).Players[0].CraftID != "" {
			t.Fatal("work shown during walk")
		}
		steps(t, w, len(w.active[k].path))
		p := w.Snapshot(k, epoch).Players[0]
		if p.Action != "craft" || p.CraftID != id || p.Gather != nil {
			t.Fatal(p)
		}
		issue(t, w, k, "stop", "")
		if w.Snapshot(k, time.Now()).Players[0].CraftID != "" {
			t.Fatal("stale order")
		}
	}
}
