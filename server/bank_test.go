package main

import (
	"crypto/rand"
	"path/filepath"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

// Earn materials, sell three tin and walk back to the west cottage.
// Start the rendered client before the first bank interaction.
func earnStrongboxSupplies(t *testing.T, w *game.World) {
	t.Helper()
	earnLantern(t, w)
	k, err := w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	defer w.Leave(k)
	now := time.Now().Add(-15 * time.Minute)
	do := func(cmd game.Command) {
		t.Helper()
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
	for range 3 {
		do(game.Command{Type: "sell", ID: "tin"})
	}
	for range 7 {
		do(game.Command{Type: "gather", ID: "t1"})
	}
	do(game.Command{Type: "move", Tile: game.Tile{X: 7, Y: 5}})
	if s := w.Snapshot(k, now); s.Inventory.Wood != 7 || s.Inventory.Marks != 6 || s.Bank.Revision != 0 || s.Players[0].Gear.Trinket != "badge" {
		t.Fatal("wrong strongbox supplies", s.Inventory)
	}
}

func TestStrongboxSupplies(t *testing.T) {
	w, err := game.New(game.NewSave(), func(s game.Save) error { return s.Validate() })
	if err != nil {
		t.Fatal(err)
	}
	earnStrongboxSupplies(t, w)
}

func TestBankProtocol(t *testing.T) {
	for _, bad := range []string{
		`{"type":"deposit_all"}`, `{"type":"deposit_all","revision":0,"id":"wood"}`,
		`{"type":"deposit_all","revision":-1}`, `{"type":"deposit_all","revision":0.1}`,
		`{"type":"deposit_all","revision":2147483648}`, `{"type":"deposit_all","revision":"0"}`,
		`{"type":"deposit_all","revision":0,"revision":0}`,
		`{"type":"withdraw","revision":0,"id":"marks","count":10000}`,
		`{"type":"withdraw","revision":0,"id":"marks","count":0}`,
		`{"type":"withdraw","revision":0,"id":"marks","count":0.5}`,
		`{"type":"withdraw","revision":0,"id":"marks","count":"1"}`,
		`{"type":"withdraw","revision":0,"id":"marks","count":1,"name":"Pip"}`,
		`{"type":"deposit","revision":0,"id":"marks"}`,
		`{"type":"deposit","revision":0,"id":[],"count":1}`,
	} {
		if _, err := decode([]byte(bad)); err == nil {
			t.Fatal("accepted", bad)
		}
	}
	cmd, err := decode([]byte(`{"type":"withdraw","revision":1.0,"id":"bracken_guard","count":1.0}`))
	if err != nil || cmd.Type != "withdraw" || cmd.ID != "bracken_guard" || cmd.Count != 1 || cmd.Revision != 1 {
		t.Fatal(cmd, err)
	}
}

func TestBankFromV16(t *testing.T) {
	t.Run("local", func(t *testing.T) { bankRestart(t, false) })
	t.Run("account", func(t *testing.T) { bankRestart(t, true) })
}

// Use the same two villagers on both sides of a restart. The account
// variant registers fresh identities, then logs in over test WSS each time.
func economyVillage(t *testing.T, path string, account bool) func() (func(string) (client, response), func()) {
	t.Helper()
	secret := map[string]string{"Fern": rand.Text(), "Pip": rand.Text()}
	if account {
		connect, stop := secureVillage(t, path)
		for _, name := range []string{"Fern", "Pip"} {
			c := connect()
			if c.authenticate("register", name, secret[name]).You != name {
				t.Fatal("register")
			}
			c.conn.CloseNow()
		}
		stop()
	}
	return func() (func(string) (client, response), func()) {
		if account {
			connect, stop := secureVillage(t, path)
			return func(name string) (client, response) {
				c := connect()
				r := c.authenticate("login", name, secret[name])
				if r.You != name {
					t.Fatal("unexpected identity")
				}
				return c, r
			}, stop
		}
		url, stop := village(t, path)
		return func(name string) (client, response) { c := dial(t, url); return c, c.hello(name) }, stop
	}
}

func bankRestart(t *testing.T, account bool) {
	t.Helper()
	path := filepath.Join(t.TempDir(), "village.db")
	launch := economyVillage(t, path, account)
	db, _, err := openStore(path, account)
	if err != nil {
		t.Fatal(err)
	}
	err = db.Update(func(tx *bolt.Tx) error {
		return tx.Bucket(db.village).Put(key, []byte(`{"version":16,"slots":{
            "fern":{"name":"Fern","x":10,"y":8,"head":"dusk_circlet","inventory":{"marks":12,"wood":5,"bracken_guard":1},
                "xp":{"woodcutting":90},"quests":{"frame":{"status":"complete","counts":{"tree":1,"rock":1}}}},
            "pip":{"name":"Pip","x":6,"y":5,"inventory":{"ore":2}}},
            "friends":{"fern":["pip"]},"ready_at":{},"contributors":{},"monster_ready_at":{}}`))
	})
	db.Close()
	if err != nil {
		t.Fatal(err)
	}
	join, stop := launch()
	fern, first := join("Fern")
	pip, seen := join("Pip")
	paired := fern.withObserver(pip, &seen)
	if first.Bank != (game.BankView{Tile: game.Tile{X: 6, Y: 5}}) || first.Inventory.Wood != 5 || first.Inventory.Marks != 12 || first.Inventory.BrackenGuard != 1 || first.Players[0].Gear.Head != "dusk_circlet" || first.Quests[0].Status != "complete" {
		t.Fatal("migration", first.Bank)
	}
	all := `{"type":"deposit_all","revision":0}`
	fern.send(all)
	fern.until(func(r response) bool { return r.Code == "invalid" })
	fern.send(`{"type":"move","x":6,"y":5}`)
	paired(func(r response) bool { return r.Players[0].Tile == r.Bank.Tile && r.Players[0].Action == "idle" })
	fern.send(all)
	stored := paired(func(r response) bool { return r.Bank.Revision == 1 })
	if stored.Bank.Items != first.Inventory || stored.Inventory != (game.Inventory{}) || stored.Players[0].Gear != first.Players[0].Gear || seen.Bank != first.Bank || seen.Inventory.Ore != 2 {
		t.Fatal("deposit or visibility", stored.Bank, seen.Bank)
	}
	pip.send(all)
	independent := pip.until(func(r response) bool { return r.Bank.Revision == 1 })
	if independent.Bank.Items != (game.Inventory{Ore: 2}) {
		t.Fatal("mixed owners")
	}
	take := `{"type":"withdraw","id":"wood","count":2,"revision":1}`
	fern.send(take)
	moved := fern.until(func(r response) bool { return r.Bank.Revision == 2 })
	if moved.Inventory.Wood != 2 || moved.Bank.Items.Wood != 3 {
		t.Fatal("split")
	}
	fern.conn.CloseNow()
	pip.conn.CloseNow()
	stop()
	join, _ = launch()
	fern, back := join("Fern")
	if back.Bank != moved.Bank || back.Inventory != moved.Inventory || back.XP != first.XP || back.Quests[0].Status != "complete" || back.Players[0].Gear != first.Players[0].Gear {
		t.Fatal("restart", back.Bank)
	}
	fern.send(take)
	fern.until(func(r response) bool { return r.Code == "stale" })
	fern.send(`{"type":"deposit","id":"wood","count":1,"revision":2}`)
	final := fern.until(func(r response) bool { return r.Bank.Revision == 3 })
	if final.Inventory.Wood != 1 || final.Bank.Items.Wood != 4 || final.Bank.Items.Marks != 12 {
		t.Fatal("replay", final.Bank)
	}
	_, other := join("Pip")
	if other.Bank != independent.Bank || other.Inventory != (game.Inventory{}) {
		t.Fatal("independent restart")
	}
}
