package main

import (
	"path/filepath"
	"testing"
	"time"

	bolt "go.etcd.io/bbolt"
)

// Real pre-journal record, including worn gear and a resource cooldown.
func TestQuestMigrationReplayAndRestart(t *testing.T) {
	path := filepath.Join(t.TempDir(), "world.db")
	db, _, err := openVillage(path)
	if err != nil {
		t.Fatal(err)
	}
	err = db.Update(func(tx *bolt.Tx) error {
		return tx.Bucket(bucket).Put(key, []byte(`{"version":3,"slots":{"fern":{"name":"Fern","x":8,"y":7,"inventory":{"wood":3,"ore":1,"badge":0,"chime":1},"xp":{"woodcutting":30,"mining":10,"crafting":20,"harmony":25},"equipped":"badge"}},"ready_at":{"t3":4102444800000},"reed_ready_at":0}`))
	})
	db.Close()
	if err != nil {
		t.Fatal(err)
	}
	url, end := village(t, path)
	a, b := dial(t, url), dial(t, url)
	old := a.hello("FERN")
	if old.You != "Fern" || old.Players[0].Equipped != "badge" || old.Nodes[2].Ready || old.XP.Harmony != 25 ||
		old.Inventory.Wood != 3 || len(old.Quests) != 10 || len(old.Skills) != 19 || len(old.Activities) != 8 ||
		old.Quests[0].Status != "available" || old.Quests[1].Status != "locked" {
		t.Fatal(old)
	}
	other := b.hello("Pip")
	pair := a.withObserver(b, &other)
	a.send(`{"type":"accept","id":"frame"}`)
	pair(func(r response) bool { return r.Quests[0].Status == "active" })
	a.send(`{"type":"gather","id":"t1"}`)
	pair(func(r response) bool { return r.Quests[0].Objectives[0].Current == 1 })
	a.conn.CloseNow()
	other = b.until(func(r response) bool { return len(r.Players) == 1 })
	a = dial(t, url)
	active := a.hello("Fern")
	pair = a.withObserver(b, &other)
	if active.Quests[0].Status != "active" || active.Quests[0].Objectives[0].Current != 1 || active.XP.Woodcutting != 40 {
		t.Fatal(active)
	}
	a.send(`{"type":"gather","id":"r1"}`)
	pair(func(r response) bool { return r.Quests[0].Objectives[1].Current == 1 })
	a.send(`{"type":"complete","id":"frame","rewards":{"mining":500}}`)
	a.until(func(r response) bool { return r.Code == "invalid" })
	for range 2 {
		a.send(`{"type":"complete","id":"frame"}`)
	}
	a.until(func(r response) bool { return r.Code == "invalid" })
	complete := pair(func(r response) bool { return r.Quests[0].Status == "complete" })
	if complete.XP.Woodcutting != 50 || complete.XP.Mining != 30 || complete.XP.Crafting != 30 || complete.Quests[1].Status != "available" {
		t.Fatal(complete)
	}
	if other.Tick < complete.Tick || other.Quests[0].Status != "available" || other.XP.Crafting != 0 {
		t.Fatal("other player received award")
	}
	a.conn.CloseNow()
	b.conn.CloseNow()
	end()
	url, _ = village(t, path)
	a = dial(t, url)
	reloaded := a.hello("fern")
	if reloaded.XP != complete.XP || reloaded.Inventory != complete.Inventory || reloaded.Quests[0].Status != "complete" {
		t.Fatal("journal lost on restart")
	}
	for _, msg := range []string{`{"type":"accept","id":"frame"}`, `{"type":"complete","id":"frame"}`, `{"type":"claim","id":"frame"}`} {
		a.send(msg)
		a.until(func(r response) bool { return r.Code == "invalid" })
	}
	a.send(`{"type":"accept","id":"survey"}`)
	a.send(`{"type":"fish","id":"pool"}`)
	fished := a.until(func(r response) bool { return r.Inventory.Fish == 1 })
	if fished.XP.Crafting != complete.XP.Crafting || fished.XP.Fishing != 10 || fished.Activities[0].Ready {
		t.Fatal(fished)
	}
	a.send(`{"type":"forage","id":"herbs"}`)
	a.until(func(r response) bool { return r.Inventory.Herbs == 1 })
	a.send(`{"type":"complete","id":"survey"}`)
	survey := a.until(func(r response) bool { return r.Quests[1].Status == "complete" })
	if survey.XP.Fishing != 25 || survey.XP.Foraging != 25 || survey.Quests[2].Status != "available" {
		t.Fatal(survey)
	}
}

func TestJournalWriteFailureKeepsDatabase(t *testing.T) {
	path := filepath.Join(t.TempDir(), "world.db")
	db, w, err := openVillage(path)
	if err != nil {
		t.Fatal(err)
	}
	k, err := w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	accept, err := decode([]byte(`{"type":"accept","id":"frame"}`))
	if err != nil {
		t.Fatal(err)
	}
	if err := w.Order(k, accept, time.Now()); err != nil {
		t.Fatal(err)
	}
	for _, node := range []string{"t1", "r1"} {
		cmd, err := decode([]byte(`{"type":"gather","id":"` + node + `"}`))
		if err != nil {
			t.Fatal(err)
		}
		if err = w.Order(k, cmd, time.Now()); err != nil {
			t.Fatal(err)
		}
		for range 40 {
			if _, err = w.Advance(time.Now()); err != nil {
				t.Fatal(err)
			}
			if w.Snapshot(k, time.Now()).Players[0].Action == "idle" {
				break
			}
		}
	}
	before := w.Snapshot(k, time.Now())
	for _, goal := range before.Quests[0].Objectives {
		if goal.Current != goal.Required {
			t.Fatal("harvest did not finish", goal)
		}
	}
	if err = db.Close(); err != nil {
		t.Fatal(err)
	}
	complete, err := decode([]byte(`{"type":"complete","id":"frame"}`))
	if err != nil {
		t.Fatal(err)
	}
	if err = w.Order(k, complete, time.Now()); err == nil {
		t.Fatal("closed DB accepted write")
	}
	if interim := w.Snapshot(k, time.Now()); interim.XP != before.XP || interim.Quests[0].Status != "active" {
		t.Fatal("memory advanced")
	}
	db, w, err = openVillage(path)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	k, err = w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	restored := w.Snapshot(k, time.Now())
	if restored.XP != before.XP || restored.Quests[0].Status != "active" {
		t.Fatal("partial award survived restart")
	}
	if err = w.Order(k, complete, time.Now()); err != nil {
		t.Fatal(err)
	}
	if err = w.Order(k, complete, time.Now()); err == nil {
		t.Fatal("duplicate completion")
	}
}
