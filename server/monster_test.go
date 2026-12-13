package main

import (
	"path/filepath"
	"slices"
	"testing"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

func TestMonsterSocketMigrationAndRewards(t *testing.T) {
	path := filepath.Join(t.TempDir(), "encounters.db")
	db, _, err := openVillage(path)
	if err != nil {
		t.Fatal(err)
	}
	err = db.Update(func(tx *bolt.Tx) error {
		return tx.Bucket(bucket).Put(key, []byte(`{
    "version":7,
    "slots":{"fern":{"name":"Fern","x":3,"y":12,"inventory":{"willow":1},"equipped":"badge",
      "xp":{"woodcutting":45,"mining":20,"crafting":10},
      "quests":{"frame":{"status":"complete","counts":{"tree":1,"rock":1}}}}},
    "ready_at":{},"contributors":{"board":"fern"}
  }`))
	})
	db.Close()
	if err != nil {
		t.Fatal(err)
	}
	url, end := village(t, path)
	a, b := dial(t, url), dial(t, url)
	start := a.hello("Fern")
	b.hello("Milo")
	if len(start.Monsters) != 4 || !start.Monsters[3].Locked || start.Monsters[3].RareOneIn != 625 || !start.Monsters[2].Locked || start.Monsters[2].RareOneIn != 1250 || start.Monsters[0].RareOneIn != 100000 || start.Monsters[1].RareOneIn != 5000 ||
		start.Inventory.Willow != 1 || start.XP.Woodcutting != 45 || start.Quests[0].Status != "complete" ||
		start.Project.Parts[0].Contributor != "Fern" || start.Players[0].Equipped != "badge" {
		t.Fatal("incomplete migration", start.Monsters)
	}
	if start.Players[0].X != 4 || start.Players[0].Y != 12 {
		t.Fatal("did not relocate a character on a creature tile")
	}
	for _, bad := range []string{`{"type":"move","x":3,"y":12}`, `{"type":"move","x":18,"y":11}`, `{"type":"engage","id":"glimmer","hp":1}`, `{"type":"technique","id":"spark","rare":true}`, `{"type":"technique","id":"power"}`} {
		a.send(bad)
		a.until(func(r response) bool { return r.Code == "invalid" })
	}
	a.send(`{"type":"engage","id":"glimmer"}`)
	b.until(func(r response) bool { return r.Monsters[0].Opponent == "Fern" })
	b.send(`{"type":"technique","id":"quick"}`)
	b.until(func(r response) bool { return r.Code == "invalid" })
	// Four sparks against the starter monster. Each new move is issued
	// after the server acknowledges the preceding recovery window.
	for n := 0; n < 4; n++ {
		state := a.until(func(r response) bool {
			m := r.Monsters[0]
			return m.Phase == "duel" && m.HP == 12-3*n && m.Recovery == 0
		})
		if state.Players[0].MonsterID != "glimmer" || state.Inventory.Dust != 0 || state.XP.Magic != 0 {
			t.Fatal("early reward or unknown creature", state.Players)
		}
		a.send(`{"type":"technique","id":"spark"}`)
	}
	result := a.until(func(r response) bool { return r.Monsters[0].Phase == "rest" })
	if result.Inventory.Dust != 1 || result.XP.Magic != 10 || result.XP.Attack != 0 || result.Monsters[0].RestMS <= 0 {
		t.Fatal(result.Inventory, result.XP)
	}
	other := b.until(func(r response) bool { return r.Monsters[0].Phase == "rest" })
	last := game.Impact{Tick: result.Tick, Player: "Fern", MonsterID: "glimmer", Tile: game.Tile{X: 4, Y: 12}, Kind: "spark", Amount: 3, Final: true}
	if !slices.Equal(result.Impacts, []game.Impact{last}) || !slices.Equal(other.Impacts, result.Impacts) {
		t.Fatal("different finishing strikes", result.Impacts, other.Impacts)
	}
	if other.Inventory.Dust != 0 || other.XP.Magic != 0 {
		t.Fatal("shared loot", other)
	}
	a.conn.CloseNow()
	b.conn.CloseNow()
	end()
	url, _ = village(t, path)
	a = dial(t, url)
	restored := a.hello("fern")
	if len(restored.Impacts) != 0 || restored.Inventory != result.Inventory || restored.XP != result.XP || restored.Monsters[0].Phase != "rest" ||
		restored.Quests[0].Status != "complete" || restored.Project.Parts[0].Contributor != "Fern" {
		t.Fatal("missing victory after restart", restored)
	}
	a.send(`{"type":"engage","id":"glimmer"}`)
	a.until(func(r response) bool { return r.Code == "invalid" })
}
