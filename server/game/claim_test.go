package game

import (
	"encoding/json"
	"errors"
	"reflect"
	"testing"
)

// Exercise the claim transaction for every branch of the journal. Individual
// playthroughs test the activities. Here we supply the same resolved events
// directly and reopen a serialized village on each side of every claim.
func TestEveryStoryClaimsOnce(t *testing.T) {
	var disk []byte
	writes := 0
	commit := func(s Save) error {
		if err := s.Validate(); err != nil {
			return err
		}
		b, err := json.Marshal(s)
		if err == nil {
			disk = b
			writes++
		}
		return err
	}
	w, err := New(NewSave(), commit)
	if err != nil {
		t.Fatal(err)
	}
	a := enter(t, w, "Fern")
	b := enter(t, w, "Pip")
	reopen := func() {
		t.Helper()
		var restored Save
		if err := json.Unmarshal(disk, &restored); err != nil {
			t.Fatal(err)
		}
		w, err = New(restored, commit)
		if err != nil {
			t.Fatal(err)
		}
		enter(t, w, "FERN")
		enter(t, w, "pip")
	}

	var expected XP
	for _, q := range stories {
		if len(q.Objectives) == 0 || len(q.Rewards) == 0 {
			t.Fatal("missing requirements or rewards", q.ID)
		}
		issue(t, w, a, "accept", q.ID)
		reject(t, w, a, "complete", q.ID)
		c := w.save.Slots[a]
		for _, o := range q.Objectives {
			for range o.Required + 1 {
				c.record(o.event)
			}
		}
		if err := w.saveCharacter(a, c); err != nil {
			t.Fatal(q.ID, err)
		}
		other := w.Snapshot(b, epoch)
		before := w.Snapshot(a, epoch)
		next := expected
		for id, n := range q.Rewards {
			if next.counter(id) == nil || n <= 0 {
				t.Fatal("invalid reward", q.ID, id)
			}
			*next.counter(id) += n
		}
		count := writes
		w.commit = func(s Save) error {
			if s.Slots[a].Quests.status(q) != "complete" || s.Slots[a].XP != next {
				t.Fatal("status and XP must share a write", q.ID)
			}
			return errors.New("injected storage failure")
		}
		if err := w.Order(a, Command{Type: "complete", ID: q.ID}, epoch); !errors.Is(err, ErrStorage) {
			t.Fatal(q.ID, err)
		}
		checkPending := func() {
			t.Helper()
			got := w.Snapshot(a, epoch)
			if got.XP != expected || !reflect.DeepEqual(got.Quests, before.Quests) || writes != count {
				t.Fatal("failed claim changed progress", q.ID)
			}
		}
		checkPending()
		reopen()
		checkPending()
		issue(t, w, a, "complete", q.ID)
		expected = next
		reject(t, w, a, "complete", q.ID)
		reopen()
		reject(t, w, a, "accept", q.ID)
		reject(t, w, a, "complete", q.ID)
		peer := w.Snapshot(b, epoch)
		if writes != count+1 || w.save.Slots[a].Quests.status(q) != "complete" || w.save.Slots[a].XP != expected ||
			peer.XP != other.XP || !reflect.DeepEqual(peer.Quests, other.Quests) {
			t.Fatal("wrong reward, replay or peer progress", q.ID)
		}
	}
	for _, q := range stories {
		reject(t, w, a, "accept", q.ID)
		reject(t, w, a, "complete", q.ID)
	}
	t.Logf("%d once-only stories across %d reopens", len(stories), len(stories)*2)
}
