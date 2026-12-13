// go test -v ./tools/tests/qa_receipts_test.go
package tests

import (
	"encoding/json"
	"errors"
	"reflect"
	"slices"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
)

// Buy from Nella and sell to Tamsin on the same server tick. The observer
// sees both customers, but neither receipt. Check the actual wire keys,
// including the distinction between an absent and a null receipt.
func TestQAPrivateShopSettlement(t *testing.T) {
	if _, ok := reflect.TypeOf(game.State{}).FieldByName("MerchantReceipt"); !ok {
		t.Skip("requires merchant receipts")
	}
	save := game.NewSave()
	save.Slots["fern"] = game.Character{Name: "Fern", Tile: game.Tile{X: 47, Y: 10}, Inventory: game.Inventory{Board: 2}}
	save.Slots["oak"] = game.Character{Name: "Oak", Tile: game.Tile{X: 8, Y: 5}, Inventory: game.Inventory{Marks: 12}}
	save.Slots["pip"] = game.Character{Name: "Pip", Tile: game.Tile{X: 10, Y: 8}}
	now := time.Unix(1750000000, 0)
	var durable []byte
	reject := false
	open := func(s game.Save) *game.World {
		t.Helper()
		w, err := game.New(s, func(next game.Save) error {
			if reject {
				return errors.New("simulated failure")
			}
			data, err := json.Marshal(next)
			if err == nil {
				durable = data
			}
			return err
		})
		if err != nil {
			t.Fatal(err)
		}
		for _, name := range []string{"Fern", "Oak", "Pip"} {
			if _, err := w.Join(name); err != nil {
				t.Fatal(err)
			}
		}
		return w
	}
	w := open(save)
	orders := map[string]game.Command{
		"fern": {Type: "sell", ID: "board"},
		"oak":  {Type: "buy", ID: "reed_staff"},
	}
	after := map[string]game.Inventory{
		"fern": {Board: 1, Marks: 3}, "oak": {ReedStaff: 1}, "pip": {},
	}
	check := func(committed bool, receipts ...string) {
		t.Helper()
		seen := make(map[string]bool)
		w.Broadcast(now, func(key string, s game.State) {
			if seen[key] || s.You != save.Slots[key].Name || len(s.Players) != 3 {
				t.Fatal("broadcast recipient", key, s.You)
			}
			seen[key] = true
			want := save.Slots[key].Inventory
			if committed {
				want = after[key]
			}
			if s.Inventory != want || s.XP != (game.XP{}) {
				t.Fatal("incorrect private state", key, s.Inventory, s.XP)
			}
			data, err := json.Marshal(s)
			if err != nil {
				t.Fatal(err)
			}
			var msg map[string]any
			if err := json.Unmarshal(data, &msg); err != nil {
				t.Fatal(err)
			}
			players, ok := msg["players"].([]any)
			if !ok || len(players) != 3 {
				t.Fatal("bad public roster")
			}
			for _, row := range players {
				p, ok := row.(map[string]any)
				if !ok {
					t.Fatal("invalid player row")
				}
				for _, field := range []string{"merchant_receipt", "inventory", "xp"} {
					if _, found := p[field]; found {
						t.Fatal("private field in public roster", field)
					}
				}
			}
			actual, present := msg["merchant_receipt"]
			if !slices.Contains(receipts, key) {
				if present {
					t.Fatal("receipt leaked or replayed", key, actual)
				}
				return
			}
			merchant, price := "nella", 12
			if key == "fern" {
				merchant, price = "tamsin", 3
			}
			expected := map[string]any{
				"merchant": merchant, "price": float64(price), "tick": float64(s.Tick),
				"item": orders[key].ID, "side": orders[key].Type,
			}
			if !reflect.DeepEqual(actual, expected) {
				t.Fatal("wrong receipt", key, actual, expected)
			}
		})
		if len(seen) != 3 {
			t.Fatal("incomplete broadcast", seen)
		}
	}
	for _, fail := range []bool{true, false} {
		reject = fail
		for key, c := range orders {
			for range 2 {
				if err := w.Order(key, c, now); err != nil {
					t.Fatal(key, c, err)
				}
			}
		}
		check(false)
		now = now.Add(game.Step)
		notes, err := w.Advance(now)
		if reject {
			if !errors.Is(err, game.ErrStorage) || durable != nil {
				t.Fatal("rollback failed", err)
			}
			check(false)
		} else if err != nil || len(notes) > 0 {
			t.Fatal(err, notes)
		}
	}
	check(true, "fern", "oak")
	// One reconnection must not erase the other customer's same-tick receipt.
	w.Leave("fern")
	if _, err := w.Join("Fern"); err != nil {
		t.Fatal(err)
	}
	check(true, "oak")
	now = now.Add(game.Step)
	if notes, err := w.Advance(now); err != nil || len(notes) > 0 {
		t.Fatal(err, notes)
	}
	check(true)
	var restored game.Save
	if err := json.Unmarshal(durable, &restored); err != nil {
		t.Fatal(err)
	}
	w = open(restored)
	check(true)
}
