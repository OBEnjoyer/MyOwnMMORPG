package game

import (
	"bytes"
	"encoding/json"
	"fmt"
	"testing"
)

func TestBroadcastMatchesIndividualViews(t *testing.T) {
	w := memory(t)
	w.Broadcast(epoch, func(string, State) { t.Fatal("empty broadcast") })
	pip := enter(t, w, "Pip")
	fern := enter(t, w, "Fern")
	for i := range 14 {
		enter(t, w, fmt.Sprintf("Aster%d", i))
	}
	c := w.save.Slots[pip]
	c.Bank = Bank{Revision: 1, Items: Inventory{Marks: 13}}
	c.Inventory.Ore = 2
	c.Quests = hollowJournal(true)
	c.Hand = "rain_staff"
	w.save.Slots[pip] = c
	issue(t, w, fern, "friend_add", "Pip")
	issue(t, w, fern, "accept", "frame")
	issue(t, w, fern, "gather", "t1")
	if err := w.Order(pip, Command{Type: "run", Enabled: true}, epoch); err != nil {
		t.Fatal(err)
	}
	if err := w.Order(pip, Command{Type: "move", Tile: Tile{37, 23}}, epoch); err != nil {
		t.Fatal(err)
	}
	if err := w.save.Validate(); err != nil {
		t.Fatal(err)
	}

	encode := func(s State) []byte {
		t.Helper()
		b, err := json.Marshal(s)
		if err != nil {
			t.Fatal(err)
		}
		return b
	}
	var queued State
	var saved []byte
	for range 30 {
		steps(t, w, 1)
		views := map[string]State{}
		w.Broadcast(epoch, func(k string, s State) {
			if _, duplicate := views[k]; duplicate {
				t.Fatal("duplicate", k)
			}
			views[k] = s
		})
		if len(views) != 16 {
			t.Fatal("missing recipient")
		}
		for k, s := range views {
			if !bytes.Equal(encode(s), encode(w.Snapshot(k, epoch))) {
				t.Fatal("transport changed", k)
			}
			if k != pip && (s.Inventory.Ore != 0 || s.Bank.Items.Marks != 0 || s.Map.HollowGate.Open) {
				t.Fatal("Pip's private progress", k)
			}
			if k != fern && (len(s.Friends) > 0 || s.Inventory.Wood != 0) {
				t.Fatal("Fern's private progress", k)
			}
		}
		if saved == nil {
			for _, p := range views[pip].Players {
				if p.Name == "Fern" && p.Gather != nil {
					queued = views[pip]
					saved = encode(queued)
				}
			}
		}
	}
	if saved == nil || w.save.Slots[fern].Inventory.Wood != 1 || w.save.Slots[pip].Tile != (Tile{37, 23}) {
		t.Fatal("exercise a harvest and underground route")
	}
	// A writer may still be encoding the old frame when the next tick
	// runs, a player leaves or a completely new character joins.
	w.Leave(fern)
	enter(t, w, "Yara")
	w.Broadcast(epoch, func(k string, s State) {
		for _, p := range s.Players {
			if p.Name == "Fern" {
				t.Fatal("stale player", k)
			}
		}
	})
	if !bytes.Equal(saved, encode(queued)) {
		t.Fatal("later tick mutated a queued frame")
	}
}

func BenchmarkBroadcast16(b *testing.B) {
	w, err := New(NewSave(), func(Save) error { return nil })
	if err != nil {
		b.Fatal(err)
	}
	for i := range 16 {
		if _, err := w.Join(fmt.Sprintf("Guest%d", i)); err != nil {
			b.Fatal(err)
		}
	}
	for b.Loop() {
		w.Broadcast(epoch, func(string, State) {})
	}
}
