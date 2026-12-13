package main

import (
	"path/filepath"
	"reflect"
	"testing"

	bolt "go.etcd.io/bbolt"
)

func TestProjectUpgradeTwoPlayersAndRestart(t *testing.T) {
	path := filepath.Join(t.TempDir(), "village.db")
	db, _, err := openVillage(path)
	if err != nil {
		t.Fatal(err)
	}
	err = db.Update(func(tx *bolt.Tx) error {
		return tx.Bucket(bucket).Put(key, []byte(`{
   "version":5,"slots":{
    "fern":{"name":"Fern","x":10,"y":8,"inventory":{"board":2,"rivets":1,"skiff":1},"xp":{"boatbuilding":30}},
    "milo":{"name":"Milo","x":13,"y":9,"inventory":{"bellwork":1,"chime":1},"xp":{"restoration":25,"harmony":25}}
   },"ready_at":{}
  }`))
	})
	db.Close()
	if err != nil {
		t.Fatal(err)
	}
	url, end := village(t, path)
	fern, milo := dial(t, url), dial(t, url)
	old := fern.hello("Fern")
	milo.hello("Milo")
	if old.Project.ID != "ferry_bell" || old.Project.X != 14 || old.Project.Y != 8 || len(old.Project.Parts) != 4 || old.Project.Complete || old.Inventory.Skiff != 1 {
		t.Fatal(old.Project, old.Inventory)
	}
	fern.send(`{"type":"contribute","id":"board","contributor":"Milo"}`)
	fern.until(func(r response) bool { return r.Code == "invalid" })
	fern.send(`{"type":"contribute","id":"board"}`)
	a := fern.until(func(r response) bool { return r.Inventory.Board == 1 })
	if a.Project.Parts[0].Contributor != "Fern" || a.Players[0].Tile != a.Project.Tile {
		t.Fatal(a.Project, a.Players)
	}
	milo.until(func(r response) bool { return r.Project.Parts[0].Contributor == "Fern" })
	fern.send(`{"type":"contribute","id":"board"}`)
	fern.until(func(r response) bool { return r.Code == "invalid" })
	fern.send(`{"type":"contribute","id":"rivets"}`)
	milo.send(`{"type":"contribute","id":"bellwork"}`)
	milo.until(func(r response) bool { return r.Project.Parts[1].Contributor == "Fern" && r.Inventory.Bellwork == 0 })
	milo.send(`{"type":"contribute","id":"chime"}`)
	done := milo.until(func(r response) bool { return r.Project.Complete })
	seen := fern.until(func(r response) bool { return r.Project.Complete })
	if !reflect.DeepEqual(done.Project, seen.Project) || done.Inventory.Chime != 0 || seen.Inventory.Rivets != 0 || seen.Inventory.Board != 1 {
		t.Fatal(done.Project, seen.Project)
	}
	fern.conn.CloseNow()
	milo.conn.CloseNow()
	end()
	url, _ = village(t, path)
	fern = dial(t, url)
	restored := fern.hello("fern")
	if !reflect.DeepEqual(done.Project, restored.Project) || restored.XP.Boatbuilding != 30 || restored.Inventory != seen.Inventory {
		t.Fatal(restored.Project, restored.Inventory)
	}
	fern.send(`{"type":"contribute","id":"board"}`)
	fern.until(func(r response) bool { return r.Code == "invalid" })
	late := dial(t, url).hello("Late")
	if !reflect.DeepEqual(late.Project, done.Project) {
		t.Fatal(late.Project)
	}
}
