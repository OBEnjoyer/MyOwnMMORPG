package main

import (
	"encoding/json"
	"path/filepath"
	"testing"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

func TestEventOneRewardAcrossRestart(t *testing.T) {
	path := filepath.Join(t.TempDir(), "fair.db")
	db, _, err := openVillage(path)
	if err != nil {
		t.Fatal(err)
	}
	err = db.Update(func(tx *bolt.Tx) error {
		return tx.Bucket(bucket).Put(key, []byte(`{"version":10,"slots":{"fern":{"name":"Fern","x":10,"y":8,"inventory":{"dust":3}}},"friends":{},"ready_at":{},"contributors":{},"monster_ready_at":{}}`))
	})
	db.Close()
	if err != nil {
		t.Fatal(err)
	}
	url, stop := village(t, path)
	a := dial(t, url)
	s := a.hello("Fern")
	if s.Event != nil || s.Inventory.Dust != 3 {
		t.Fatal("bad migration")
	}
	for n, id := range []string{"t1", "r1", "t2", "r2", "t3", "r3", "pool"} {
		action := "gather"
		if id == "pool" {
			action = "fish"
		}
		a.send(`{"type":"` + action + `","id":"` + id + `"}`)
		s = a.until(func(r response) bool { return r.XP.Woodcutting+r.XP.Mining+r.XP.Fishing == (n+1)*game.HarvestXP })
		if s.Event != nil {
			if n < 2 {
				t.Fatal("unexpected early event")
			}
			break
		}
	}
	if s.Event == nil {
		t.Fatal("event never appeared")
	}
	b := dial(t, url)
	if b.hello("Pip").Event != nil {
		t.Fatal("shared event")
	}
	a.conn.CloseNow()
	b.conn.CloseNow()
	stop()
	url, stop = village(t, path)
	a = dial(t, url)
	if r := a.hello("Fern"); r.Event == nil || *r.Event != *s.Event {
		t.Fatal("offer lost on restart")
	}
	a.send(`{"type":"event_accept","id":"` + s.Event.ID + `","item":"heartwood"}`)
	a.until(func(r response) bool { return r.Code == "invalid" })
	a.send(`{"type":"accept","id":"frame"}`)
	a.until(func(r response) bool { return r.Quests[0].Status == "active" })
	accept := `{"type":"event_accept","id":"` + s.Event.ID + `"}`
	a.send(accept)
	a.send(accept)
	a.until(func(r response) bool { return r.Code == "invalid" })
	paid := a.until(func(r response) bool { return r.Event == nil && r.Type == "state" })
	delta := paid.Inventory.Wood - s.Inventory.Wood + paid.Inventory.Ore - s.Inventory.Ore + paid.Inventory.Fish - s.Inventory.Fish + paid.Inventory.Herbs - s.Inventory.Herbs
	if delta != 1 || paid.Inventory.Dust != 3 || paid.XP != s.XP || paid.Quests[0].Objectives[0].Current != 0 || paid.Quests[0].Objectives[1].Current != 0 {
		t.Fatal("duplicate or missing item, XP or story change")
	}
	a.conn.CloseNow()
	stop()
	url, _ = village(t, path)
	a = dial(t, url)
	if r := a.hello("Fern"); r.Event != nil || r.Inventory != paid.Inventory {
		t.Fatal("missed event transaction")
	}
	a.send(accept)
	a.until(func(r response) bool { return r.Code == "invalid" })
}

func TestEventDismissedAcrossRestart(t *testing.T) {
	path := filepath.Join(t.TempDir(), "fair.db")
	db, _, err := openVillage(path)
	if err != nil {
		t.Fatal(err)
	}
	s := game.NewSave()
	s.Slots["fern"] = game.Character{Name: "Fern", Tile: game.Tile{X: 10, Y: 8}, Happenings: game.Happenings{Sequence: 7, Story: "float", Item: "wood"}}
	if err := db.commit(s); err != nil {
		t.Fatal(err)
	}
	db.Close()
	url, stop := village(t, path)
	a := dial(t, url)
	offer := a.hello("Fern").Event
	if offer == nil {
		t.Fatal("missing offer")
	}
	data, _ := json.Marshal(map[string]string{"type": "event_dismiss", "id": offer.ID})
	a.send(string(data))
	a.until(func(r response) bool { return r.Event == nil })
	a.conn.CloseNow()
	stop()
	url, _ = village(t, path)
	a = dial(t, url)
	if r := a.hello("Fern"); r.Event != nil || r.Inventory.Wood != 0 {
		t.Fatal("dismissal not retained")
	}
}
