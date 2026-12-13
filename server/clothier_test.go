package main

import (
	"path/filepath"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

// A new character earns two stories and six ferry marks. The final
// journal claim, purchase and outfit change are left to the client.
func earnColourSamples(t *testing.T, w *game.World) {
	t.Helper()
	k, err := w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	defer w.Leave(k)
	now := time.Now().Add(-time.Hour)
	do := func(kind, id string) {
		t.Helper()
		cmd := game.Command{Type: kind, ID: id}
		if kind == "move" {
			cmd.Tile = game.Tile{X: 12, Y: 5}
		}
		if err := w.Order(k, cmd, now); err != nil {
			t.Fatal(cmd, err)
		}
		for range 64 {
			now = now.Add(game.Step)
			if out, err := w.Advance(now); err != nil || len(out) != 0 {
				t.Fatal(out, err)
			}
		}
		if e := w.Snapshot(k, now).Event; e != nil {
			if err := w.Order(k, game.Command{Type: "event_dismiss", ID: e.ID}, now); err != nil {
				t.Fatal(err)
			}
		}
	}
	do("accept", "frame")
	do("gather", "t1")
	do("gather", "r1")
	do("complete", "frame")
	do("accept", "survey")
	do("forage", "herbs")
	do("fish", "pool")
	do("complete", "survey")
	do("accept", "colours")
	do("forage", "herbs2")
	do("forage", "herbs")
	do("craft", "flax")
	do("craft", "flax")
	do("craft", "cloth")
	for range 3 {
		do("gather", "t4")
	}
	for range 3 {
		do("sell", "willow")
	}
	do("craft", "badge")
	do("move", "")
	s := w.Snapshot(k, now)
	if s.Inventory.Marks != 6 || s.XP.Weaving != 20 || s.XP.Gardening != 30 || s.XP.Foraging != 60 || s.Quests[5].Status != "active" || s.Clothier.Options[1].Owned || s.Players[0].Dye != "home" {
		t.Fatal("supplies", s.Inventory, s.XP, s.Clothier)
	}
	for _, o := range s.Quests[5].Objectives {
		if o.Current != o.Required {
			t.Fatal(o)
		}
	}
}

func TestColourSamples(t *testing.T) {
	w, err := game.New(game.NewSave(), func(s game.Save) error { return s.Validate() })
	if err != nil {
		t.Fatal(err)
	}
	earnColourSamples(t, w)
}

func TestClothierV17(t *testing.T) {
	t.Run("local", func(t *testing.T) { outfitRestart(t, false) })
	t.Run("account", func(t *testing.T) { outfitRestart(t, true) })
}

func outfitRestart(t *testing.T, account bool) {
	t.Helper()
	path := filepath.Join(t.TempDir(), "village.db")
	launch := economyVillage(t, path, account)
	db, _, err := openStore(path, account)
	if err != nil {
		t.Fatal(err)
	}
	err = db.Update(func(tx *bolt.Tx) error {
		return tx.Bucket(db.village).Put(key, []byte(`{"version":17,"slots":{
            "fern":{"name":"Fern","x":12,"y":4,"body":"reed_coat","inventory":{"marks":14,"herbs":2},
                "bank":{"revision":3,"items":{"wood":7,"badge":1}},"xp":{"woodcutting":20,"foraging":25},
                "quests":{"frame":{"status":"complete","counts":{"tree":1,"rock":1}},
                          "survey":{"status":"complete","counts":{"fish":1,"forage":1}}}},
            "pip":{"name":"Pip","x":12,"y":5}},
            "friends":{"fern":["pip"]},"ready_at":{},"contributors":{},"monster_ready_at":{}}`))
	})
	db.Close()
	if err != nil {
		t.Fatal(err)
	}
	join, stop := launch()
	f, start := join("Fern")
	p, seen := join("Pip")
	paired := f.withObserver(p, &seen)
	if len(start.Clothier.Options) != 4 || !start.Clothier.Options[0].Owned || start.Clothier.Options[1].Owned || start.Players[0].Dye != "home" || start.Quests[5].Status != "available" || start.Bank.Items.Wood != 7 || start.Bank.Items.Badge != 1 || start.Players[0].Gear.Body != "reed_coat" {
		t.Fatal("migration", start.Clothier, start.Bank)
	}
	f.send(`{"type":"buy_dye","id":"madder"}`)
	paid := paired(func(r response) bool { return r.Clothier.Options[2].Owned })
	if paid.Inventory.Marks != 9 || paid.Players[0].Dye != "home" || seen.Clothier.Options[2].Owned {
		t.Fatal("price or shared unlock")
	}
	f.send(`{"type":"buy_dye","id":"madder"}`)
	f.until(func(r response) bool { return r.Code == "invalid" })
	f.send(`{"type":"wear_dye","id":"madder"}`)
	shown := paired(func(r response) bool { return r.Players[0].Dye == "madder" })
	if shown.Inventory != paid.Inventory || seen.Players[0].Dye != "madder" || seen.Players[1].Dye != "home" || seen.Clothier.Options[2].Owned {
		t.Fatal("visible colour")
	}
	f.send(`{"type":"accept","id":"colours"}`)
	paired(func(r response) bool { return r.Quests[5].Status == "active" })
	for _, cmd := range []string{`{"type":"forage","id":"herbs2"}`, `{"type":"craft","id":"flax"}`, `{"type":"craft","id":"flax"}`, `{"type":"craft","id":"cloth"}`} {
		f.send(cmd)
		paired(func(r response) bool { return r.Players[0].Action != "idle" })
		paired(func(r response) bool { return r.Players[0].Action == "idle" })
	}
	f.send(`{"type":"complete","id":"colours"}`)
	done := paired(func(r response) bool { return r.Clothier.Options[1].Owned })
	if done.XP.Gardening != 50 || done.XP.Weaving != 45 || done.XP.Foraging != 65 || done.Inventory.Marks != 9 || done.Quests[5].Status != "complete" {
		t.Fatal("reward", done.XP)
	}
	f.send(`{"type":"move","x":12,"y":4}`)
	paired(func(r response) bool { return r.Players[0].Tile == r.Clothier.Tile && r.Players[0].Action == "idle" })
	f.send(`{"type":"wear_dye","id":"kingfisher"}`)
	paired(func(r response) bool { return r.Players[0].Dye == "kingfisher" })
	f.conn.CloseNow()
	p.conn.CloseNow()
	stop()
	join, _ = launch()
	f, back := join("Fern")
	if back.Bank != start.Bank || back.XP != done.XP || back.Inventory != done.Inventory || back.Players[0].Dye != "kingfisher" || back.Players[0].Gear != start.Players[0].Gear || !back.Clothier.Options[2].Owned || back.Quests[5].Status != "complete" {
		t.Fatal("restart")
	}
	for _, cmd := range []string{`{"type":"complete","id":"colours"}`, `{"type":"accept","id":"colours"}`, `{"type":"buy_dye","id":"madder"}`} {
		f.send(cmd)
		f.until(func(r response) bool { return r.Code == "invalid" })
	}
	f.send(`{"type":"wear_dye","id":"madder"}`)
	changed := f.until(func(r response) bool { return r.Players[0].Dye == "madder" })
	if changed.XP != done.XP || changed.Inventory != done.Inventory {
		t.Fatal("replayed grant or second price")
	}
}
