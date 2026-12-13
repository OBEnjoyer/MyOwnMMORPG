package main

import (
	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
	"path/filepath"
	"testing"
)

func TestGatherUpgradeDisconnectAndRestart(t *testing.T) {
	path := filepath.Join(t.TempDir(), "old.db")
	db, _, err := openVillage(path)
	if err != nil {
		t.Fatal(err)
	}
	err = db.Update(func(tx *bolt.Tx) error {
		return tx.Bucket(bucket).Put(key, []byte(`{
    "version":6,
    "slots":{
      "fern":{"name":"Fern","x":18,"y":5,"inventory":{"skiff":1},"equipped":"badge",
        "xp":{"woodcutting":20,"mining":20,"crafting":10,"boatbuilding":30},
        "quests":{"frame":{"status":"complete","counts":{"tree":1,"rock":1}},
          "survey":{"status":"active","counts":{"fish":1}}}},
      "milo":{"name":"Milo","x":19,"y":13},
      "ida":{"name":"Ida","x":17,"y":12},
      "ash":{"name":"Ash","x":6,"y":10}
    },
    "ready_at":{"r1":4102444800000},"reed_ready_at":4102444800000,
    "contributors":{"board":"fern","chime":"milo","rivets":"fern","bellwork":"fern"}
  }`))
	})
	db.Close()
	if err != nil {
		t.Fatal(err)
	}
	url, end := village(t, path)
	a, b := dial(t, url), dial(t, url)
	old := a.hello("fern")
	if old.Players[0].Tile != (game.Tile{X: 19, Y: 5}) || old.Players[0].Equipped != "badge" || old.Inventory.Skiff != 1 ||
		old.Quests[0].Status != "complete" || old.Quests[1].Objectives[0].Current != 1 || !old.Project.Complete || old.Project.Parts[3].Contributor != "Milo" ||
		old.Nodes[3].Ready || old.Encounter.Phase != "rest" || old.Workshop.HarvestBonus != 0 {
		t.Fatal("migration", old.Players, old.Project, old.Quests)
	}
	unskilled := b.hello("Milo")
	if unskilled.Nodes[6].Steps != 16 || old.Nodes[6].Steps != 15 || old.Nodes[6].XP != 25 || old.Nodes[6].Level != 2 {
		t.Fatal("incorrect tier metadata")
	}
	b.send(`{"type":"gather","id":"t4"}`)
	b.until(func(r response) bool { return r.Code == "invalid" })
	a.send(`{"type":"gather","id":"t4","steps":1}`)
	a.until(func(r response) bool { return r.Code == "invalid" })
	a.send(`{"type":"gather","id":"t4"}`)
	b.until(func(r response) bool {
		p := r.Players[0]
		return p.Gather != nil && p.Gather.Elapsed >= 2 && p.Gather.Steps == 15 && p.Gather.Skill == "woodcutting"
	})
	a.conn.CloseNow()
	b.until(func(r response) bool { return len(r.Players) == 1 })
	a = dial(t, url)
	resumed := a.hello("Fern")
	if resumed.Inventory.Willow != 0 || resumed.XP.Woodcutting != 20 || resumed.Players[0].Gather != nil || !resumed.Nodes[6].Ready {
		t.Fatal("phantom work after disconnect")
	}
	a.send(`{"type":"gather","id":"t4"}`)
	a.until(func(r response) bool { return r.Inventory.Willow == 1 })
	a.conn.CloseNow()
	b.conn.CloseNow()
	end()
	url, _ = village(t, path)
	a = dial(t, url)
	saved := a.hello("FERN")
	if saved.XP.Woodcutting != 45 || saved.Inventory.Willow != 1 || saved.Nodes[6].Ready || saved.Quests[1].Objectives[0].Current != 1 || !saved.Project.Complete {
		t.Fatal(saved.Inventory, saved.XP, saved.Project)
	}
	a.send(`{"type":"complete","id":"frame"}`)
	a.until(func(r response) bool { return r.Code == "invalid" })
}
