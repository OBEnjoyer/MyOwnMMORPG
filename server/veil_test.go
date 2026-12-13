package main

import (
	"encoding/json"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

// Resume exactly where the gate playthrough left off. Earn both gathering
// levels at production rates on the simulation clock before Godot joins.
func prepareVeilfin(t *testing.T, w *game.World) {
	t.Helper()
	earnLantern(t, w)
	k, err := w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	defer w.Leave(k)
	now := time.Now().Add(-20 * time.Minute)
	do := func(cmd game.Command) {
		t.Helper()
		if err := w.Order(k, cmd, now); err != nil {
			t.Fatal(cmd, err)
		}
		for range 80 {
			now = now.Add(game.Step)
			if msgs, err := w.Advance(now); err != nil || len(msgs) != 0 {
				t.Fatal(msgs, err)
			}
		}
		if e := w.Snapshot(k, now).Event; e != nil {
			if err := w.Order(k, game.Command{Type: "event_dismiss", ID: e.ID}, now); err != nil {
				t.Fatal(err)
			}
		}
	}
	do(game.Command{Type: "complete", ID: "lantern"})
	do(game.Command{Type: "accept", ID: "thread"})
	for range 3 {
		do(game.Command{Type: "fish", ID: "pool2"})
		do(game.Command{Type: "forage", ID: "herbs2"})
	}
	do(game.Command{Type: "fish", ID: "pool3"})
	do(game.Command{Type: "forage", ID: "herbs3"})
	do(game.Command{Type: "move", Tile: game.Tile{X: 29, Y: 4}})
	s := w.Snapshot(k, now)
	if s.Map.Region != "starwell" || s.Monsters[2].Locked || s.XP.Fishing != 145 || s.XP.Foraging != 145 ||
		s.Inventory.Dace != 1 || s.Inventory.Heather != 1 || s.Quests[4].Status != "active" {
		t.Fatal("bad fifth story start", s.Map, s.XP)
	}
	for i, o := range s.Quests[4].Objectives {
		if (i < 2) != (o.Current == 1) {
			t.Fatal("incorrect objective", o)
		}
	}
}

func TestVeilfinFromFreshCharacter(t *testing.T) {
	w, err := game.New(game.NewSave(), func(s game.Save) error { return s.Validate() })
	if err != nil {
		t.Fatal(err)
	}
	prepareVeilfin(t, w)
}

// Version 14 characters could stand on the mosaic. Check an actual
// database upgrade and play one fight entirely over the socket.
func TestVeilfinSocketMigration(t *testing.T) {
	path := filepath.Join(t.TempDir(), "ridge.db")
	db, w, err := openVillage(path)
	if err != nil {
		t.Fatal(err)
	}
	prepareVeilfin(t, w)
	err = db.Update(func(tx *bolt.Tx) error {
		b := tx.Bucket(bucket)
		var s game.Save
		if err := json.Unmarshal(b.Get(key), &s); err != nil {
			return err
		}
		c := s.Slots["fern"]
		c.Tile = game.Tile{X: 31, Y: 4}
		delete(c.Quests, "thread")
		s.Slots["fern"] = c
		s.Version = 14
		raw, err := json.Marshal(s)
		if err != nil {
			return err
		}
		return b.Put(key, raw)
	})
	db.Close()
	if err != nil {
		t.Fatal(err)
	}
	// The usual 15 ms simulation clock compresses a full duel into the
	// one-second input window. Run slower and keep the normal command cap.
	db, w, err = openVillage(path)
	if err != nil {
		t.Fatal(err)
	}
	h := newHub(w)
	ts := httptest.NewServer(h)
	url := "ws" + strings.TrimPrefix(ts.URL, "http") + "/ws"
	stop := runVillageAt(t, db, h, ts, 50*time.Millisecond)
	c := dial(t, url)
	r := c.hello("Fern")
	m := r.Monsters[2]
	if r.Players[0].Tile != (game.Tile{X: 32, Y: 4}) || m.Locked || m.Rhythm != "swell" || m.RareOneIn != 1250 || r.Quests[4].Status != "available" || !r.Map.Gate.Open {
		t.Fatal("migration", r.Map, m)
	}
	c.send(`{"type":"accept","id":"thread"}`)
	c.until(func(r response) bool { return r.Quests[4].Status == "active" })
	c.send(`{"type":"engage","id":"veil"}`)
	r = c.until(func(r response) bool { return r.Monsters[2].Opponent == "Fern" })
	sawRush := false
	for i := 0; i < 180 && r.Monsters[2].Phase == "duel"; i++ {
		m = r.Monsters[2]
		if m.Rhythm == "rush" && m.PulseSteps == 7 {
			sawRush = true
		}
		if r.Inventory.VeilScale != 0 || r.XP.Defence != 0 || r.XP.Magic != 0 {
			t.Fatal("premature award")
		}
		if m.Recovery == 0 {
			switch {
			case m.PulseIn <= m.GuardSteps && !m.Guarding:
				c.send(`{"type":"technique","id":"ward"}`)
			case m.PulseIn > m.GuardSteps:
				c.send(`{"type":"technique","id":"spark"}`)
			}
		}
		r = c.until(func(s response) bool { return s.Tick > r.Tick })
	}
	if !sawRush || r.Monsters[2].Phase != "rest" || r.XP.Magic != 45 || r.XP.Defence != 45 ||
		r.Inventory.VeilScale != 1 || r.Quests[4].Objectives[2].Current != 1 {
		t.Fatal("missing victory", r.Monsters[2], r.XP)
	}
	for _, i := range []int{0, 1} {
		if r.Quests[4].Objectives[i].Current != 0 {
			t.Fatal("retroactive gathering credit")
		}
	}
	c.conn.CloseNow()
	stop()
	url, _ = village(t, path)
	c = dial(t, url)
	back := c.hello("Fern")
	if back.XP != r.XP || back.Inventory != r.Inventory || back.Monsters[2].Phase != "rest" || back.Quests[4].Objectives[2].Current != 1 {
		t.Fatal("victory did not persist")
	}
}
