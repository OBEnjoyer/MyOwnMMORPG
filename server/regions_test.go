package main

import (
	"crypto/rand"
	"path/filepath"
	"slices"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

// Earn the three earlier stories and the lantern objectives through normal
// orders. The live client still has to claim the reward and enter Starwell.
func earnLantern(t *testing.T, w *game.World) {
	t.Helper()
	k, err := w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	defer w.Leave(k)
	now := time.Now().Add(-time.Hour)
	order := func(kind, id string) {
		t.Helper()
		if err := w.Order(k, game.Command{Type: kind, ID: id}, now); err != nil {
			t.Fatalf("%s %s: %v", kind, id, err)
		}
	}
	advance := func(n int) {
		t.Helper()
		for range n {
			now = now.Add(game.Step)
			if notices, err := w.Advance(now); err != nil || len(notices) > 0 {
				t.Fatalf("advance: %v, %v", notices, err)
			}
		}
	}
	do := func(kind, id string) {
		t.Helper()
		order(kind, id)
		advance(64)
		if e := w.Snapshot(k, now).Event; e != nil {
			order("event_dismiss", e.ID)
		}
	}
	do("accept", "frame")
	do("gather", "t1")
	do("gather", "r1")
	do("complete", "frame")
	do("accept", "survey")
	do("fish", "pool")
	do("forage", "herbs")
	do("complete", "survey")
	do("craft", "badge")
	do("equip", "badge")
	do("accept", "echo")
	do("challenge", "reed")
	do("complete", "echo")
	do("accept", "lantern")
	for range 3 {
		do("gather", "t4")
		do("gather", "r4")
	}
	do("craft", "flax")
	do("craft", "cloth")
	order("engage", "glimmer")
	for range 90 {
		advance(1)
		s := w.Snapshot(k, now)
		if s.Inventory.Dust == 1 {
			break
		}
		if m := s.Monsters[0]; m.Opponent == s.You && m.Recovery == 0 {
			order("technique", "power")
		}
	}
	do("gather", "t5")
	if err := w.Order(k, game.Command{Type: "move", Tile: game.Tile{X: 29, Y: 8}}, now); err != nil {
		t.Fatal(err)
	}
	advance(32)
	s := w.Snapshot(k, now)
	if s.Map.Gate.Open || s.Map.Region != "bracken" || s.Quests[3].Status != "active" || s.XP.Mining != 95 || s.XP.Woodcutting != 140 {
		t.Fatal("wrong progress", s.Map, s.XP, s.Quests)
	}
	for _, o := range s.Quests[3].Objectives {
		if o.Current != o.Required {
			t.Fatal("missing lantern objective", o)
		}
	}
}

func TestBrackenJourneyFromNewCharacter(t *testing.T) {
	w, err := game.New(game.NewSave(), func(s game.Save) error { return s.Validate() })
	if err != nil {
		t.Fatal(err)
	}
	earnLantern(t, w)
	k, err := w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	defer w.Leave(k)
	now := time.Now()
	if err := w.Order(k, game.Command{Type: "complete", ID: "lantern"}, now); err != nil {
		t.Fatal(err)
	}
	if got := w.Snapshot(k, now); !got.Map.Gate.Open || got.XP.Mining != 125 || got.XP.Woodcutting != 175 || got.XP.Weaving != 45 {
		t.Fatal("incorrect lantern reward", got.XP)
	}
}

func TestLanternCrossingMigrationAndRestart(t *testing.T) {
	t.Run("local", func(t *testing.T) { crossRidge(t, false) })
	t.Run("account", func(t *testing.T) { crossRidge(t, true) })
}

func crossRidge(t *testing.T, account bool) {
	t.Helper()
	path := filepath.Join(t.TempDir(), "village.db")
	secrets := map[string]string{"Fern": rand.Text(), "Pip": rand.Text()}
	if account {
		// Register both identities over WSS before restoring the old
		// village fixture. Only the game record changes during migration.
		connect, stop := secureVillage(t, path)
		for _, name := range []string{"Fern", "Pip"} {
			c := connect()
			if c.authenticate("register", name, secrets[name]).You != name {
				t.Fatal("registration")
			}
			c.conn.CloseNow()
		}
		stop()
	}
	db, _, err := openStore(path, account)
	if err != nil {
		t.Fatal(err)
	}
	err = db.Update(func(tx *bolt.Tx) error {
		return tx.Bucket(db.village).Put(key, []byte(`{"version":13,"slots":{"fern":{"name":"Fern","x":20,"y":8,
			"body":"reed_coat","inventory":{"flax":1,"marks":4},"xp":{"woodcutting":80,"mining":80,"weaving":45},
			"quests":{"frame":{"status":"complete","counts":{"tree":1,"rock":1}},
			"survey":{"status":"complete","counts":{"fish":1,"forage":1}},
			"echo":{"status":"complete","counts":{"duel":1}}}},
			"pip":{"name":"Pip","x":10,"y":8}},"friends":{"fern":["pip"]},"ready_at":{},"contributors":{},"monster_ready_at":{}}`))
	})
	db.Close()
	if err != nil {
		t.Fatal(err)
	}
	launch := func() (func(string) (client, response), func()) {
		if account {
			connect, stop := secureVillage(t, path)
			return func(name string) (client, response) {
				c := connect()
				r := c.authenticate("login", name, secrets[name])
				if r.You != name {
					t.Fatal("wrong account on reconnect")
				}
				return c, r
			}, stop
		}
		url, stop := village(t, path)
		return func(name string) (client, response) {
			c := dial(t, url)
			return c, c.hello(name)
		}, stop
	}
	join, stop := launch()
	a, start := join("Fern")
	b, seen := join("Pip")
	// Read both streams throughout the accelerated simulation. A client
	// that never consumes updates will be disconnected by the server.
	paired := func(ok func(response) bool) response {
		t.Helper()
		return a.until(func(r response) bool {
			if r.Type == "state" && seen.Tick < r.Tick {
				seen = b.until(func(s response) bool { return s.Tick >= r.Tick })
			}
			return ok(r)
		})
	}
	if start.Map.Gate.Open || start.Map.Region != "bellwater" || start.Quests[3].Status != "available" ||
		start.Players[0].Gear.Body != "reed_coat" || start.Inventory.Marks != 4 ||
		!slices.Equal(start.Friends, []string{"Pip"}) || len(seen.Friends) != 0 {
		t.Fatal("migration", start.Map)
	}
	for _, msg := range []string{`{"type":"move","x":29,"y":6}`, `{"type":"gather","id":"r5"}`, `{"type":"complete","id":"echo"}`} {
		a.send(msg)
		a.until(func(r response) bool { return r.Code == "invalid" })
	}
	a.send(`{"type":"run","enabled":true}`)
	a.until(func(r response) bool { return r.Players[0].Running })
	a.send(`{"type":"move","x":29,"y":8}`)
	paired(func(r response) bool { return r.Map.Region == "bracken" && r.Players[0].X == 29 })
	a.send(`{"type":"step","dx":0,"dy":-1}`)
	a.until(func(r response) bool { return r.Players[0].Y == 7 })
	a.send(`{"type":"step","dx":0,"dy":-1}`)
	a.until(func(r response) bool { return r.Code == "invalid" })
	a.send(`{"type":"accept","id":"lantern"}`)
	a.until(func(r response) bool { return r.Quests[3].Status == "active" })
	a.send(`{"type":"gather","id":"t5"}`)
	paired(func(r response) bool { return r.Inventory.Rowan == 1 })
	a.send(`{"type":"craft","id":"cloth"}`)
	paired(func(r response) bool { return r.Inventory.Cloth == 1 })
	a.send(`{"type":"engage","id":"glimmer"}`)
	for range 3 {
		paired(func(r response) bool { return r.Monsters[0].Opponent == "Fern" && r.Monsters[0].Recovery == 0 })
		a.send(`{"type":"technique","id":"power"}`)
		a.until(func(r response) bool { return r.Monsters[0].Recovery > 0 || r.Inventory.Dust == 1 })
	}
	before := paired(func(r response) bool { return r.Inventory.Dust == 1 })
	a.send(`{"type":"complete","id":"lantern"}`)
	done := paired(func(r response) bool { return r.Map.Gate.Open })
	if done.Quests[3].Status != "complete" || done.XP.Woodcutting != before.XP.Woodcutting+35 ||
		done.XP.Mining != before.XP.Mining+30 || done.XP.Weaving != before.XP.Weaving+25 ||
		slices.Contains(done.Blocked, done.Map.Gate.Tile) {
		t.Fatal("access and XP differed")
	}
	if seen.Map.Gate.Open || !slices.Contains(seen.Blocked, seen.Map.Gate.Tile) || seen.Quests[3].Status != "locked" {
		t.Fatal("public gate")
	}
	b.send(`{"type":"move","x":30,"y":3}`)
	b.until(func(r response) bool { return r.Code == "invalid" })
	a.send(`{"type":"gather","id":"r5"}`)
	mined := paired(func(r response) bool { return r.Inventory.Sunstone == 1 })
	if mined.Map.Region != "starwell" || mined.XP.Mining != done.XP.Mining+45 {
		t.Fatal("sunstone reward")
	}
	a.conn.CloseNow()
	b.conn.CloseNow()
	stop()

	join, _ = launch()
	a, r := join("Fern")
	if r.Players[0].Gear != start.Players[0].Gear || !slices.Equal(start.Friends, r.Friends) {
		t.Fatal("lost gear or friends")
	}
	if r.Players[0].Tile != mined.Players[0].Tile || r.Inventory != mined.Inventory || r.XP != mined.XP || !r.Map.Gate.Open || r.Map.Region != "starwell" {
		t.Fatal("lost secret area on restart")
	}
	for _, kind := range []string{"accept", "complete"} {
		a.send(`{"type":"` + kind + `","id":"lantern"}`)
		a.until(func(r response) bool { return r.Code == "invalid" })
	}
	a.send(`{"type":"move","x":10,"y":8}`)
	back := a.until(func(r response) bool { return r.Players[0].Tile == (game.Tile{X: 10, Y: 8}) })
	if back.Map.Region != "bellwater" || back.XP != mined.XP {
		t.Fatal("return path or duplicate reward")
	}
	a.conn.CloseNow()
	b, other := join("Pip")
	defer b.conn.CloseNow()
	if other.Map.Gate.Open || len(other.Friends) != 0 || other.XP != (game.XP{}) || other.Inventory != (game.Inventory{}) || other.Quests[3].Status != "locked" {
		t.Fatal("progress shared between slots")
	}
}
