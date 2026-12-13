package main

import (
	"encoding/json"
	"fmt"
	"path/filepath"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

func earnMillraceAccess(t *testing.T, w *game.World) {
	t.Helper()
	earnColourSamples(t, w)
	k, err := w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	defer w.Leave(k)
	if err := w.Order(k, game.Command{Type: "complete", ID: "colours"}, time.Now()); err != nil {
		t.Fatal(err)
	}
}

func TestMillraceV28(t *testing.T) {
	for _, accounts := range []bool{false, true} {
		t.Run(fmt.Sprintf("account=%t", accounts), func(t *testing.T) {
			path := filepath.Join(t.TempDir(), "millrace.db")
			launch := economyVillage(t, path, accounts)
			db, w, err := openStore(path, accounts)
			if err != nil {
				t.Fatal(err)
			}
			t.Cleanup(func() { db.Close() })
			earnMillraceAccess(t, w)
			if err := db.Update(func(tx *bolt.Tx) error {
				b := tx.Bucket(db.village)
				var old game.Save
				if err := json.Unmarshal(b.Get(key), &old); err != nil {
					return err
				}
				old.Version = 28
				data, err := json.Marshal(old)
				if err != nil {
					return err
				}
				return b.Put(key, data)
			}); err != nil {
				t.Fatal(err)
			}
			if err := db.Close(); err != nil {
				t.Fatal(err)
			}
			join, stop := launch()
			f, first := join("Fern")
			p, seen := join("Pip")
			pair := f.withObserver(p, &seen)
			if len(first.Quests) != 11 || first.Quests[10].ID != "millrace" || first.Quests[10].Status != "available" || first.Quests[5].Status != "complete" || !first.Monsters[4].Locked || seen.Quests[10].Status != "locked" {
				t.Fatal("wrong migration")
			}
			f.send(`{"type":"accept","id":"millrace"}`)
			pair(func(s response) bool {
				return s.Type == "state" && len(s.Quests) == 11 && s.Quests[10].Status == "active"
			})
			for _, bad := range []string{`{"type":"engage","id":"racehob"}`, `{"type":"complete","id":"millrace"}`, `{"type":"complete","id":"millrace","den":1}`} {
				f.send(bad)
				pair(func(s response) bool { return s.Code == "invalid" })
			}
			f.send(`{"type":"move","x":14,"y":1}`)
			found := pair(func(s response) bool { return s.Type == "state" && s.Players[0].Tile == (game.Tile{X: 14, Y: 1}) })
			if found.Quests[10].Objectives[0].Current != 1 || found.XP != first.XP {
				t.Fatal("thread")
			}
			if found.Monsters[4].Locked {
				f.send(`{"type":"fish","id":"pool2"}`)
				found = pair(func(s response) bool { return s.Type == "state" && !s.Monsters[4].Locked })
				if found.Inventory.Perch != first.Inventory.Perch+1 || found.XP.Fishing != first.XP.Fishing+25 {
					t.Fatal("day fishing")
				}
			}
			if found.Quests[10].Objectives[1].Current != 1 || !seen.Monsters[4].Locked {
				t.Fatal("discovery")
			}
			f.conn.CloseNow()
			p.conn.CloseNow()
			stop()
			join, stop = launch()
			f, back := join("Fern")
			p, seen = join("Pip")
			pair = f.withObserver(p, &seen)
			if back.Monsters[4].Locked || back.XP != found.XP || back.Inventory != found.Inventory || !seen.Monsters[4].Locked {
				t.Fatal("lost gate")
			}
			p.send(`{"type":"engage","id":"racehob"}`)
			p.until(func(s response) bool { return s.Code == "invalid" })
			f.send(`{"type":"engage","id":"racehob"}`)
			row := pair(func(s response) bool { return s.Type == "state" && s.Monsters[4].Phase == "duel" })
			for n := 0; n < 120 && row.Monsters[4].Phase == "duel"; n++ {
				m := row.Monsters[4]
				// Use Spark between warnings. The accelerated village still enforces the real command limit.
				if m.Recovery == 0 && !m.Guarding {
					if m.PulseIn <= m.GuardSteps {
						f.send(`{"type":"technique","id":"ward"}`)
					} else {
						f.send(`{"type":"technique","id":"spark"}`)
					}
				}
				row = pair(func(s response) bool { return s.Type == "state" && s.Tick > row.Tick })
			}
			practice := found.XP
			practice.Magic += 20
			practice.Defence += 20
			if row.Monsters[4].Phase != "rest" || row.XP != practice || row.Inventory.Perch != found.Inventory.Perch+1 || seen.XP != (game.XP{}) || seen.Inventory != (game.Inventory{}) || !seen.Monsters[4].Locked || row.Quests[10].Objectives[2].Current != 1 {
				t.Fatal("win", row.XP, practice)
			}
			f.send(`{"type":"complete","id":"millrace"}`)
			done := pair(func(s response) bool {
				return s.Type == "state" && len(s.Quests) == 11 && s.Quests[10].Status == "complete"
			})
			xp := practice
			xp.Defence += 35
			xp.Attack += 20
			xp.Fishing += 25
			if done.XP != xp || done.Inventory != row.Inventory || seen.Quests[10].Status != "locked" {
				t.Fatal("settlement")
			}
			f.conn.CloseNow()
			p.conn.CloseNow()
			stop()
			join, stop = launch()
			f, back = join("Fern")
			for _, cmd := range []string{"complete", "accept", "claim"} {
				f.send(`{"type":"` + cmd + `","id":"millrace"}`)
				f.until(func(s response) bool { return s.Code == "invalid" })
			}
			last := f.until(func(s response) bool { return s.Type == "state" })
			if back.XP != xp || last.XP != xp || last.Inventory != done.Inventory || last.Quests[10].Status != "complete" || last.Monsters[4].Locked || len(last.Impacts) > 0 {
				t.Fatal("replay or relock")
			}
			f.conn.CloseNow()
			stop()
		})
	}
}
