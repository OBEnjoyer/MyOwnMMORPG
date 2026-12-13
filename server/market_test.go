package main

import (
	"path/filepath"
	"testing"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

func requireMerchantReceipt(t *testing.T, owner, peer response, merchant, side, id string, price int) {
	t.Helper()
	want := game.MerchantReceipt{Merchant: merchant, Side: side, Item: id, Price: price, Tick: owner.Tick}
	if owner.MerchantReceipt == nil || *owner.MerchantReceipt != want || peer.MerchantReceipt != nil {
		t.Fatalf("private receipt got %+v, want %+v, peer %+v", owner.MerchantReceipt, want, peer.MerchantReceipt)
	}
}

func TestMerchantSocketsMigrationAndRestart(t *testing.T) {
	path := filepath.Join(t.TempDir(), "village.db")
	db, _, err := openVillage(path)
	if err != nil {
		t.Fatal(err)
	}
	err = db.Update(func(tx *bolt.Tx) error {
		return tx.Bucket(bucket).Put(key, []byte(`{"version":11,"slots":{"fern":{"name":"Fern","x":8,"y":4,"inventory":{"dust":2,"peat":1},"equipped":"badge","xp":{"magic":10},"happenings":{"practice":2}}},"friends":{},"ready_at":{},"contributors":{},"monster_ready_at":{}}`))
	})
	db.Close()
	if err != nil {
		t.Fatal(err)
	}
	url, stop := village(t, path)
	a, b := dial(t, url), dial(t, url)
	first := a.hello("Fern")
	seen := b.hello("Pip")
	paired := a.withObserver(b, &seen)
	if first.Merchant.ID != "nella" || first.Players[0].Tile == first.Merchant.Tile || first.Merchant.Tile != (game.Tile{X: 8, Y: 4}) ||
		first.Inventory.Marks != 0 || len(first.Merchant.Offers) < 5 || first.Players[0].Equipped != "badge" {
		t.Fatal("incomplete upgrade", first.Merchant)
	}
	for _, bad := range []string{
		`{"type":"move","x":8,"y":4}`,
		`{"type":"sell","id":"dust","price":9999}`,
		`{"type":"sell","id":"dust","amount":-1}`,
		`{"type":"sell","id":"marks"}`,
		`{"type":"buy","id":"reed_staff"}`,
		`{"type":"buy","id":"dust"}`,
	} {
		a.send(bad)
		a.until(func(r response) bool { return r.Code == "invalid" })
	}
	a.send(`{"type":"move","x":13,"y":8}`)
	paired(func(r response) bool { return len(r.Players) == 2 && r.Players[0].X == 13 && r.Players[0].Y == 8 })
	a.send(`{"type":"sell","id":"peat"}`)
	sold := paired(func(r response) bool { return r.Inventory.Marks == 7 && r.Inventory.Peat == 0 })
	requireMerchantReceipt(t, sold, seen, "nella", "sell", "peat", 7)
	for _, want := range []int{10, 13} {
		a.send(`{"type":"sell","id":"dust"}`)
		sold = paired(func(r response) bool { return r.Inventory.Marks == want })
		requireMerchantReceipt(t, sold, seen, "nella", "sell", "dust", 3)
	}
	a.send(`{"type":"buy","id":"reed_staff"}`)
	bought := paired(func(r response) bool { return r.Inventory.ReedStaff == 1 && r.Inventory.Marks == 1 })
	requireMerchantReceipt(t, bought, seen, "nella", "buy", "reed_staff", 12)
	a.send(`{"type":"equip","id":"reed_staff"}`)
	own := paired(func(r response) bool { return r.Players[0].Gear.Hand == "reed_staff" })
	if own.Inventory.ReedStaff != 0 || own.Inventory.Marks != 1 || own.Inventory.Dust != 0 || own.Players[0].Gear.Trinket != "badge" ||
		seen.Players[0].Gear != own.Players[0].Gear || seen.Inventory != (game.Inventory{}) || seen.Players[1].Gear.Hand != "" {
		t.Fatal("currency or ownership changed for wrong player")
	}
	a.conn.CloseNow()
	b.conn.CloseNow()
	stop()
	url, _ = village(t, path)
	a = dial(t, url)
	restored := a.hello("Fern")
	if restored.MerchantReceipt != nil || restored.Inventory != own.Inventory || restored.Players[0].Gear != own.Players[0].Gear || restored.XP.Magic != 10 {
		t.Fatal("gear, currency or skill lost across restart")
	}
	a.send(`{"type":"unequip","id":"reed_staff"}`)
	a.until(func(r response) bool { return r.Players[0].Gear.Hand == "" && r.Inventory.ReedStaff == 1 })
}
