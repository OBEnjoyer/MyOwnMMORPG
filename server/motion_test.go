package main

import (
	"bytes"
	"encoding/json"
	"path/filepath"
	"reflect"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
)

func TestImpactForcesFullStateThenClears(t *testing.T) {
	stream := motionStream{enabled: true}
	s := game.State{MotionSupported: true, Type: "state", Tick: 10}
	stream.packet(s)
	// Isolate just the impact field. Both arrival and removal must
	// invalidate the compact baseline even with no other changes.
	for _, contact := range []bool{true, true, false} {
		s.Tick++
		s.Impacts = nil
		if contact {
			s.Impacts = []game.Impact{{Tick: s.Tick, Player: "Fern", MonsterID: "mire", Kind: "quick", Amount: 2}}
		}
		out, ok := stream.packet(s).(game.State)
		if !ok || !reflect.DeepEqual(out, s) {
			t.Fatal("stale contact", s.Tick)
		}
	}
	s.Tick++
	if _, ok := stream.packet(s).(motionFrame); !ok {
		t.Fatal("stuck in full mode")
	}
}

func TestMerchantReceiptForcesFullStateThenClears(t *testing.T) {
	stream := motionStream{enabled: true}
	s := game.State{MotionSupported: true, Type: "state", Tick: 10}
	stream.packet(s)
	for _, sold := range []bool{true, true, false} {
		s.Tick++
		s.MerchantReceipt = nil
		if sold {
			s.MerchantReceipt = &game.MerchantReceipt{Merchant: "nella", Side: "sell", Item: "dust", Price: 3, Tick: s.Tick}
		}
		if out, ok := stream.packet(s).(game.State); !ok || !reflect.DeepEqual(out, s) {
			t.Fatal("stale sale", s.Tick)
		}
	}
	s.Tick++
	if _, ok := stream.packet(s).(motionFrame); !ok {
		t.Fatal("stuck in full mode")
	}
}

func TestMotionFramesReconstructFullState(t *testing.T) {
	w, err := game.New(game.NewSave(), func(s game.Save) error { return s.Validate() })
	if err != nil {
		t.Fatal(err)
	}
	earnExchangeSupplies(t, w)
	a, err := w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	b, err := w.Join("Pip")
	if err != nil {
		t.Fatal(err)
	}
	now := time.Now()
	stream := motionStream{enabled: true}
	var got game.State
	compare := func(full bool) {
		t.Helper()
		now = now.Add(game.Step)
		if notices, err := w.Advance(now); err != nil || len(notices) != 0 {
			t.Fatal(notices, err)
		}
		want := w.Snapshot(a, now)
		switch out := stream.packet(want).(type) {
		case game.State:
			if !full {
				t.Fatal("unnecessary full update", want.Tick)
			}
			got = out
		case motionFrame:
			if full || out.Base != got.Tick || out.Tick != got.Tick+1 || out.You != got.You || out.Version != got.Version {
				t.Fatal("unsafe motion update", want.Tick)
			}
			got.Tick, got.World, got.Players = out.Tick, out.World, out.Players
		default:
			t.Fatal("unknown update")
		}
		left, err := json.Marshal(got)
		right, other := json.Marshal(want)
		if err != nil || other != nil || !bytes.Equal(left, right) {
			t.Fatal("reconstruction mismatch", want.Tick)
		}
	}
	order := func(who, verb, id string, n int) {
		t.Helper()
		cmd := game.Command{Type: verb, ID: id, Count: n}
		if exchange := w.Snapshot(who, now).Exchange; exchange != nil {
			cmd.Token = exchange.Token
			cmd.Revision = exchange.Revision
		}
		if err := w.Order(who, cmd, now); err != nil {
			t.Fatal(verb, err)
		}
	}
	compare(true)
	for range 39 {
		compare(false)
	}
	compare(true)
	order(a, "accept", "frame", 0)
	compare(true)
	order(a, "exchange_invite", "Pip", 0)
	compare(true)
	order(b, "exchange_join", "", 0)
	compare(true)
	order(a, "exchange_offer", "wood", 2)
	compare(true)
	order(b, "exchange_offer", "ore", 2)
	compare(true)
	compare(false)
	order(b, "exchange_confirm", "", 0)
	compare(true)
	order(a, "exchange_confirm", "", 0)
	compare(true)
	if got.Exchange != nil || got.ExchangeReceipt == "" || got.Inventory.Ore != 2 || got.Inventory.Wood != 0 {
		t.Fatal("missing settlement")
	}
	compare(false)
	order(a, "gather", "t1", 0)
	for i := 0; i < 22; i++ {
		// Motion frames can carry walking, gathering and progress. A
		// successful harvest changes inventory, cooldown, XP and journal.
		was := got.Inventory.Wood
		now = now.Add(game.Step)
		if notices, err := w.Advance(now); err != nil || len(notices) != 0 {
			t.Fatal(err)
		}
		want := w.Snapshot(a, now)
		msg := stream.packet(want)
		if want.Inventory.Wood != was {
			if _, ok := msg.(game.State); !ok || want.Quests[0].Objectives[0].Current != 1 || want.Players[0].HarvestID != "t1" {
				t.Fatal("harvest reward omitted")
			}
			got = want
			break
		}
		f, ok := msg.(motionFrame)
		if !ok || !reflect.DeepEqual(f.Players, want.Players) {
			t.Fatal("missing gather progress")
		}
		got.Players, got.Tick, got.World = f.Players, f.Tick, f.World
	}
	if got.Inventory.Wood != 1 {
		t.Fatal("harvest timeout")
	}
	compare(false)
	if got.Players[0].HarvestID != "" {
		t.Fatal("compact frame retained last harvest")
	}
	now = now.Add(game.Regrowth)
	compare(true)
	if !got.Nodes[0].Ready {
		t.Fatal("missing regrowth")
	}
	// Skips, backwards ticks and a different recipient cannot reuse the baseline.
	other := w.Snapshot(b, now)
	other.Tick = got.Tick + 1
	later := got
	later.Tick += 5
	for _, s := range []game.State{other, later, got} {
		if _, ok := stream.packet(s).(game.State); !ok {
			t.Fatal("reused stale baseline")
		}
	}
}

func TestMotionStreamConnections(t *testing.T) {
	for _, account := range []bool{false, true} {
		launch := economyVillage(t, filepath.Join(t.TempDir(), "motion.db"), account)
		join, stop := launch()
		c, first := join("Fern")
		if !first.MotionSupported {
			t.Fatal("missing capability")
		}
		c.send(`{"type":"motion","enabled":true}`)
		// The first full state after the command establishes a baseline.
		c.until(func(r response) bool { return r.Type == "state" })
		firstMotion := c.until(func(r response) bool { return r.Type == "motion" })
		if firstMotion.You != "Fern" || firstMotion.World.ID != game.WorldID || len(firstMotion.Players) != 1 || len(firstMotion.Quests) != 0 {
			t.Fatal("wrong motion frame")
		}
		c.send(`{"type":"motion","enabled":false}`)
		for i := 0; ; i++ {
			if i > 10 {
				t.Fatal("could not turn off motion updates")
			}
			r := c.until(func(r response) bool { return r.Type == "motion" || r.Type == "state" })
			if r.Type == "state" {
				break
			}
		}
		for range 3 {
			c.until(func(r response) bool { return r.Type == "state" })
		}
		c.send(`{"type":"motion","enabled":true}`)
		c.until(func(r response) bool { return r.Type == "motion" })
		other, initial := join("Pip")
		if !initial.MotionSupported || initial.Type != "state" {
			t.Fatal("missing legacy baseline")
		}
		for range 4 {
			r := other.until(func(r response) bool { return r.Type == "state" })
			if r.You != "Pip" || len(r.Quests) == 0 || len(r.Players) != 2 {
				t.Fatal("legacy state changed")
			}
			// Authentication can take multiple ticks. Drain any frames sent
			// while Pip was still signing in, then compare the same tick.
			for {
				frame := c.until(func(r response) bool { return r.Type == "state" || r.Type == "motion" })
				if frame.Tick < r.Tick {
					continue
				}
				if frame.Tick != r.Tick || frame.You != "Fern" || !reflect.DeepEqual(r.Players, frame.Players) {
					t.Fatal("different views on the same tick")
				}
				break
			}
		}
		other.conn.CloseNow()
		c.conn.CloseNow()
		stop()
		join, stop = launch()
		c, first = join("Fern")
		if first.Type != "state" || first.You != "Fern" || len(first.Quests) == 0 {
			t.Fatal("no full baseline after reconnect")
		}
		for range 3 {
			c.until(func(r response) bool { return r.Type == "state" })
		}
		c.conn.CloseNow()
		stop()
	}
}

func TestMotionCommandRequiresBoolean(t *testing.T) {
	for _, bad := range []string{`{"type":"motion"}`, `{"type":"motion","enabled":1}`, `{"type":"motion","enabled":"true"}`, `{"type":"motion","enabled":true,"name":"Pip"}`} {
		if _, err := decode([]byte(bad)); err == nil {
			t.Fatal("accepted", bad)
		}
	}
}
