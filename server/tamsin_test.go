package main

import (
	"path/filepath"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
)

// Finish the four tasks, but keep the reward and new offers locked.
// The player at the tower still has to claim the story in the journal.
func earnTowerGoods(t *testing.T, w *game.World) {
	t.Helper()
	earnMeasureSupplies(t, w)
	k, err := w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	defer w.Leave(k)
	now := time.Now().Add(-30 * time.Minute)
	for _, cmd := range []game.Command{
		{Type: "accept", ID: "measure"},
		{Type: "craft", ID: "board"}, {Type: "craft", ID: "rivets"},
		{Type: "gather", ID: "t1"}, {Type: "gather", ID: "r1"},
		{Type: "craft", ID: "inlay"}, {Type: "craft", ID: "plate"},
		{Type: "move", Tile: game.Tile{X: 41, Y: 11}},
	} {
		if err := w.Order(k, cmd, now); err != nil {
			t.Fatal(err)
		}
		for range 64 {
			now = now.Add(game.Step)
			if notices, err := w.Advance(now); err != nil || len(notices) > 0 {
				t.Fatal(err, notices)
			}
		}
		if event := w.Snapshot(k, now).Event; event != nil {
			if err := w.Order(k, game.Command{Type: "event_dismiss", ID: event.ID}, now); err != nil {
				t.Fatal(err)
			}
		}
	}
	s := w.Snapshot(k, now)
	if s.Inventory != (game.Inventory{Board: 1, Rivets: 1, Plate: 1}) || s.Quests[9].Status != "active" || len(s.OtherMerchants[0].Offers) != 3 {
		t.Fatal("tower supplies", s.Inventory)
	}
}

func TestTamsinPrivatePricesAndSettlement(t *testing.T) {
	for _, accounts := range []bool{false, true} {
		path := filepath.Join(t.TempDir(), "orders.db")
		launch := economyVillage(t, path, accounts)
		db, w, err := openStore(path, accounts)
		if err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { db.Close() })
		earnTowerGoods(t, w)
		if err = db.Close(); err != nil {
			t.Fatal(err)
		}
		join, stop := launch()
		fern, first := join("Fern")
		pip, other := join("Pip")
		pair := fern.withObserver(pip, &other)
		for _, msg := range []string{`{"type":"sell","id":"plate"}`, `{"type":"sell","id":"board","price":500}`, `{"type":"sell","id":"board","merchant":"nella"}`} {
			fern.send(msg)
			pair(func(r response) bool { return r.Code == "invalid" })
		}
		fern.send(`{"type":"complete","id":"measure"}`)
		done := pair(func(r response) bool { return r.Quests[9].Status == "complete" })
		if len(done.OtherMerchants[0].Offers) != 6 || len(other.OtherMerchants[0].Offers) != 3 || done.Inventory != first.Inventory {
			t.Fatal("crossed catalogues")
		}
		fern.send(`{"type":"sell","id":"rivets"}`)
		sold := pair(func(r response) bool { return r.Inventory.Marks > 0 })
		requireMerchantReceipt(t, sold, other, "tamsin", "sell", "rivets", 3)
		if sold.Inventory != (game.Inventory{Board: 1, Plate: 1, Marks: 3}) || sold.Players[0].Tile != (game.Tile{X: 47, Y: 10}) || sold.XP != done.XP {
			t.Fatal("ordered sale", sold.Inventory)
		}
		fern.send(`{"type":"sell","id":"plate"}`)
		sale := pair(func(r response) bool { return r.Inventory.Marks == 8 })
		requireMerchantReceipt(t, sale, other, "tamsin", "sell", "plate", 5)
		if sale.Inventory != (game.Inventory{Board: 1, Marks: 8}) || other.Inventory != (game.Inventory{}) || other.XP != (game.XP{}) || sale.XP != done.XP {
			t.Fatal("sale credited wrong player")
		}
		fern.conn.CloseNow()
		pip.conn.CloseNow()
		stop()
		join, stop = launch()
		fern, back := join("Fern")
		if back.MerchantReceipt != nil || len(back.OtherMerchants[0].Offers) != 6 || back.Inventory != sale.Inventory || back.XP != done.XP || back.Players[0].Tile != sale.Players[0].Tile {
			t.Fatal("lost sale")
		}
		fern.send(`{"type":"sell","id":"plate"}`)
		fern.until(func(r response) bool { return r.Code == "invalid" })
		fern.conn.CloseNow()
		stop()
	}
}
