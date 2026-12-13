package game

import (
	"errors"
	"testing"
)

func TestMerchantCatalogAndReachability(t *testing.T) {
	if nella.Tile.open() {
		t.Fatal("merchant on a walkable tile")
	}
	seen := map[string]bool{}
	for _, offer := range nella.Offers {
		if offer.Price < 1 || offer.Price > MaxStack || seen[offer.ID] || offer.Name == "" {
			t.Fatal("bad listing", offer)
		}
		seen[offer.ID] = true
		c := Character{Tile: Tile{8, 5}}
		if offer.Side == "sell" {
			n := c.Inventory.stack(offer.ID)
			if n == nil {
				t.Fatal("missing item", offer)
			}
			*n = 1
			c.Inventory.Marks = MaxStack - offer.Price + 1
			if _, err := c.exchange("sell", offer.ID); err == nil || *n != 1 {
				t.Fatal("overflow")
			}
			c.Inventory.Marks = 0
			if sale, err := c.exchange("sell", offer.ID); err != nil || *n != 0 || c.Inventory.Marks != offer.Price || sale.Price != offer.Price {
				t.Fatal("failed sale", offer, err)
			}
			if _, err := c.exchange("sell", offer.ID); err == nil {
				t.Fatal("sold missing item")
			}
		} else {
			c.Inventory.Marks = offer.Price
			if sale, err := c.exchange("buy", offer.ID); err != nil || *c.Inventory.stack(offer.ID) != 1 || c.Inventory.Marks != 0 || sale.Price != offer.Price {
				t.Fatal("purchase", err)
			}
		}
	}
	for _, monster := range monsters {
		if !seen[monster.Common] || !seen[monster.Rare] {
			t.Fatal("no buyer", monster)
		}
	}
	w := memory(t)
	a := enter(t, w, "Fern")
	if w.Order(a, Command{Type: "buy", ID: "reed_staff"}, epoch) == nil {
		t.Fatal("bought without marks")
	}
	view := w.Snapshot(a, epoch)
	view.Merchant.Offers[0].Price = 0
	if nella.Offers[0].Price == 0 {
		t.Fatal("snapshot mutated prices")
	}
}

func TestMerchantSimultaneousReceipts(t *testing.T) {
	w := memory(t)
	a, b := enter(t, w, "Fern"), enter(t, w, "Pip")
	for key, tile := range map[string]Tile{a: {8, 5}, b: {47, 10}} {
		c := w.save.Slots[key]
		c.Tile, c.Inventory = tile, Inventory{Dust: 2, Board: 1}
		w.save.Slots[key] = c
	}
	issue(t, w, a, "sell", "dust")
	issue(t, w, b, "sell", "board")
	steps(t, w, 1)
	check := func(key, id, item string) {
		t.Helper()
		r := w.Snapshot(key, epoch).MerchantReceipt
		want := MerchantReceipt{Merchant: id, Side: "sell", Item: item, Price: 3, Tick: w.tick}
		if r == nil || *r != want {
			t.Fatalf("receipt got %+v, want %+v", r, want)
		}
		r.Price = 0
		if w.Snapshot(key, epoch).MerchantReceipt.Price != 3 {
			t.Fatal("snapshot changed private receipt")
		}
	}
	check(a, "nella", "dust")
	check(b, "tamsin", "board")
	w.Leave(a)
	a = enter(t, w, "Fern")
	if w.Snapshot(a, epoch).MerchantReceipt != nil {
		t.Fatal("replayed receipt on same-tick rejoin")
	}
	check(b, "tamsin", "board")
	issue(t, w, a, "sell", "dust")
	issue(t, w, a, "stop", "")
	steps(t, w, 1)
	if w.Snapshot(a, epoch).MerchantReceipt != nil || w.Snapshot(b, epoch).MerchantReceipt != nil {
		t.Fatal("canceled or stale receipt")
	}
}

func TestMerchantRouteInterruptionAndRollback(t *testing.T) {
	w := memory(t)
	a := enter(t, w, "Fern")
	c := w.save.Slots[a]
	c.Inventory.Dust = 4
	w.save.Slots[a] = c
	if _, err := c.exchange("sell", "dust"); err == nil {
		t.Fatal("traded outside village counter")
	}
	issue(t, w, a, "sell", "dust")
	steps(t, w, 1)
	issue(t, w, a, "stop", "")
	steps(t, w, 8)
	if w.save.Slots[a].Inventory != c.Inventory {
		t.Fatal("trade survived cancellation")
	}
	for range 2 {
		issue(t, w, a, "sell", "dust")
	}
	steps(t, w, len(w.active[a].path))
	if !w.save.Slots[a].Tile.adjacent(nella.Tile) || w.save.Slots[a].Inventory.Marks != 0 {
		t.Fatal("early credit")
	}
	real := w.commit
	w.commit = func(Save) error { return errors.New("offline") }
	if _, err := w.Advance(epoch); !errors.Is(err, ErrStorage) || w.save.Slots[a].Inventory != c.Inventory || w.active[a].action() != "idle" {
		t.Fatal("failed sale changed character")
	}
	w.commit = real
	for range 4 {
		for range 2 {
			issue(t, w, a, "sell", "dust")
		}
		steps(t, w, 1)
	}
	c = w.save.Slots[a]
	if c.Inventory.Marks != 12 || c.Inventory.Dust != 0 {
		t.Fatal("duplicate intent debited twice", c.Inventory)
	}
	issue(t, w, a, "buy", "reed_staff")
	w.commit = func(Save) error { return errors.New("offline") }
	if _, err := w.Advance(epoch); !errors.Is(err, ErrStorage) || w.save.Slots[a].Inventory != c.Inventory {
		t.Fatal("failed purchase took marks")
	}
}

func TestMerchantStaffOwnershipAndSpark(t *testing.T) {
	w := memory(t)
	k := enter(t, w, "Fern")
	c := w.save.Slots[k]
	c.Inventory.Marks = 25
	c.Equipped = "badge"
	w.save.Slots[k] = c
	issue(t, w, k, "buy", "reed_staff")
	steps(t, w, len(w.active[k].path)+1)
	for _, action := range []string{"buy", "sell", "craft", "unequip"} {
		if w.Order(k, Command{Type: action, ID: "reed_staff"}, epoch) == nil {
			t.Fatal("invalid staff order", action)
		}
	}
	issue(t, w, k, "equip", "reed_staff")
	steps(t, w, 1)
	state := w.Snapshot(k, epoch)
	if state.Players[0].Gear != (Gear{Hand: "reed_staff", Trinket: "badge"}) || state.Inventory.Marks != 13 || state.Inventory.ReedStaff != 0 {
		t.Fatal("ownership", state.Players[0])
	}
	if w.Order(k, Command{Type: "buy", ID: "reed_staff"}, epoch) == nil {
		t.Fatal("duplicate equipped staff")
	}
	engage(t, w, k, "glimmer")
	issue(t, w, k, "technique", "spark")
	steps(t, w, 1)
	if w.active[k].battle.hp != 7 {
		t.Fatal("staff did not add two to spark")
	}
	issue(t, w, k, "unequip", "reed_staff")
	steps(t, w, 1)
	if c := w.save.Slots[k]; c.Hand != "" || c.Inventory.ReedStaff != 1 || c.Equipped != "badge" {
		t.Fatal("staff removal")
	}
	engage(t, w, k, "glimmer")
	issue(t, w, k, "technique", "spark")
	steps(t, w, 1)
	if w.active[k].battle.hp != 9 {
		t.Fatal("unequipped staff gave a bonus")
	}
}
