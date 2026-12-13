package main

import (
	bolt "go.etcd.io/bbolt"
	"path/filepath"
	"testing"
)

func TestMigrateCraftEquipAndRestart(t *testing.T) {
	path := filepath.Join(t.TempDir(), "village.db")
	s, _, err := openVillage(path)
	if err != nil {
		t.Fatal(err)
	}
	err = s.Update(func(tx *bolt.Tx) error {
		return tx.Bucket(bucket).Put(key, []byte(`{"version":1,"slots":{"fern":{"name":"Fern","x":8,"y":8,"inventory":{"wood":1,"ore":1},"xp":{"woodcutting":10,"mining":10}}},"ready_at":{}}`))
	})
	s.Close()
	if err != nil {
		t.Fatal(err)
	}
	url, end := village(t, path)
	c := dial(t, url)
	old := c.hello("Fern")
	if old.Inventory.Wood != 1 || old.Inventory.Ore != 1 || old.XP.Mining != 10 || old.Players[0].X != 8 || old.Workshop.Recipe != "badge" {
		t.Fatal(old)
	}
	c.send(`{"type":"craft","id":"badge"}`)
	c.send(`{"type":"craft","id":"badge"}`)
	made := c.until(func(r response) bool { return r.Inventory.Badge == 1 })
	if made.XP.Crafting != 20 || made.Inventory.Wood != 0 || made.Inventory.Ore != 0 || made.Players[0].Tile != made.Workshop.Tile {
		t.Fatal(made)
	}
	c.send(`{"type":"equip","id":"badge"}`)
	c.until(func(r response) bool { return r.Players[0].Equipped == "badge" && r.Inventory.Badge == 0 })
	c.conn.CloseNow()
	end()
	url, _ = village(t, path)
	resumed := dial(t, url)
	after := resumed.hello("Fern")
	if after.Players[0].Equipped != "badge" || after.Inventory.Badge != 0 || after.XP != made.XP {
		t.Fatal(after)
	}
	resumed.send(`{"type":"craft","id":"badge"}`)
	resumed.until(func(r response) bool { return r.Code == "invalid" })
	resumed.send(`{"type":"unequip","id":"badge"}`)
	resumed.until(func(r response) bool { return r.Players[0].Equipped == "" && r.Inventory.Badge == 1 })
}
