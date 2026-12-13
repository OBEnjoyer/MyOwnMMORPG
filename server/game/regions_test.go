package game

import (
	"errors"
	"reflect"
	"slices"
	"testing"
	"time"
)

func reachedRidge() Journal {
	return Journal{
		"frame":  {Status: "complete", Counts: map[string]int{"tree": 1, "rock": 1}},
		"survey": {Status: "complete", Counts: map[string]int{"fish": 1, "forage": 1}},
		"echo":   {Status: "complete", Counts: map[string]int{"duel": 1}},
	}
}

func TestBrackenOldBoundsAndCooldowns(t *testing.T) {
	s := NewSave()
	s.Version = 13
	for _, c := range []Character{
		{Tile: Tile{21, 8}},
		{Quests: Journal{"lantern": Progress{Status: "active", Counts: map[string]int{}}}},
		{Inventory: Inventory{Sunstone: 1}},
	} {
		s.Slots["fern"] = c
		if err := s.MigrateOccupancy(); err == nil {
			t.Fatal("accepted progress before expansion")
		}
	}
	delete(s.Slots, "fern")
	s.ReadyAt["r5"] = 1
	if s.MigrateOccupancy() == nil {
		t.Fatal("accepted eastern timer")
	}
}

func TestStarwellPathsAndPersonalGate(t *testing.T) {
	w := memory(t)
	k := enter(t, w, "Wren")
	c := w.save.Slots[k]
	c.Tile = Tile{29, 8}
	c.XP.Mining = threshold(3)
	c.Quests = reachedRidge()
	w.save.Slots[k] = c
	before := w.Snapshot(k, epoch)
	if before.Map.Width != 56 || before.Map.Height != 29 || before.Map.Region != "bracken" || before.Map.Gate.Open || len(before.Blocked) != 210 || !slices.Contains(before.Blocked, starwellDoor) {
		t.Fatal("locked view", before.Map)
	}
	before.Blocked[0] = Tile{-1, -1}
	static := Scenery()
	static[0] = Tile{-1, -1}
	if w.Snapshot(k, epoch).Blocked[0].X < 0 || Scenery()[0].X < 0 {
		t.Fatal("shared mutable scenery")
	}
	for x := 0; x < ValleyWidth; x++ {
		if !c.Quests.walkable(Tile{x, 8}) {
			t.Fatal("east road blocked", x)
		}
	}
	for y := range Height {
		for x := range Width {
			tile := Tile{x, y}
			_, ok := c.Quests.route(c.Tile, func(p Tile) bool { return p == tile })
			if ok != (tile.open() && !tile.beyondGate() && !tile.southern()) {
				t.Fatal("wrong reachability", tile, ok)
			}
		}
	}
	reject(t, w, k, "gather", "r5")
	reject(t, w, k, "complete", "lantern")
	for _, dest := range []Tile{starwellDoor, {29, 5}, {32, 0}} {
		if w.Order(k, Command{Type: "move", Tile: dest}, epoch) == nil {
			t.Fatal("entered locked area", dest)
		}
	}
	if err := w.Order(k, Command{Type: "run", Enabled: true}, epoch); err != nil {
		t.Fatal(err)
	}
	north := Command{Type: "step", Tile: Tile{0, -1}}
	if err := w.Order(k, north, epoch); err != nil {
		t.Fatal(err)
	}
	steps(t, w, 1)
	if w.save.Slots[k].Tile != (Tile{29, 7}) || w.Order(k, north, epoch) == nil {
		t.Fatal("ran through gate")
	}
	c = w.save.Slots[k]
	c.Tile = Tile{29, 5}
	w.save.Slots[k] = c
	if w.save.Validate() == nil {
		t.Fatal("locked restore passed")
	}
	c.Quests["lantern"] = Progress{Status: "complete", Counts: map[string]int{"cloth": 1, "glimmer": 1, "rowan": 1}}
	w.save.Slots[k] = c
	if err := w.save.Validate(); err != nil {
		t.Fatal(err)
	}
	if got := w.Snapshot(k, epoch); got.Map.Region != "starwell" || !got.Map.Gate.Open || !slices.Equal(got.Blocked, sceneryByLocks[lockSouth|lockHollow]) || got.Map.SouthGate.Open {
		t.Fatal("unlocked view")
	}
	if err := w.Order(k, Command{Type: "move", Tile: Tile{10, 8}}, epoch); err != nil {
		t.Fatal(err)
	}
	if !slices.Contains(w.active[k].path, starwellDoor) {
		t.Fatal("return route missed gate")
	}
	steps(t, w, 40)
	if w.save.Slots[k].Tile != (Tile{10, 8}) {
		t.Fatal("unable to return")
	}
}

func TestLanternObjectivesAtomicXPAndGate(t *testing.T) {
	w := memory(t)
	a, b := enter(t, w, "Fern"), enter(t, w, "Pip")
	reject(t, w, a, "accept", "lantern")
	c := w.save.Slots[a]
	c.Quests = reachedRidge()
	c.XP.Woodcutting = threshold(3)
	c.XP.Mining = threshold(3)
	w.save.Slots[a] = c
	do := func(kind, id string) { t.Helper(); issue(t, w, a, kind, id); steps(t, w, 64) }
	do("gather", "t5")
	do("accept", "lantern")
	reject(t, w, a, "accept", "lantern")
	if w.Snapshot(a, epoch).Quests[3].Objectives[0].Current != 0 {
		t.Fatal("retroactive credit")
	}
	do("gather", "t5")
	do("forage", "herbs")
	do("craft", "flax")
	do("craft", "cloth")
	reject(t, w, a, "complete", "lantern")
	engage(t, w, a, "glimmer")
	for range 3 {
		issue(t, w, a, "technique", "power")
		steps(t, w, 6)
	}
	w.Leave(a)
	a = enter(t, w, "Fern")
	before := w.Snapshot(a, epoch)
	for _, o := range before.Quests[3].Objectives {
		if o.Current != 1 {
			t.Fatal("lost objective", o)
		}
	}
	commit := w.commit
	w.commit = func(Save) error { return errors.New("offline") }
	if err := w.Order(a, Command{Type: "complete", ID: "lantern"}, epoch); !errors.Is(err, ErrStorage) {
		t.Fatal(err)
	}
	if after := w.Snapshot(a, epoch); after.Map.Gate.Open || after.XP != before.XP || !reflect.DeepEqual(before.Quests, after.Quests) {
		t.Fatal("partial access or XP on failure")
	}
	reject(t, w, a, "gather", "r5")
	w.commit = commit
	issue(t, w, a, "complete", "lantern")
	for _, kind := range []string{"accept", "complete"} {
		reject(t, w, a, kind, "lantern")
	}
	want := before.XP
	want.Woodcutting += 35
	want.Weaving += 25
	want.Mining += 30
	if got := w.Snapshot(a, epoch); !got.Map.Gate.Open || got.XP != want || got.Quests[3].Status != "complete" {
		t.Fatal("incorrect permanent reward", got.XP)
	}
	if pip := w.Snapshot(b, epoch); pip.Map.Gate.Open || pip.XP != (XP{}) || pip.Quests[3].Status != "locked" {
		t.Fatal("second player affected")
	}
	do("gather", "r5")
	now := epoch.Add(time.Duration(w.tick) * Step)
	if after := w.Snapshot(a, now); after.Inventory.Sunstone != 1 || after.XP.Mining != want.Mining+45 || after.Map.Region != "starwell" {
		t.Fatal("sunstone reward")
	}
	if err := w.save.Validate(); err != nil {
		t.Fatal(err)
	}
}

func TestBrackenGatesAndSales(t *testing.T) {
	for _, task := range []struct{ kind, id string }{{"fish", "pool3"}, {"forage", "herbs3"}, {"gather", "t5"}, {"gather", "r5"}} {
		w := memory(t)
		k := enter(t, w, "Milo")
		r, _ := resource(task.id)
		info := r.work(XP{})
		if info.Level != 3 || info.XP != 45 {
			t.Fatal("wrong tier", r)
		}
		c := w.save.Slots[k]
		c.Quests = reachedRidge()
		c.Quests["lantern"] = Progress{"complete", map[string]int{"cloth": 1, "rowan": 1, "glimmer": 1}}
		*c.XP.counter(info.Skill) = threshold(3) - 1
		w.save.Slots[k] = c
		reject(t, w, k, task.kind, task.id)
		*c.XP.counter(info.Skill)++
		w.save.Slots[k] = c
		issue(t, w, k, task.kind, task.id)
		steps(t, w, len(w.active[k].path)+info.Steps-2)
		issue(t, w, k, "stop", "")
		if w.save.Slots[k].Inventory != (Inventory{}) || w.save.Slots[k].XP != c.XP {
			t.Fatal("early award")
		}
		issue(t, w, k, task.kind, task.id)
		steps(t, w, info.Steps-1)
		got := w.save.Slots[k]
		if *got.Inventory.stack(info.Item) != 1 || *got.XP.counter(info.Skill) != threshold(3)+45 {
			t.Fatal("missing yield", info)
		}
		issue(t, w, k, "sell", info.Item)
		steps(t, w, 60)
		offer, _ := nella.listing("sell", info.Item)
		if w.save.Slots[k].Inventory != (Inventory{Marks: offer.Price}) || offer.Price < 4 {
			t.Fatal("wrong market price", info)
		}
	}
}
