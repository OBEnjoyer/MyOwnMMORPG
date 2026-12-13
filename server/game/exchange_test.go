package game

import (
	"errors"
	"math/rand/v2"
	"reflect"
	"testing"
)

func exchangePair(t *testing.T) (*World, string, string) {
	t.Helper()
	w := memory(t)
	a, b := enter(t, w, "Fern"), enter(t, w, "Pip")
	x, y := w.save.Slots[a], w.save.Slots[b]
	x.Tile = Tile{10, 8}
	y.Tile = Tile{11, 8}
	x.Inventory = Inventory{Wood: 8, Badge: 1, DuskCirclet: 1}
	y.Inventory = Inventory{Marks: 11, Wood: 1}
	x.Bank = Bank{Revision: 1, Items: Inventory{Fish: 3}}
	w.save.Slots[a], w.save.Slots[b] = x, y
	if err := w.save.Validate(); err != nil {
		t.Fatal(err)
	}
	return w, a, b
}

func sendDeal(t *testing.T, w *World, k, kind, id string, n int) Command {
	t.Helper()
	cmd := Command{Type: "exchange_" + kind, ID: id, Count: n}
	if v := w.exchangeView(k); v != nil {
		cmd.Token = v.Token
		cmd.Revision = v.Revision
	}
	if err := w.Order(k, cmd, epoch); err != nil {
		t.Fatal(k, cmd.Type, err)
	}
	return cmd
}

func beginDeal(t *testing.T, w *World, a, b string) {
	t.Helper()
	sendDeal(t, w, a, "invite", b, 0)
	sendDeal(t, w, b, "join", "", 0)
	sendDeal(t, w, a, "offer", "wood", 3)
	sendDeal(t, w, b, "offer", "marks", 7)
}

func TestExchangeBothMustConfirmLatest(t *testing.T) {
	w, a, b := exchangePair(t)
	observer := enter(t, w, "Tess")
	writes := 0
	w.commit = func(s Save) error { writes++; return s.Validate() }
	beforeA, beforeB := w.save.Slots[a], w.save.Slots[b]
	sendDeal(t, w, a, "invite", "PIP", 0)
	va, vb := w.Snapshot(a, epoch).Exchange, w.Snapshot(b, epoch).Exchange
	if !w.Snapshot(observer, epoch).ExchangesEnabled || va.Phase != "outgoing" || vb.Phase != "incoming" || va.Token == "" || va.Token != vb.Token || va.Partner != "Pip" || vb.Partner != "Fern" || w.Snapshot(observer, epoch).Exchange != nil {
		t.Fatal("visibility")
	}
	reject := func(key string, cmd Command) {
		t.Helper()
		old := w.exchangeView(a)
		if w.Order(key, cmd, epoch) == nil || !reflect.DeepEqual(old, w.exchangeView(a)) {
			t.Fatal("unexpected change", cmd.Type)
		}
	}
	for _, k := range []string{a, observer} {
		reject(k, Command{Type: "exchange_join", Token: va.Token})
	}
	reject(a, Command{Type: "exchange_offer", ID: "wood", Count: 1, Token: va.Token})
	sendDeal(t, w, b, "join", "", 0)
	for _, id := range []string{"badge", "dusk_circlet", "fish", "unknown"} {
		reject(a, Command{Type: "exchange_offer", ID: id, Count: 1, Token: va.Token})
	}
	reject(a, Command{Type: "exchange_offer", ID: "wood", Count: 9, Token: va.Token})
	reject(a, Command{Type: "exchange_confirm", Token: va.Token})
	sendDeal(t, w, a, "offer", "wood", 3)
	reject(b, Command{Type: "exchange_offer", ID: "wood", Count: 1, Token: va.Token, Revision: 1})
	sendDeal(t, w, b, "offer", "marks", 7)
	stale := sendDeal(t, w, a, "confirm", "", 0)
	reject(a, stale)
	reject(observer, stale)
	if !w.exchangeView(b).Theirs.Confirmed || w.exchangeView(a).Theirs.Confirmed {
		t.Fatal("wrong acceptance")
	}
	sendDeal(t, w, b, "offer", "marks", 6)
	if w.exchangeView(a).Mine.Confirmed || w.exchangeView(b).Mine.Confirmed {
		t.Fatal("edit kept consent")
	}
	reject(b, stale)
	last := sendDeal(t, w, b, "confirm", "", 0)
	if writes != 0 || !reflect.DeepEqual(w.save.Slots[a], beforeA) || !reflect.DeepEqual(w.save.Slots[b], beforeB) {
		t.Fatal("early debit")
	}
	sendDeal(t, w, a, "confirm", "", 0)
	reject(b, last)
	beforeA.Inventory.Wood -= 3
	beforeA.Inventory.Marks += 6
	beforeB.Inventory.Wood += 3
	beforeB.Inventory.Marks -= 6
	if writes != 1 || !reflect.DeepEqual(w.save.Slots[a], beforeA) || !reflect.DeepEqual(w.save.Slots[b], beforeB) || len(w.exchanges) != 0 {
		t.Fatal("settlement")
	}
}

func TestExchangeReceiptBeforeNextInvite(t *testing.T) {
	w, a, b := exchangePair(t)
	c := enter(t, w, "Bea")
	third := w.save.Slots[c]
	third.Tile = Tile{12, 8}
	w.save.Slots[c] = third
	beginDeal(t, w, a, b)
	first := sendDeal(t, w, a, "confirm", "", 0)
	sendDeal(t, w, b, "confirm", "", 0)
	for _, pair := range [][2]string{{b, c}, {c, b}} {
		if w.Order(pair[0], Command{Type: "exchange_invite", ID: pair[1]}, epoch) == nil {
			t.Fatal("a new invitation could conceal the receipt")
		}
	}
	steps(t, w, 1)
	for _, k := range []string{a, b} {
		if s := w.Snapshot(k, epoch); s.Exchange != nil || s.ExchangeReceipt != first.Token {
			t.Fatal("missing settlement")
		}
	}
	sendDeal(t, w, c, "invite", b, 0)
	if s := w.Snapshot(c, epoch); s.Exchange == nil || s.ExchangeReceipt != "" {
		t.Fatal("receipt leaked to a third character")
	}
}

func TestExchangeCancelAndRollback(t *testing.T) {
	for _, mode := range []string{"decline", "cancel", "walk", "leave", "timeout", "full", "storage"} {
		t.Run(mode, func(t *testing.T) {
			w, a, b := exchangePair(t)
			if mode == "full" {
				c := w.save.Slots[b]
				c.Inventory.Wood = MaxStack - 2
				w.save.Slots[b] = c
			}
			x, y := w.save.Slots[a], w.save.Slots[b]
			if mode == "decline" {
				sendDeal(t, w, a, "invite", b, 0)
				sendDeal(t, w, b, "cancel", "", 0)
				if w.Order(a, Command{Type: "exchange_invite", ID: b}, epoch) == nil {
					t.Fatal("repeat invite")
				}
			} else {
				beginDeal(t, w, a, b)
				first := sendDeal(t, w, a, "confirm", "", 0)
				switch mode {
				case "cancel":
					sendDeal(t, w, a, "cancel", "", 0)
				case "walk":
					if err := w.Order(b, Command{Type: "step", Tile: Tile{1, 0}}, epoch); err != nil {
						t.Fatal(err)
					}
				case "leave":
					w.Leave(a)
					enter(t, w, "Fern")
				case "timeout":
					steps(t, w, 240)
				case "full", "storage":
					if mode == "storage" {
						w.commit = func(s Save) error { return errors.New("disk full") }
					}
					err := w.Order(b, first, epoch)
					if err == nil || (mode == "storage" && !errors.Is(err, ErrStorage)) {
						t.Fatal(mode, err)
					}
				}
				if w.Order(b, first, epoch) == nil {
					t.Fatal("accepted an old confirmation")
				}
			}
			if len(w.receipts) != 0 || len(w.exchanges) != 0 || !reflect.DeepEqual(w.save.Slots[a], x) || !reflect.DeepEqual(w.save.Slots[b], y) {
				t.Fatal("partial exchange")
			}
		})
	}
}

func TestExchangeRangeAndInvitations(t *testing.T) {
	w, a, b := exchangePair(t)
	c := w.save.Slots[b]
	invite := Command{Type: "exchange_invite", ID: b}
	for _, tile := range []Tile{{11, 9}, {14, 8}, {10, 8}} {
		c.Tile = tile
		w.save.Slots[b] = c
		if w.Order(a, invite, epoch) == nil {
			t.Fatal("not neighbouring", tile)
		}
	}
	c.Tile = Tile{11, 8}
	w.save.Slots[b] = c
	w.active[b] = plan{target: "r1"}
	if w.Order(a, invite, epoch) == nil {
		t.Fatal("busy recipient")
	}
	w.active[b] = plan{}
	sendDeal(t, w, a, "invite", b, 0)
	if w.Order(b, Command{Type: "exchange_invite", ID: a}, epoch) == nil {
		t.Fatal("crossed request accepted")
	}
	steps(t, w, 79)
	if w.exchangeView(a) == nil {
		t.Fatal("early expiry")
	}
	steps(t, w, 1)
	if w.exchangeView(a) != nil || w.exchangeView(b) != nil {
		t.Fatal("stale invitation")
	}
}

func TestExchangeConservation(t *testing.T) {
	w, a, b := exchangePair(t)
	random := rand.New(rand.NewPCG(35, 19))
	keys := []string{a, b}
	items := []string{"marks", "wood", "ore", "fish", "night_pearl", "plate", "veil_scale"}
	for _, k := range keys {
		c := w.save.Slots[k]
		for _, id := range items {
			*c.Inventory.bankStack(id) = 4800
		}
		w.save.Slots[k] = c
	}
	commits := 0
	w.commit = func(s Save) error { commits++; return s.Validate() }
	for turn := range 500 {
		left, right := keys[turn%2], keys[1-turn%2]
		x, y := w.save.Slots[left], w.save.Slots[right]
		i := random.IntN(len(items))
		j := (i + 1 + random.IntN(len(items)-1)) % len(items)
		give, receive := items[i], items[j]
		if *x.Inventory.bankStack(give) == 0 || *y.Inventory.bankStack(receive) == 0 {
			continue
		}
		m := 1 + random.IntN(min(250, *x.Inventory.bankStack(give)))
		n := 1 + random.IntN(min(250, *y.Inventory.bankStack(receive)))
		sendDeal(t, w, left, "invite", right, 0)
		sendDeal(t, w, right, "join", "", 0)
		sendDeal(t, w, left, "offer", give, m)
		sendDeal(t, w, right, "offer", receive, n)
		sendDeal(t, w, right, "confirm", "", 0)
		if turn%5 == 0 {
			sendDeal(t, w, left, "cancel", "", 0)
		} else {
			sendDeal(t, w, left, "confirm", "", 0)
			*x.Inventory.bankStack(give) -= m
			*y.Inventory.bankStack(give) += m
			*x.Inventory.bankStack(receive) += n
			*y.Inventory.bankStack(receive) -= n
		}
		if !reflect.DeepEqual(w.save.Slots[left], x) || !reflect.DeepEqual(w.save.Slots[right], y) {
			t.Fatal("transfer mismatch", turn)
		}
		steps(t, w, 40)
	}
	if commits != 400 {
		t.Fatal("unexpected writes", commits)
	}
}
