// go test -v ./tools/tests/qa_progress_test.go
// Exercise the public world API. Only the bytes accepted by the persistence
// callback survive a restart. No repository save, DB or account is opened.
package tests

import (
	"encoding/json"
	"errors"
	"reflect"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
)

type trip struct {
	*game.World
	t      *testing.T
	now    time.Time
	saved  []byte
	reject bool
}

func beginTrip(t *testing.T) *trip {
	v := &trip{t: t, now: time.Unix(1750000000, 0)}
	v.restart()
	return v
}

func (v *trip) restart() {
	v.t.Helper()
	s := game.NewSave()
	if len(v.saved) != 0 {
		if err := json.Unmarshal(v.saved, &s); err != nil {
			v.t.Fatal(err)
		}
	}
	w, err := game.New(s, func(next game.Save) error {
		if v.reject {
			return errors.New("test write rejected")
		}
		data, err := json.Marshal(next)
		if err == nil {
			v.saved = data
		}
		return err
	})
	if err != nil {
		v.t.Fatal(err)
	}
	v.World = w
	for _, name := range []string{"Fern", "Oak"} {
		if _, err := w.Join(name); err != nil {
			v.t.Fatal(err)
		}
	}
}

func (v *trip) issue(c game.Command) {
	v.t.Helper()
	if err := v.Order("fern", c, v.now); err != nil {
		v.t.Fatal(c, err)
	}
}

func (v *trip) tick() {
	v.t.Helper()
	v.now = v.now.Add(game.Step)
	if notes, err := v.Advance(v.now); err != nil || len(notes) != 0 {
		v.t.Fatal(err, notes)
	}
}

func (v *trip) me() game.State { return v.Snapshot("fern", v.now) }

func (v *trip) actor(s game.State) game.Player {
	v.t.Helper()
	for _, p := range s.Players {
		if p.Name == "Fern" {
			return p
		}
	}
	v.t.Fatal("Fern missing from", s.You)
	return game.Player{}
}

func (v *trip) finish(c game.Command) {
	v.t.Helper()
	v.issue(c)
	for range 120 {
		v.tick()
		if v.actor(v.me()).Action == "idle" {
			return
		}
	}
	v.t.Fatal("action did not finish", c)
}

func (v *trip) quest(s game.State, id string) game.Quest {
	v.t.Helper()
	for _, q := range s.Quests {
		if q.ID == id {
			return q
		}
	}
	v.t.Fatal("missing story", id)
	return game.Quest{}
}

func TestQALastGatherTick(t *testing.T) {
	for _, job := range []game.Command{
		{Type: "gather", ID: "t1"}, {Type: "gather", ID: "r1"},
		{Type: "fish", ID: "pool"}, {Type: "forage", ID: "herbs"},
	} {
		for _, cancel := range []string{"move", "stop", "leave", "restart"} {
			t.Run(job.ID+"/"+cancel, func(t *testing.T) {
				v := beginTrip(t)
				v.issue(game.Command{Type: "accept", ID: "frame"})
				before := v.quest(v.me(), "frame")
				v.issue(job)
				var total int
				for range 80 {
					v.tick()
					work := v.actor(v.me()).Gather
					if work == nil || work.Elapsed != work.Steps-1 {
						continue
					}
					if work.ID != job.ID || work.Elapsed == 0 {
						t.Fatal("unexpected work", work)
					}
					total = work.Steps
					if other := v.actor(v.Snapshot("oak", v.now)).Gather; !reflect.DeepEqual(other, work) {
						t.Fatal("spectator progress", other, work)
					}
					break
				}
				if total == 0 {
					t.Fatal("never reached final work tick")
				}
				switch cancel {
				case "move":
					v.issue(game.Command{Type: "move", Tile: game.Tile{X: 10, Y: 8}})
				case "stop":
					v.issue(game.Command{Type: "stop"})
				case "leave":
					v.Leave("fern")
					if _, err := v.Join("Fern"); err != nil {
						t.Fatal(err)
					}
				case "restart":
					v.restart()
				}
				v.tick()
				for _, name := range []string{"fern", "oak"} {
					s := v.Snapshot(name, v.now)
					if v.actor(s).Gather != nil || s.Inventory != (game.Inventory{}) || s.XP != (game.XP{}) {
						t.Fatal("cancellation leaked", name)
					}
				}
				v.restart()
				if !reflect.DeepEqual(before, v.quest(v.me(), "frame")) {
					t.Fatal("interruption earned story credit")
				}
				// Retry immediately. No orphaned depletion, saved partial work,
				// or duplicated harvest after the interrupted attempt.
				v.issue(job)
				spent := 0
				for range 80 {
					p := v.actor(v.me())
					if p.Action == "idle" {
						break
					}
					if p.Gather != nil {
						if p.Gather.Elapsed != spent || p.Gather.Steps != total {
							t.Fatal("stale work", spent, p.Gather)
						}
						spent++
					}
					v.tick()
				}
				v.restart()
				wantBag, wantXP := game.Inventory{}, game.XP{}
				switch job.ID {
				case "t1":
					wantBag.Wood, wantXP.Woodcutting = 1, 10
				case "r1":
					wantBag.Ore, wantXP.Mining = 1, 10
				case "pool":
					wantBag.Fish, wantXP.Fishing = 1, 10
				case "herbs":
					wantBag.Herbs, wantXP.Foraging = 1, 10
				}
				s := v.me()
				if s.Inventory != wantBag || s.XP != wantXP || spent != total {
					t.Fatal("wrong retry", s.Inventory, s.XP, spent, total)
				}
				oak := v.Snapshot("oak", v.now)
				if oak.Inventory != (game.Inventory{}) || oak.XP != (game.XP{}) {
					t.Fatal("harvest shared")
				}
			})
		}
	}
}

func TestQAMeasureAndMarket(t *testing.T) {
	if game.SaveVersion < 27 {
		t.Skip("requires The Long Measure")
	}
	v := beginTrip(t)
	v.issue(game.Command{Type: "accept", ID: "frame"})
	v.finish(game.Command{Type: "gather", ID: "t1"})
	v.finish(game.Command{Type: "gather", ID: "r1"})
	v.issue(game.Command{Type: "complete", ID: "frame"})
	// Collect the plate before starting the survey. The materials route
	// already crosses the bridge and would mask a missed run objective.
	for _, c := range []game.Command{
		{Type: "gather", ID: "t2"}, {Type: "gather", ID: "r2"},
		{Type: "craft", ID: "inlay"}, {Type: "craft", ID: "plate"},
	} {
		v.finish(c)
	}
	v.issue(game.Command{Type: "accept", ID: "measure"})
	v.finish(game.Command{Type: "craft", ID: "board"})
	v.finish(game.Command{Type: "craft", ID: "rivets"})
	// A two-cell run skips the crown in both players' snapshots.
	// The intermediate landmark must still commit with the far bank.
	v.finish(game.Command{Type: "move", Tile: game.Tile{X: 14, Y: 8}})
	before := v.quest(v.me(), "measure")
	v.issue(game.Command{Type: "run", Enabled: true})
	v.issue(game.Command{Type: "move", Tile: game.Tile{X: 16, Y: 8}})
	v.tick()
	far := game.Tile{X: 16, Y: 8}
	for _, name := range []string{"fern", "oak"} {
		p := v.actor(v.Snapshot(name, v.now))
		if p.Tile != far || p.Action != "idle" || !p.Running {
			t.Fatal("unexpected crossing", name, p)
		}
	}
	partial := v.quest(v.me(), "measure")
	if reflect.DeepEqual(before, partial) {
		t.Fatal("bridge missed in two-cell stride")
	}
	v.restart()
	if v.actor(v.me()).Tile != far || !reflect.DeepEqual(partial, v.quest(v.me(), "measure")) {
		t.Fatal("partial survey or position changed on reload")
	}
	claim := game.Command{Type: "complete", ID: "measure"}
	if v.Order("fern", claim, v.now) == nil {
		t.Fatal("early claim")
	}
	v.finish(game.Command{Type: "move", Tile: game.Tile{X: 41, Y: 11}})
	ready := v.me()
	v.checkPlate("fern", false)
	if ready.Inventory.Plate != 1 || v.Order("fern", game.Command{Type: "sell", ID: "plate"}, v.now) == nil {
		t.Fatal("expected one locked plate")
	}
	v.reject = true
	if err := v.Order("fern", claim, v.now); !errors.Is(err, game.ErrStorage) {
		t.Fatal("expected rollback", err)
	}
	v.reject = false
	v.restart()
	if got := v.me(); got.XP != ready.XP || !reflect.DeepEqual(v.quest(got, "measure"), v.quest(ready, "measure")) {
		t.Fatal("failed claim persisted")
	}
	v.checkPlate("fern", false)
	v.issue(claim)
	want := ready.XP
	want.Carpentry += 25
	want.Smithing += 25
	want.Navigation += 20
	v.restart()
	if s := v.me(); s.XP != want || s.Inventory != ready.Inventory || v.quest(s, "measure").Status != "complete" {
		t.Fatal("claim not durable")
	}
	if v.Order("fern", claim, v.now) == nil {
		t.Fatal("repeated story")
	}
	v.checkPlate("fern", true)
	v.checkPlate("oak", false)
	bag := ready.Inventory
	bag.Plate--
	bag.Marks += 5
	v.sale("plate", bag)
	v.finish(game.Command{Type: "fish", ID: "pool"})
	v.finish(game.Command{Type: "forage", ID: "herbs"})
	bag = v.me().Inventory
	bag.Fish--
	bag.Marks++
	v.sale("fish", bag)
	v.checkPlate("fern", true)
	v.checkPlate("oak", false)
	if v.Order("fern", claim, v.now) == nil {
		t.Fatal("claim replay after sale")
	}
	oak := v.Snapshot("oak", v.now)
	if oak.Inventory != (game.Inventory{}) || oak.XP != (game.XP{}) || v.quest(oak, "measure").Status != "locked" {
		t.Fatal("private progress leaked")
	}
}

// Decode the public wire field so the test also builds on pre-survey saves.
func (v *trip) checkPlate(name string, unlocked bool) {
	v.t.Helper()
	data, err := json.Marshal(v.Snapshot(name, v.now))
	if err != nil {
		v.t.Fatal(err)
	}
	var wire struct {
		Shops []game.Merchant `json:"other_merchants"`
	}
	if err := json.Unmarshal(data, &wire); err != nil {
		v.t.Fatal(err)
	}
	for _, shop := range wire.Shops {
		if shop.ID != "tamsin" {
			continue
		}
		found := false
		for _, offer := range shop.Offers {
			if offer.ID == "plate" {
				if found || offer.Side != "sell" || offer.Price != 5 {
					v.t.Fatal("unexpected plate offer", offer)
				}
				found = true
			}
		}
		if found != unlocked {
			v.t.Fatal("plate unlock", name, found)
		}
		return
	}
	v.t.Fatal("missing Tamsin")
}

func (v *trip) sale(id string, bag game.Inventory) {
	t := v.t
	t.Helper()
	sell := game.Command{Type: "sell", ID: id}
	v.issue(sell)
	v.issue(sell)
	for i := 0; v.actor(v.me()).Action != "trade"; i++ {
		if i >= 80 {
			t.Fatal("never reached shop")
		}
		v.tick()
	}
	pending := v.me()
	v.reject = true
	if _, err := v.Advance(v.now.Add(game.Step)); !errors.Is(err, game.ErrStorage) {
		t.Fatal("sale rollback", err)
	}
	v.reject = false
	v.restart()
	if v.me().Inventory != pending.Inventory {
		t.Fatal("sale escaped rollback")
	}
	v.issue(sell)
	v.issue(sell)
	v.tick()
	v.restart()

	s := v.me()
	if s.Inventory != bag || s.XP != pending.XP || v.quest(s, "measure").Status != "complete" {
		t.Fatal("wrong sale", s.Inventory)
	}
	if v.Order("fern", sell, v.now) == nil {
		t.Fatal("replayed sale", id)
	}
}

// Both villagers need the same final objective. Only the fighter may earn
// credit, and only a successful claim may open the Starwell gate.
func TestQALanternCommitBoundaries(t *testing.T) {
	s := game.NewSave()
	for key, name := range map[string]string{"fern": "Fern", "oak": "Oak"} {
		s.Slots[key] = game.Character{Name: name, Tile: game.Tile{X: 4, Y: 12}, Quests: game.Journal{
			"frame":   {Status: "complete", Counts: map[string]int{"tree": 1, "rock": 1}},
			"survey":  {Status: "complete", Counts: map[string]int{"fish": 1, "forage": 1}},
			"echo":    {Status: "complete", Counts: map[string]int{"duel": 1}},
			"lantern": {Status: "active", Counts: map[string]int{"rowan": 1, "cloth": 1}},
		}}
	}
	initial, err := json.Marshal(s)
	if err != nil {
		t.Fatal(err)
	}
	v := &trip{t: t, now: time.Unix(1750000000, 0), saved: initial}
	v.restart()
	claim := game.Command{Type: "complete", ID: "lantern"}
	enter := game.Command{Type: "move", Tile: game.Tile{X: 29, Y: 6}}
	start := v.quest(v.me(), "lantern")
	locked := func(key string) {
		t.Helper()
		if v.Order(key, enter, v.now) == nil {
			t.Fatal(key, "entered before claiming")
		}
	}
	observer := func(x int) {
		t.Helper()
		o := v.Snapshot("oak", v.now)
		if !reflect.DeepEqual(start, v.quest(o, "lantern")) || o.Inventory != (game.Inventory{}) || o.XP != (game.XP{}) {
			t.Fatal("observer shared credit or reward")
		}
		for _, p := range o.Players {
			if p.Name == "Oak" && p.Tile == (game.Tile{X: x, Y: 12}) {
				return
			}
		}
		t.Fatal("wrong observer position", o.Players)
	}
	for _, reject := range []bool{true, false} {
		v.issue(game.Command{Type: "engage", ID: "glimmer"})
		v.tick()
		for turn := 1; turn <= 12; turn++ {
			if turn == 1 || turn == 7 {
				v.issue(game.Command{Type: "technique", ID: "power"})
			}
			v.tick()
		}
		// The movement and the lethal strike share a single durable tick.
		if err := v.Order("oak", game.Command{Type: "step", Tile: game.Tile{X: 1}}, v.now); err != nil {
			t.Fatal(err)
		}
		v.issue(game.Command{Type: "technique", ID: "power"})
		if !reject {
			v.tick()
			break
		}
		v.reject = true
		v.now = v.now.Add(game.Step)
		if _, err := v.Advance(v.now); !errors.Is(err, game.ErrStorage) {
			t.Fatal("expected victory rollback", err)
		}
		v.reject = false
		for _, reload := range []bool{false, true} {
			if reload {
				v.restart()
			}
			a := v.me()
			if a.Inventory != (game.Inventory{}) || a.XP != (game.XP{}) || !reflect.DeepEqual(start, v.quest(a, "lantern")) {
				t.Fatal("aborted victory changed progress")
			}
			observer(4)
			locked("fern")
			if v.Order("fern", claim, v.now) == nil {
				t.Fatal("claimed aborted victory")
			}
		}
	}
	observer(5)
	win := v.me()
	ready := v.quest(win, "lantern")
	if ready.Status != "active" || reflect.DeepEqual(start, ready) || win.Inventory.Dust != 1 || win.XP != (game.XP{Strength: 10}) {
		t.Fatal("victory not credited exactly once", ready, win.XP, win.Inventory)
	}
	v.restart()
	locked("fern")
	v.reject = true
	if err := v.Order("fern", claim, v.now); !errors.Is(err, game.ErrStorage) {
		t.Fatal("expected claim rollback", err)
	}
	v.reject = false
	for _, reload := range []bool{false, true} {
		if reload {
			v.restart()
		}
		a := v.me()
		if !reflect.DeepEqual(ready, v.quest(a, "lantern")) || a.Inventory != win.Inventory || a.XP != win.XP {
			t.Fatal("failed claim lost victory or granted rewards")
		}
		locked("fern")
		observer(5)
	}
	v.issue(claim)
	v.Leave("fern")
	if _, err := v.Join("Fern"); err != nil {
		t.Fatal(err)
	}
	want := game.XP{Strength: 10, Woodcutting: 35, Weaving: 25, Mining: 30}
	for _, reload := range []bool{false, true} {
		if reload {
			v.restart()
		}
		if v.Order("fern", claim, v.now) == nil || v.Order("oak", claim, v.now) == nil {
			t.Fatal("repeat or spectator claim")
		}
		locked("oak")
		observer(5)
		a := v.me()
		if a.XP != want || a.Inventory != win.Inventory || v.quest(a, "lantern").Status != "complete" {
			t.Fatal("claim did not survive", a.XP)
		}
	}
	v.finish(enter)
	v.restart()
	if v.actor(v.me()).Tile != enter.Tile || v.me().XP != want {
		t.Fatal("unlocked gate or rewards not durable")
	}
	locked("oak")
	observer(5)
}

// The same centre lines as qa_streets.gd, this time using authoritative
// routes. A cut corner, detour or short stride must be visible in both views.
func TestQAStreetRoutes(t *testing.T) {
	for _, lane := range []struct {
		name       string
		start, end game.Tile
	}{
		{"doors", game.Tile{X: 2, Y: 6}, game.Tile{X: 11, Y: 6}},
		{"north", game.Tile{X: 34, Y: 6}, game.Tile{X: 55, Y: 6}},
		{"south", game.Tile{X: 34, Y: 10}, game.Tile{X: 55, Y: 10}},
		{"tower", game.Tile{X: 41, Y: 8}, game.Tile{X: 41, Y: 11}},
		{"street", game.Tile{X: 44, Y: 0}, game.Tile{X: 44, Y: 16}},
		{"shop", game.Tile{X: 47, Y: 8}, game.Tile{X: 47, Y: 10}},
	} {
		t.Run(lane.name, func(t *testing.T) {
			if !lane.end.InBounds() {
				t.Skip("requires Larkcross")
			}
			v := beginTrip(t)
			v.finish(game.Command{Type: "move", Tile: lane.start})
			for stride := 1; stride <= 2; stride++ {
				v.issue(game.Command{Type: "run", Enabled: stride == 2})
				from, to := lane.start, lane.end
				if stride == 2 {
					from, to = to, from
				}
				v.issue(game.Command{Type: "move", Tile: to})
				for at := from; at != to; {
					at.X += max(-stride, min(stride, to.X-at.X))
					at.Y += max(-stride, min(stride, to.Y-at.Y))
					v.tick()
					for _, name := range []string{"fern", "oak"} {
						p := v.actor(v.Snapshot(name, v.now))
						if p.Tile != at || (p.Action == "idle") != (at == to) {
							t.Fatal(name, "stride", stride, "want", at, "got", p.Tile, p.Action)
						}
					}
				}
			}
		})
	}
}

func TestQAStopAtCounter(t *testing.T) {
	if !(game.Tile{X: 47, Y: 10}).InBounds() {
		t.Skip("requires Larkcross")
	}
	for _, front := range []game.Tile{{X: 47, Y: 10}, {X: 41, Y: 11}} {
		v := beginTrip(t)
		v.finish(game.Command{Type: "move", Tile: game.Tile{X: front.X, Y: front.Y - 1}})
		v.issue(game.Command{Type: "run", Enabled: true})
		step := game.Command{Type: "step", Tile: game.Tile{Y: 1}}
		v.issue(step)
		v.tick()
		wall := game.Command{Type: "move", Tile: game.Tile{X: front.X, Y: front.Y + 1}}
		for _, c := range []game.Command{step, wall} {
			if v.Order("fern", c, v.now) == nil {
				t.Fatal("entered building", c)
			}
			v.tick()
			if v.actor(v.me()).Tile != front {
				t.Fatal("missed service tile", front)
			}
		}
		v.restart()
		if v.actor(v.Snapshot("oak", v.now)).Tile != front {
			t.Fatal("reloaded inside building", front)
		}
	}
}
