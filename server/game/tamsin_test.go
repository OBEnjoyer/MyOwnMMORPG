package game

import (
	"errors"
	"testing"
)

func TestTamsinPricesAndAccess(t *testing.T) {
	w := memory(t)
	k := measureStart(t, w)
	p := enter(t, w, "Pip")
	requireOffers := func(key string, count int) {
		t.Helper()
		s := w.Snapshot(key, epoch)
		if len(s.OtherMerchants) != 1 || s.OtherMerchants[0].ID != "tamsin" || len(s.OtherMerchants[0].Offers) != count || s.Merchant.ID != "nella" {
			t.Fatal("wrong catalogue", s.OtherMerchants)
		}
		s.OtherMerchants[0].Offers[0].Price = 0
		if w.Snapshot(key, epoch).OtherMerchants[0].Offers[0].Price != 3 {
			t.Fatal("aliased offers")
		}
	}
	requireOffers(k, 3)
	issue(t, w, k, "accept", "measure")
	for _, id := range []string{"board", "rivets"} {
		issue(t, w, k, "craft", id)
		steps(t, w, 32)
	}
	if err := w.Order(k, Command{Type: "move", Tile: Tile{41, 11}}, epoch); err != nil {
		t.Fatal(err)
	}
	steps(t, w, 64)
	c := w.save.Slots[k]
	c.Inventory.Chime = 1
	w.save.Slots[k] = c
	requireOffers(k, 3)
	reject(t, w, k, "sell", "chime")
	issue(t, w, k, "complete", "measure")
	requireOffers(k, 6)
	requireOffers(p, 3)
	c = w.save.Slots[k]
	want := map[string]int{"board": 3, "rivets": 3, "cloth": 4, "chime": 9, "plate": 5, "bellwork": 22}
	for _, o := range c.townCounter().Offers {
		if o.Price != want[o.ID] || o.Side != "sell" {
			t.Fatal(o)
		}
		delete(want, o.ID)
		if _, exists := nella.listing(o.Side, o.ID); exists {
			t.Fatal("ambiguous order", o.ID)
		}
		c.Inventory = Inventory{}
		*c.Inventory.stack(o.ID) = 1
		c.Tile = Tile{8, 5}
		if _, err := c.exchange("sell", o.ID); err == nil {
			t.Fatal("sold at the wrong shop")
		}
		c.Tile = Tile{47, 10}
		c.Inventory.Marks = MaxStack - o.Price + 1
		before := c.Inventory
		if _, err := c.exchange("sell", o.ID); err == nil || c.Inventory != before {
			t.Fatal("purse overflow")
		}
		c.Inventory.Marks--
		if sale, err := c.exchange("sell", o.ID); err != nil || c.Inventory != (Inventory{Marks: MaxStack}) || sale.Price != o.Price {
			t.Fatal(err, c.Inventory)
		}
	}
	if len(want) != 0 {
		t.Fatal(want)
	}
	if tamsin.Tile.open() {
		t.Fatal("counter in street")
	}
	for _, n := range tamsin.Tile.neighbors() {
		if n.open() != (n == (Tile{47, 10})) {
			t.Fatal("shop access", n)
		}
	}
}

func TestTamsinTripAndRollback(t *testing.T) {
	w := memory(t)
	k := enter(t, w, "Fern")
	c := w.save.Slots[k]
	c.Inventory.Board = 2
	w.save.Slots[k] = c
	reject(t, w, k, "buy", "board")
	issue(t, w, k, "sell", "board")
	steps(t, w, 6)
	issue(t, w, k, "stop", "")
	steps(t, w, 50)
	if w.save.Slots[k].Inventory != c.Inventory {
		t.Fatal("cancelled order")
	}
	issue(t, w, k, "sell", "board")
	steps(t, w, 1)
	w.Leave(k)
	enter(t, w, "Fern")
	steps(t, w, 50)
	if w.save.Slots[k].Inventory != c.Inventory {
		t.Fatal("offline sale")
	}
	issue(t, w, k, "sell", "board")
	steps(t, w, len(w.active[k].path))
	if now := w.save.Slots[k]; now.Tile != (Tile{47, 10}) || now.Inventory != c.Inventory {
		t.Fatal("wrong service tile")
	}
	commit := w.commit
	w.commit = func(Save) error { return errors.New("disk") }
	if _, err := w.Advance(epoch); !errors.Is(err, ErrStorage) || w.save.Slots[k].Inventory != c.Inventory || w.Snapshot(k, epoch).MerchantReceipt != nil {
		t.Fatal("failed payment")
	}
	w.commit = commit
	// Switch from selling a board to a different shop, then return
	// before any step resolves. Only the last order can settle.
	item := w.save.Slots[k]
	item.Inventory.Dust = 1
	w.save.Slots[k] = item
	issue(t, w, k, "sell", "board")
	issue(t, w, k, "sell", "dust")
	if len(w.active[k].path) == 0 {
		t.Fatal("wrong counter")
	}
	for range 3 {
		issue(t, w, k, "sell", "board")
	}
	steps(t, w, 5)
	if got := w.save.Slots[k]; got.Inventory != (Inventory{Board: 1, Dust: 1, Marks: 3}) || got.XP != (XP{}) || len(got.Quests) != 0 {
		t.Fatal("duplicate sale or side effects", got)
	}
}
