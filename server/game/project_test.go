package game

import (
	"errors"
	"reflect"
	"testing"
	"time"
)

func bellBuilder(t *testing.T, w *World, name string) string {
	t.Helper()
	key := enter(t, w, name)
	c := w.save.Slots[key]
	c.Tile = landing
	c.Inventory = Inventory{Board: 2, Rivets: 1, Chime: 1, Bellwork: 1}
	w.save.Slots[key] = c
	return key
}

func TestProjectContestedDelivery(t *testing.T) {
	w := memory(t)
	a, b := bellBuilder(t, w, "Fern"), bellBuilder(t, w, "Milo")
	for _, k := range []string{a, b} {
		issue(t, w, k, "contribute", "board")
	}
	steps(t, w, fittingSteps-1)
	issue(t, w, a, "contribute", "board")
	notices, err := w.Advance(epoch)
	if err != nil || len(notices) != 1 {
		t.Fatal(notices, err)
	}
	winner := w.save.Contributors["board"]
	loser := notices[0].Key
	if winner == loser || w.save.Slots[winner].Inventory.Board != 1 || w.save.Slots[loser].Inventory.Board != 2 {
		t.Fatal("double charge or missing delivery", w.save)
	}
	for _, k := range []string{a, b} {
		reject(t, w, k, "contribute", "board")
		reject(t, w, k, "contribute", "wood")
	}
	w.Leave(winner)
	s := w.Snapshot(loser, epoch)
	if s.Project.Complete || s.Project.Parts[0].Contributor != w.save.Slots[winner].Name || w.save.regrowth() != Regrowth {
		t.Fatal(s.Project)
	}
	s.Project.Parts[0].Contributor = "changed"
	if w.Snapshot(loser, epoch).Project.Parts[0].Contributor == "changed" {
		t.Fatal("aliased snapshot")
	}
}

func TestProjectCancelAndFailedFinalDelivery(t *testing.T) {
	w := memory(t)
	a := bellBuilder(t, w, "Fern")
	b := enter(t, w, "Milo")
	reject(t, w, b, "contribute", "board")
	issue(t, w, a, "contribute", "board")
	steps(t, w, 2)
	issue(t, w, a, "stop", "")
	steps(t, w, 4)
	issue(t, w, a, "contribute", "board")
	steps(t, w, 3)
	w.Leave(a)
	enter(t, w, "FERN")
	steps(t, w, 2)
	if w.save.Slots[a].Inventory.Board != 2 || len(w.save.Contributors) != 0 {
		t.Fatal("cancelled contribution persisted")
	}
	for _, id := range []string{"board", "bellwork", "rivets"} {
		issue(t, w, a, "contribute", id)
		steps(t, w, fittingSteps)
	}
	before := w.Snapshot(a, epoch)
	issue(t, w, a, "contribute", "chime")
	steps(t, w, fittingSteps-1)
	w.commit = func(staged Save) error {
		if !staged.project().Complete || staged.Slots[a].Inventory.Chime != 0 {
			t.Fatal("incomplete transaction")
		}
		return errors.New("write failed")
	}
	if _, err := w.Advance(epoch); !errors.Is(err, ErrStorage) {
		t.Fatal(err)
	}
	after := w.Snapshot(a, epoch)
	if !reflect.DeepEqual(before.Project, after.Project) || before.Inventory != after.Inventory || w.save.regrowth() != Regrowth {
		t.Fatal("partial bell unlock", after.Project, after.Inventory)
	}
	w.commit = func(s Save) error { return s.Validate() }
	issue(t, w, a, "contribute", "chime")
	steps(t, w, fittingSteps)
	if !w.Snapshot(b, epoch).Project.Complete || w.save.Slots[a].Inventory.Chime != 0 {
		t.Fatal("retry failed")
	}
}

func TestProjectSharedPerkStartsNextStep(t *testing.T) {
	w := memory(t)
	a := bellBuilder(t, w, "Fern")
	b := bellBuilder(t, w, "Milo")
	c := enter(t, w, "Pip")
	for _, id := range []string{"board", "rivets", "bellwork"} {
		issue(t, w, a, "contribute", id)
		steps(t, w, fittingSteps)
	}
	visitor := w.save.Slots[c]
	visitor.Tile = Tile{7, 8}
	w.save.Slots[c] = visitor
	issue(t, w, c, "gather", "t1")
	steps(t, w, 12-fittingSteps)
	issue(t, w, b, "contribute", "chime")
	steps(t, w, fittingSteps)
	finish := epoch.Add(time.Duration(w.tick-1) * Step)
	if w.save.ReadyAt["t1"] != finish.Add(8*time.Second).UnixMilli() || !w.Snapshot(c, finish).Project.Complete {
		t.Fatal("existing resource timer changed", w.save)
	}
	reject(t, w, c, "gather", "t1")
	steps(t, w, 32)
	issue(t, w, c, "gather", "t1")
	steps(t, w, 12)
	finish = epoch.Add(time.Duration(w.tick-1) * Step)
	if w.save.ReadyAt["t1"] != finish.Add(6*time.Second).UnixMilli() {
		t.Fatal("missing shared perk")
	}
	if w.save.Slots[c].Inventory.Wood != 2 || w.save.Slots[c].XP.Woodcutting != 20 {
		t.Fatal("changed practice reward")
	}
	if !w.Snapshot(enter(t, w, "Newcomer"), finish).Project.Complete {
		t.Fatal("new player did not inherit bell")
	}
}

func TestProjectRejectsBrokenLedger(t *testing.T) {
	w := memory(t)
	k := bellBuilder(t, w, "Fern")
	for _, bad := range []map[string]string{nil, {"wood": k}, {"chime": "missing"}, {"board": "FERN"}} {
		save := w.save
		save.Contributors = bad
		if save.Validate() == nil {
			t.Fatal("accepted", bad)
		}
	}
}
