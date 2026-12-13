// Run with go test -v ./tools/tests/qa_battle_test.go.
// Use only exported game actions and a disposable, in-memory village.
package tests

import (
	"encoding/json"
	"errors"
	"reflect"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
)

type village struct {
	*game.World
	now time.Time
	t   *testing.T
}

func duel(t *testing.T, rejectVictory bool) village {
	t.Helper()
	s := game.NewSave()
	s.Slots["fern"] = game.Character{Name: "Fern", Tile: game.Tile{X: 4, Y: 12}}
	w, err := game.New(s, func(next game.Save) error {
		if rejectVictory && next.Slots["fern"].Inventory.Dust != 0 {
			return errors.New("simulated failed write")
		}
		return nil
	})
	if err != nil {
		t.Fatal(err)
	}
	v := village{w, time.Unix(1750000000, 0), t}
	v.join("Fern")
	v.join("Oak")
	v.order(game.Command{Type: "engage", ID: "glimmer"})
	v.advance()
	return v
}

func (v village) join(name string) {
	v.t.Helper()
	if _, err := v.Join(name); err != nil {
		v.t.Fatal(err)
	}
}

func (v village) order(c game.Command) {
	v.t.Helper()
	if err := v.Order("fern", c, v.now); err != nil {
		v.t.Fatal(c, err)
	}
}

func (v *village) advance() {
	v.t.Helper()
	v.now = v.now.Add(game.Step)
	if notes, err := v.Advance(v.now); err != nil || len(notes) != 0 {
		v.t.Fatal(notes, err)
	}
}

func TestQAInterruptPendingStrike(t *testing.T) {
	for _, action := range []string{"step", "move", "disconnect"} {
		t.Run(action, func(t *testing.T) {
			v := duel(t, false)
			v.order(game.Command{Type: "technique", ID: "quick"})
			switch action {
			case "step":
				v.order(game.Command{Type: "step", Tile: game.Tile{X: 1}})
			case "move":
				v.order(game.Command{Type: "move", Tile: game.Tile{X: 5, Y: 12}})
			case "disconnect":
				v.Leave("fern")
				v.join("Fern")
			}
			v.advance()
			s := v.Snapshot("fern", v.now)
			wantX := 5
			if action == "disconnect" {
				wantX = 4
			}
			if s.Players[0].Name != "Fern" || s.Players[0].X != wantX || s.Players[0].Action != "idle" ||
				s.Monsters[0].Phase != "ready" || s.Monsters[0].HP != 12 || s.XP != (game.XP{}) || s.Inventory != (game.Inventory{}) {
				t.Fatal("stale duel or award after interruption", s.Players, s.Monsters[0], s.XP, s.Inventory)
			}
			checkFrame(t, s, nil)
		})
	}
}

func TestQARejectedVictory(t *testing.T) {
	v := duel(t, true)
	for turn := 1; turn <= 12; turn++ {
		if turn == 1 || turn == 7 {
			v.order(game.Command{Type: "technique", ID: "power"})
		}
		v.advance()
	}
	v.order(game.Command{Type: "technique", ID: "power"})
	v.now = v.now.Add(game.Step)
	if _, err := v.Advance(v.now); !errors.Is(err, game.ErrStorage) {
		t.Fatal("expected failed commit", err)
	}
	for _, key := range []string{"fern", "oak"} {
		s := v.Snapshot(key, v.now)
		checkFrame(t, s, nil)
		if s.Monsters[0].Phase != "ready" || s.XP != (game.XP{}) || s.Inventory != (game.Inventory{}) {
			t.Fatal("failed victory leaked results", key)
		}
	}
}

type hit struct {
	kind             string
	amount, absorbed int
	final            bool
}

// Check serialized fields including explicit zeros. The original client branch
// predates impacts, so only require them when the server declares the field.
func checkFrame(t *testing.T, s game.State, expected []hit) {
	t.Helper()
	b, err := json.Marshal(s)
	if err != nil {
		t.Fatal(err)
	}
	var frame struct {
		Players []map[string]any
		Impacts []map[string]any
	}
	if err := json.Unmarshal(b, &frame); err != nil {
		t.Fatal(err)
	}
	for _, p := range frame.Players {
		for _, key := range []string{"xp", "inventory", "loot", "skills", "bank"} {
			if _, ok := p[key]; ok {
				t.Fatalf("public player contains %s", key)
			}
		}
	}
	if _, ok := reflect.TypeOf(s).FieldByName("Impacts"); !ok && len(frame.Impacts) == 0 {
		return
	}
	if len(frame.Impacts) != len(expected) {
		t.Fatalf("%s tick %d impacts %v want %v", s.You, s.Tick, frame.Impacts, expected)
	}
	for i, h := range expected {
		want := map[string]any{
			"tick": float64(s.Tick), "monster_id": "glimmer", "player": "Fern", "kind": h.kind,
			"amount": float64(h.amount), "absorbed": float64(h.absorbed), "healed": 0.0, "final": h.final, "x": 4.0, "y": 12.0,
		}
		if !reflect.DeepEqual(frame.Impacts[i], want) {
			t.Fatalf("%s impact %d got %v want %v", s.You, i, frame.Impacts[i], want)
		}
	}
}

func TestQARewardOwnership(t *testing.T) {
	v := duel(t, false)
	if _, ok := reflect.TypeOf(game.State{}).FieldByName("Impacts"); !ok {
		t.Log("Legacy server. Impact assertions unavailable.")
	}
	// Match Power with a pulse, then raise Ward one step before contact.
	// Finish on the next pulse with only 3 HP left to lose.
	orders := map[int]string{1: "quick", 10: "power", 19: "ward", 21: "spark", 30: "power"}
	contacts := map[int][]hit{
		1:  {{"quick", 2, 0, false}},
		10: {{"power", 4, 0, false}, {"hurt", 3, 0, false}},
		20: {{"ward", 0, 3, false}},
		21: {{"spark", 3, 0, false}},
		30: {{"power", 3, 0, true}},
	}
	var won game.Inventory
	earned := game.XP{Attack: 10, Strength: 10, Magic: 10, Defence: 10}
	for step := 1; step <= 31; step++ {
		if move := orders[step]; move != "" {
			c := game.Command{Type: "technique", ID: move}
			v.order(c)
			if v.Order("fern", c, v.now) == nil || v.Order("oak", c, v.now) == nil {
				t.Fatal("duplicate or spectator order accepted")
			}
		}
		v.advance()
		seen := map[string]bool{}
		v.Broadcast(v.now, func(key string, s game.State) {
			seen[key] = true
			checkFrame(t, s, contacts[step])
			if key == "oak" || step < 30 {
				if s.XP != (game.XP{}) || s.Inventory != (game.Inventory{}) {
					t.Fatalf("unexpected reward for %s on step %d", key, step)
				}
			} else if s.XP != earned || s.Inventory.Dust != 1 || s.Monsters[0].Phase != "rest" {
				t.Fatal("incorrect victory", s.XP, s.Inventory, s.Monsters[0])
			} else {
				won = s.Inventory
			}
		})
		if !seen["fern"] || !seen["oak"] {
			t.Fatal("both villagers must receive state")
		}
		if step == 30 {
			for _, key := range []string{"fern", "oak"} {
				v.Leave(key)
				v.join(key)
				s := v.Snapshot(key, v.now)
				checkFrame(t, s, nil)
				if key == "oak" && (s.XP != (game.XP{}) || s.Inventory != (game.Inventory{})) {
					t.Fatal("observer received rejoin award")
				}
				if key == "fern" && (s.XP != earned || s.Inventory != won) {
					t.Fatal("rejoin changed award")
				}
			}
		}
	}
}
