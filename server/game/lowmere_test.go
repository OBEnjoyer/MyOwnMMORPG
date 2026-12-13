package game

import (
	"errors"
	"slices"
	"testing"
)

func lowmereJournal(star, south bool) Journal {
	j := reachedRidge()
	if star {
		j["lantern"] = Progress{"complete", map[string]int{"cloth": 1, "rowan": 1, "glimmer": 1}}
	}
	if south {
		j["soundings"] = Progress{"complete", map[string]int{"skiff": 1, "stew": 1, "chart": 1, "mire": 1}}
	}
	return j
}

func TestLowmereReachability(t *testing.T) {
	// Compare what a walking client can reach from the spawn using
	// only physical terrain with the server's private route policy.
	for _, star := range []bool{false, true} {
		for _, south := range []bool{false, true} {
			j := lowmereJournal(star, south)
			if err := j.validate(); err != nil {
				t.Fatal(err)
			}
			blocked := j.blocked()
			if len(Scenery()) != 60 || slices.Contains(blocked, lowmereDoor) == south || slices.Contains(blocked, starwellDoor) == star {
				t.Fatal("gate manifest", star, south)
			}
			seen := map[Tile]bool{{10, 8}: true}
			queue := []Tile{{10, 8}}
			for len(queue) > 0 {
				for _, p := range queue[0].neighbors() {
					if !seen[p] && p.open() && !slices.Contains(blocked, p) {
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
					if (y >= 18 || p == lowmereDoor) && seen[p] {
						count++
					}
					if y == 17 && seen[p] != (south && x == 10) {
						t.Fatal("scarp breach", p)
					}
					occupied := p == (Tile{5, 20}) || p == (Tile{26, 20}) || p == (Tile{6, 26})
					if y >= 18 && seen[p] != (south && !occupied && (x != 15 || y == 23)) {
						t.Fatal("river or reachable bank", p)
					}
					if y >= 18 && p.region() != "lowmere" {
						t.Fatal("region", p)
					}
					if seen[p] != j.walkable(p) {
						t.Fatal("preview and server disagree", p, star, south)
					}
				}
			}
			if (south && count != 351) || (!south && count != 0) {
				t.Fatal("wrong number of new walkable tiles", count)
			}
			if south {
				path, ok := routeVia(Tile{10, 16}, func(p Tile) bool { return p == (Tile{28, 23}) }, j.walkable)
				if !ok || !slices.Contains(path, lowmereDoor) || !slices.Contains(path, Tile{15, 23}) || len(path) != 25 {
					t.Fatal("south road", path)
				}
			}
		}
	}
}

func TestLowmereRunUnlockRollbackAndRestore(t *testing.T) {
	w := memory(t)
	k, other := enter(t, w, "Fern"), enter(t, w, "Pip")
	c := w.save.Slots[k]
	c.Tile = Tile{10, 15}
	c.Quests = lowmereJournal(false, true)
	p := c.Quests["soundings"]
	p.Status = "active"
	c.Quests["soundings"] = p
	w.save.Slots[k] = c
	step := Command{Type: "step", Tile: Tile{0, 1}}
	if err := w.Order(k, Command{Type: "run", Enabled: true}, epoch); err != nil {
		t.Fatal(err)
	}
	if err := w.Order(k, step, epoch); err != nil {
		t.Fatal(err)
	}
	steps(t, w, 1)
	if w.save.Slots[k].Tile != (Tile{10, 16}) || w.Order(k, step, epoch) == nil {
		t.Fatal("ran through locked gate")
	}
	for _, dest := range []Tile{lowmereDoor, {10, 18}, {15, 23}, {32, 28}} {
		if !errors.Is(w.Order(k, Command{Type: "move", Tile: dest}, epoch), errLowmereLocked) {
			t.Fatal("target beyond closed door", dest)
		}
	}
	commit := w.commit
	w.commit = func(Save) error { return errors.New("disk full") }
	reject(t, w, k, "complete", "soundings")
	if w.Snapshot(k, epoch).Map.SouthGate.Open || w.Order(k, step, epoch) == nil {
		t.Fatal("unlock leaked on failed claim")
	}
	w.commit = commit
	issue(t, w, k, "complete", "soundings")
	s, peer := w.Snapshot(k, epoch), w.Snapshot(other, epoch)
	if !s.Map.SouthGate.Open || s.Map.Gate.Open || peer.Map.SouthGate.Open || peer.Map.Gate.Open || len(s.Blocked) != 61 || len(peer.Blocked) != 62 {
		t.Fatal("personal unlocks")
	}
	s.Blocked[0].X = -1
	if w.Snapshot(k, epoch).Blocked[0].X < 0 {
		t.Fatal("snapshot alias")
	}
	if w.Order(k, step, epoch) != nil {
		t.Fatal("gate remained closed")
	}
	steps(t, w, 1)
	if w.save.Slots[k].Tile != (Tile{10, 18}) || w.Snapshot(k, epoch).Map.Region != "lowmere" {
		t.Fatal("south passage")
	}
	if err := w.Order(k, Command{Type: "move", Tile: Tile{32, 28}}, epoch); err != nil {
		t.Fatal(err)
	}
	steps(t, w, 22)
	w.Leave(k)
	restored, err := New(w.save, commit)
	if err != nil {
		t.Fatal(err)
	}
	enter(t, restored, "Fern")
	if back := restored.Snapshot(k, epoch); back.Map.Region != "lowmere" || back.Players[0].Tile != (Tile{32, 28}) || back.XP != s.XP || back.Players[0].Running {
		t.Fatal("return to basin")
	}
	if err := restored.Order(k, Command{Type: "move", Tile: Tile{10, 8}}, epoch); err != nil {
		t.Fatal(err)
	}
	if path := restored.active[k].path; !slices.Contains(path, Tile{15, 23}) || !slices.Contains(path, lowmereDoor) {
		t.Fatal("lost return path")
	}
	steps(t, restored, 52)
	if restored.save.Slots[k].Tile != (Tile{10, 8}) {
		t.Fatal("return to village")
	}
}

func TestLowmereRejectsPrematureLocations(t *testing.T) {
	for _, p := range []Tile{lowmereDoor, {10, 18}, {15, 23}, {32, 28}} {
		s := NewSave()
		s.Slots["fern"] = Character{Name: "Fern", Tile: p}
		if s.Validate() == nil {
			t.Fatal("locked save", p)
		}
		s.Version = 19
		s.Slots["fern"] = Character{Name: "Fern", Tile: p, Quests: lowmereJournal(true, true)}
		if s.MigrateOccupancy() == nil {
			t.Fatal("pre-expansion save", p)
		}
	}
}
