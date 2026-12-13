package game

import (
	"crypto/rand"
	"errors"
	"fmt"
	"maps"
	"strings"
)

// Exchanges are private to the pair. Both sides see the exact quantities
// they must confirm. There is no persisted escrow and no automatic consent.
type Offer struct {
	ID        string `json:"id"`
	Count     int    `json:"count"`
	Confirmed bool   `json:"confirmed"`
}

type ExchangeView struct {
	Token       string `json:"token"`
	Phase       string `json:"phase"`
	Partner     string `json:"partner"`
	Revision    int    `json:"revision"`
	ExpiresTick uint64 `json:"expires_tick"`
	Mine        Offer  `json:"mine"`
	Theirs      Offer  `json:"theirs"`
}

type exchangeReceipt struct {
	token string
	tick  uint64
}

type exchange struct {
	token    string
	members  [2]string
	offers   [2]Offer
	revision int
	expires  uint64
	joined   bool
}

func (e *exchange) side(k string) int {
	if e.members[0] == k {
		return 0
	}
	return 1
}

func (w *World) exchangeView(k string) *ExchangeView {
	e := w.exchanges[k]
	if e == nil {
		return nil
	}
	i := e.side(k)
	phase := "editing"
	if !e.joined {
		phase = "incoming"
		if i == 0 {
			phase = "outgoing"
		}
	}
	return &ExchangeView{
		Token: e.token, Phase: phase, Partner: w.save.Slots[e.members[1-i]].Name,
		Revision: e.revision, ExpiresTick: e.expires,
		Mine: e.offers[i], Theirs: e.offers[1-i],
	}
}

func (w *World) cancelExchange(k string) {
	if e := w.exchanges[k]; e != nil {
		for _, name := range e.members {
			delete(w.exchanges, name)
		}
	}
}

func (w *World) canExchange(a, b string) bool {
	p, ok := w.active[a]
	q, other := w.active[b]
	return a != b && ok && other && p.action() == "idle" && q.action() == "idle" && w.save.Slots[a].Tile.adjacent(w.save.Slots[b].Tile)
}

func (w *World) exchangeOrder(k string, cmd Command) error {
	e := w.exchanges[k]
	if cmd.Type == "exchange_invite" {
		b := strings.ToLower(cmd.ID)
		// A receipt must be broadcast with the old panel closed. A second
		// invite in this tick would replace it before either side saw it.
		for _, participant := range []string{k, b} {
			if r, ok := w.receipts[participant]; ok && r.tick == w.tick {
				return errors.New("Choose an available villager next to you.")
			}
		}
		if e != nil || w.exchanges[b] != nil || !w.canExchange(k, b) {
			return errors.New("Choose an available villager next to you.")
		}
		if w.tick < w.inviteAfter[k] {
			return errors.New("Wait a few seconds before sending another invitation.")
		}
		e = &exchange{members: [2]string{k, b}, token: rand.Text(), expires: w.tick + 80}
		w.exchanges[k], w.exchanges[b] = e, e
		w.inviteAfter[k] = w.tick + 40
		return nil
	}
	if e == nil || e.token != cmd.Token {
		return errors.New("That exchange is no longer open.")
	}
	if cmd.Type == "exchange_cancel" {
		w.cancelExchange(k)
		return nil
	}
	if w.tick >= e.expires || !w.canExchange(e.members[0], e.members[1]) {
		w.cancelExchange(k)
		return errors.New("Both villagers must stay beside each other.")
	}
	i := e.side(k)
	if cmd.Type == "exchange_join" {
		if i != 1 || e.joined {
			return errors.New("No invitation to accept.")
		}
		e.joined = true
		e.expires = w.tick + 240
		return nil
	}
	if !e.joined || cmd.Revision != e.revision {
		return errors.New("Review the latest offers.")
	}
	if cmd.Type == "exchange_offer" {
		c := w.save.Slots[k]
		n := c.Inventory.bankStack(cmd.ID)
		if n == nil || cmd.ID == "badge" || c.slot(cmd.ID) != nil || cmd.Count < 1 || cmd.Count > *n {
			return errors.New("Offer marks, materials or supplies from your satchel. Equipment stays with its owner.")
		}
		if cmd.ID == e.offers[1-i].ID {
			return errors.New("Choose a different item from your partner.")
		}
		e.offers[i] = Offer{ID: cmd.ID, Count: cmd.Count}
		e.offers[1-i].Confirmed = false
		e.revision++
		return nil
	}
	if cmd.Type != "exchange_confirm" || e.offers[0].Count == 0 || e.offers[1].Count == 0 || e.offers[i].Confirmed {
		return errors.New("Review both offers before confirming.")
	}
	if !e.offers[1-i].Confirmed {
		e.offers[i].Confirmed = true
		return nil
	}
	// A changed offer invalidates both confirmations. Recheck quantities and
	// space in copies, then save both characters or neither. No pending
	// confirmation survives a rejection, a full stack or a disk failure.
	defer w.cancelExchange(k)
	next := w.save
	next.Slots = maps.Clone(w.save.Slots)
	for j, name := range e.members {
		c := next.Slots[name]
		give, get := e.offers[j], e.offers[1-j]
		from, to := c.Inventory.bankStack(give.ID), c.Inventory.bankStack(get.ID)
		if *from < give.Count || *to > MaxStack-get.Count {
			return errors.New("Check the offered amounts and room in each satchel.")
		}
		*from -= give.Count
		*to += get.Count
		next.Slots[name] = c
	}
	if err := w.commit(next); err != nil {
		return fmt.Errorf("%w: %w", ErrStorage, err)
	}
	w.save = next
	// A closed panel alone cannot distinguish a successful transfer from a
	// cancellation. Only participants get their most recent settled token.
	for _, name := range e.members {
		w.receipts[name] = exchangeReceipt{token: e.token, tick: w.tick}
	}
	return nil
}
