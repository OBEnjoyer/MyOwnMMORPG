package main

import (
	"encoding/json"
	"path/filepath"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
)

func TestExchangeProtocol(t *testing.T) {
	for _, s := range []string{
		`{"type":"exchange_invite","name":"123"}`,
		`{"type":"exchange_join","token":""}`,
		`{"type":"exchange_confirm"}`,
		`{"type":"exchange_confirm","token":"a","revision":0,"name":"Mara"}`,
		`{"type":"exchange_cancel","token":"a","id":"fish"}`,
		`{"type":"exchange_offer","id":"fish","count":0,"token":"a","revision":1}`,
		`{"type":"exchange_offer","id":"fish","count":2.5,"token":"a","revision":1}`,
		`{"type":"exchange_offer","id":"fish","count":2,"revision":1}`,
	} {
		if _, err := decode([]byte(s)); err == nil {
			t.Fatal("unexpected acceptance", s)
		}
	}
}

// Both the socket test and the rendered route use earned materials.
// Return the two villagers to neighbouring squares after practice.
func earnExchangeSupplies(t *testing.T, w *game.World) {
	t.Helper()
	now := time.Now().Add(-time.Hour)
	for i, name := range []string{"Fern", "Pip"} {
		k, err := w.Join(name)
		if err != nil {
			t.Fatal(err)
		}
		do := func(cmd game.Command) {
			t.Helper()
			if err := w.Order(k, cmd, now); err != nil {
				t.Fatal(err)
			}
			for range 64 {
				now = now.Add(game.Step)
				if out, err := w.Advance(now); err != nil || len(out) > 0 {
					t.Fatal(out, err)
				}
			}
		}
		for range 2 {
			do(game.Command{Type: "gather", ID: []string{"t1", "r1"}[i]})
		}
		do(game.Command{Type: "move", Tile: game.Tile{X: 10 + i, Y: 8}})
		w.Leave(k)
	}
}

func TestExchangeTwoSocketsRestart(t *testing.T) {
	t.Run("local", func(t *testing.T) { exchangeRestart(t, false) })
	t.Run("account", func(t *testing.T) { exchangeRestart(t, true) })
}

func exchangeRestart(t *testing.T, account bool) {
	t.Helper()
	path := filepath.Join(t.TempDir(), "village.db")
	launch := economyVillage(t, path, account)
	db, w, err := openStore(path, account)
	if err != nil {
		t.Fatal(err)
	}
	earnExchangeSupplies(t, w)
	if err := db.Close(); err != nil {
		t.Fatal(err)
	}
	join, stop := launch()
	f, sf := join("Fern")
	p, sp := join("Pip")
	f.send(`{"type":"exchange_invite","name":"Pip"}`)
	in := p.until(func(r response) bool { return r.Exchange != nil && r.Exchange.Phase == "incoming" })
	token := in.Exchange.Token
	send := func(c client, kind string, rev int, item string, n int) {
		t.Helper()
		packet := map[string]any{"type": "exchange_" + kind, "token": token}
		if kind == "confirm" || kind == "offer" {
			packet["revision"] = rev
		}
		if kind == "offer" {
			packet["id"] = item
			packet["count"] = n
		}
		raw, err := json.Marshal(packet)
		if err != nil {
			t.Fatal(err)
		}
		c.send(string(raw))
	}
	send(p, "join", 0, "", 0)
	f.until(func(r response) bool { return r.Exchange != nil && r.Exchange.Phase == "editing" })
	send(f, "offer", 0, "wood", 2)
	p.until(func(r response) bool { return r.Exchange != nil && r.Exchange.Revision == 1 })
	send(p, "offer", 1, "ore", 2)
	f.until(func(r response) bool { return r.Exchange != nil && r.Exchange.Revision == 2 })
	send(f, "confirm", 2, "", 0)
	p.until(func(r response) bool { return r.Exchange != nil && r.Exchange.Theirs.Confirmed })
	send(p, "offer", 2, "ore", 1)
	revised := f.until(func(r response) bool { return r.Exchange != nil && r.Exchange.Revision == 3 })
	if revised.Exchange.Mine.Confirmed || revised.Exchange.Theirs.Count != 1 || revised.Inventory != sf.Inventory {
		t.Fatal("review")
	}
	send(f, "confirm", 2, "", 0)
	f.until(func(r response) bool { return r.Code == "invalid" })
	send(p, "confirm", 3, "", 0)
	f.until(func(r response) bool { return r.Exchange != nil && r.Exchange.Theirs.Confirmed })
	send(f, "confirm", 3, "", 0)
	after := f.until(func(r response) bool { return r.Exchange == nil && r.Inventory.Ore == 1 })
	other := p.until(func(r response) bool { return r.Exchange == nil && r.Inventory.Wood == 2 })
	if after.ExchangeReceipt != token || other.ExchangeReceipt != token || after.Inventory != (game.Inventory{Ore: 1}) || other.Inventory != (game.Inventory{Ore: 1, Wood: 2}) || sf.XP != after.XP || sp.XP != other.XP {
		t.Fatal("incorrect totals")
	}
	f.conn.CloseNow()
	p.conn.CloseNow()
	stop()
	join, _ = launch()
	f, a := join("Fern")
	p, b := join("Pip")
	if a.ExchangeReceipt != "" || b.ExchangeReceipt != "" || a.Exchange != nil || b.Exchange != nil || a.Inventory != after.Inventory || b.Inventory != other.Inventory {
		t.Fatal("restart")
	}
	f.send(`{"type":"exchange_invite","name":"Pip"}`)
	re := p.until(func(r response) bool { return r.Exchange != nil })
	if re.Exchange.Token == token {
		t.Fatal("stale session")
	}
	send(p, "cancel", 0, "", 0)
	p.until(func(r response) bool { return r.Code == "invalid" })
	f.conn.CloseNow()
	left := p.until(func(r response) bool { return len(r.Players) == 1 && r.Exchange == nil })
	if left.Inventory != other.Inventory || left.XP != sp.XP {
		t.Fatal("disconnect changed balances")
	}
}
