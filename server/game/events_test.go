package game

import (
	"errors"
	"testing"
)

func TestEventRollsAndBoundedWait(t *testing.T) {
	w := memory(t)
	for i, item := range eventItems {
		w.roll = func(n int) int { return min(i, n-1) }
		var e Happenings
		for n := 1; n <= 7; n++ {
			w.rollEvent(&e)
			if n < 3 && e.offer() != nil {
				t.Fatal("event before third harvest")
			}
		}
		if !e.valid() || e.offer() == nil || e.Item != item || e.Sequence != 1 {
			t.Fatal("gift or cadence", e)
		}
		old := e
		for range 25 {
			w.rollEvent(&e)
		}
		if e != old {
			t.Fatal("stacked or changed outstanding event")
		}
	}
	for _, bad := range []Happenings{
		{Practice: 7}, {Practice: -1}, {Item: "fish"}, {Story: "float", Item: "fish"},
		{Story: "unknown", Sequence: 1, Item: "fish"}, {Story: "parcel", Sequence: 1, Item: "heartwood"},
	} {
		if bad.valid() {
			t.Fatal("accepted corrupt event")
		}
	}
}

func TestEventIsolationAtomicRewardAndDismissal(t *testing.T) {
	w := memory(t)
	a := enter(t, w, "Fern")
	b := enter(t, w, "Pip")
	w.roll = func(int) int { return 0 }
	slot := w.save.Slots[a]
	slot.Happenings.Practice = 2
	w.save.Slots[a] = slot
	issue(t, w, a, "accept", "frame")
	issue(t, w, a, "gather", "t1")
	steps(t, w, len(w.active[a].path)+11)
	if w.Snapshot(a, epoch).Event != nil {
		t.Fatal("interrupted work created an event")
	}
	steps(t, w, 1)
	first := w.Snapshot(a, epoch)
	if first.Event == nil || w.Snapshot(b, epoch).Event != nil {
		t.Fatal("missing or shared offer")
	}
	accept := Command{Type: "event_accept", ID: first.Event.ID}
	dismiss := Command{Type: "event_dismiss", ID: first.Event.ID}
	if w.Order(b, accept, epoch) == nil {
		t.Fatal("another player accepted")
	}
	w.Leave(a)
	a = enter(t, w, "Fern")
	if *w.Snapshot(a, epoch).Event != *first.Event {
		t.Fatal("reconnect changed offer")
	}
	real := w.commit
	w.commit = func(Save) error { return errors.New("save failed") }
	for _, cmd := range []Command{accept, dismiss} {
		err := w.Order(a, cmd, epoch)
		after := w.Snapshot(a, epoch)
		if !errors.Is(err, ErrStorage) || after.Inventory != first.Inventory || after.Event == nil {
			t.Fatal("lost gift or changed inventory after failed save")
		}
	}
	w.commit = real
	if err := w.Order(a, accept, epoch); err != nil {
		t.Fatal(err)
	}
	if w.Order(a, accept, epoch) == nil || w.Order(a, dismiss, epoch) == nil {
		t.Fatal("event replayed")
	}
	after := w.Snapshot(a, epoch)
	if after.Event != nil || after.Inventory.Wood != 2 || after.XP != first.XP || after.Quests[0].Objectives[0].Current != 1 {
		t.Fatal("wrong event payout or practice credit")
	}
	slot = w.save.Slots[a]
	for range 3 {
		w.rollEvent(&slot.Happenings)
	}
	w.save.Slots[a] = slot
	second := w.Snapshot(a, epoch)
	if second.Event == nil || second.Event.ID == first.Event.ID || w.Order(a, accept, epoch) == nil {
		t.Fatal("stale event accepted")
	}
	dismiss.ID = second.Event.ID
	if err := w.Order(a, dismiss, epoch); err != nil {
		t.Fatal(err)
	}
	if s := w.Snapshot(a, epoch); s.Event != nil || s.Inventory != after.Inventory || s.XP != after.XP {
		t.Fatal("dismissal granted a reward")
	}
}

func TestEventGiftCanFillGatheringStack(t *testing.T) {
	w := memory(t)
	k := enter(t, w, "Fern")
	c := w.save.Slots[k]
	c.Inventory.Wood = MaxStack - 1
	c.Happenings = Happenings{Story: "float", Sequence: 1, Item: "wood"}
	w.save.Slots[k] = c
	issue(t, w, k, "gather", "t1")
	steps(t, w, len(w.active[k].path)+11)
	issue(t, w, k, "event_accept", "float_1")
	notices, err := w.Advance(epoch)
	if err != nil || len(notices) != 1 || w.save.Slots[k].Inventory.Wood != MaxStack || w.save.Slots[k].XP.Woodcutting != 0 {
		t.Fatal("full stack did not stop harvest cleanly", err, notices)
	}
}
