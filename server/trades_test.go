package main

import (
	"path/filepath"
	"testing"

	bolt "go.etcd.io/bbolt"
)

func TestTradeUpgradePreservesCompletedAndActiveQuests(t *testing.T) {
	path := filepath.Join(t.TempDir(), "world.db")
	db, _, err := openVillage(path)
	if err != nil {
		t.Fatal(err)
	}
	err = db.Update(func(tx *bolt.Tx) error {
		return tx.Bucket(bucket).Put(key, []byte(`{
   "version":4,
   "slots":{"fern":{
    "name":"Fern","x":10,"y":8,"inventory":{"fish":2,"herbs":2,"badge":0},
    "xp":{"woodcutting":20,"mining":20,"crafting":10,"foraging":10},
    "equipped":"badge",
    "quests":{"frame":{"status":"complete","counts":{"tree":1,"rock":1}},
    "survey":{"status":"active","counts":{"forage":1}}}
   }},
   "ready_at":{},"reed_ready_at":0
  }`))
	})
	db.Close()
	if err != nil {
		t.Fatal(err)
	}
	url, end := village(t, path)
	c := dial(t, url)
	old := c.hello("Fern")
	if old.Quests[0].Status != "complete" || old.Quests[1].Status != "active" ||
		old.Quests[1].Objectives[1].Current != 1 || old.XP.Woodcutting != 20 || old.Players[0].Equipped != "badge" ||
		len(old.Skills) != 15 || len(old.Recipes) != 9 {
		t.Fatal(old)
	}
	c.send(`{"type":"accept","id":"frame"}`)
	c.until(func(r response) bool { return r.Code == "invalid" })
	c.send(`{"type":"complete","id":"frame"}`)
	c.until(func(r response) bool { return r.Code == "invalid" })
	c.send(`{"type":"craft","id":"stew","xp":50}`)
	c.until(func(r response) bool { return r.Code == "invalid" })
	for n := 1; n <= 2; n++ {
		c.send(`{"type":"craft","id":"stew"}`)
		state := c.until(func(r response) bool { return r.Inventory.Stew == n })
		if state.Inventory.Fish != 2-n || state.Inventory.Herbs != 2-n || state.XP.Cooking != 15*n ||
			state.XP.Crafting != 10 || state.XP.Foraging != 10 {
			t.Fatal(state)
		}
	}
	c.conn.CloseNow()
	end()
	url, _ = village(t, path)
	c = dial(t, url)
	s := c.hello("fern")
	if s.Inventory.Stew != 2 || s.XP.Cooking != 30 || s.XP.Mining != 20 || s.Quests[0].Status != "complete" ||
		s.Quests[1].Objectives[1].Current != 1 || s.Recipes[0].Steps != 5 {
		t.Fatal(s)
	}
	c.send(`{"type":"craft","id":"stew"}`)
	c.until(func(r response) bool { return r.Code == "invalid" })
}
