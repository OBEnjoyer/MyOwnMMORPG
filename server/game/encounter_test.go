package game

import (
	"errors"
	"testing"
	"time"
)

func challenge(t *testing.T, w *World, k string) {
	t.Helper()
	if err := w.Order(k, Command{Type: "challenge", ID: "reed"}, epoch.Add(time.Duration(w.tick)*Step)); err != nil {
		t.Fatal(err)
	}
}

func TestGuardTimingAndRest(t *testing.T) {
	w := memory(t)
	k := enter(t, w, "Aster")
	challenge(t, w, k)
	guard := Command{Type: "guard"}
	if w.Order(k, guard, epoch) == nil {
		t.Fatal("guard outside duel")
	}
	steps(t, w, 4)
	if !w.save.Slots[k].Tile.adjacent(sprite.Tile) || w.opponent() != "" {
		t.Fatal("engaged early")
	}
	steps(t, w, 1)
	if w.Order(k, guard, epoch) == nil {
		t.Fatal("guard too early")
	}
	steps(t, w, 3)
	s := w.Snapshot(k, epoch)
	if s.Encounter.Opponent != "Aster" || s.Encounter.PulseIn != 4 || s.Encounter.HP != 7 {
		t.Fatal(s)
	}
	if err := w.Order(k, guard, epoch); err != nil {
		t.Fatal(err)
	}
	challenge(t, w, k)
	steps(t, w, 4)
	if e := w.encounter(epoch); e.PlayerHP != 6 || e.Guarding || e.HP != 6 {
		t.Fatal(e)
	}
	steps(t, w, 24)
	at := epoch.Add(time.Duration(w.tick-1) * Step)
	s = w.Snapshot(k, at)
	if s.Encounter.Phase != "rest" || s.Inventory.Chime != 1 || s.XP.Harmony != 25 || w.opponent() != "" {
		t.Fatal(s)
	}
	if w.Order(k, Command{Type: "challenge", ID: "reed"}, at) == nil {
		t.Fatal("ignored cooldown")
	}
	if w.encounter(at.Add(12*time.Second)).Phase != "ready" {
		t.Fatal("did not return")
	}
}

func TestSpriteRecoveryAndAbandon(t *testing.T) {
	w, k := provision(t)
	challenge(t, w, k)
	steps(t, w, 4+24)
	c := w.save.Slots[k]
	if c.Tile != (Tile{10, 8}) || c.Inventory.Wood != 2 || c.Inventory.Ore != 2 || c.Inventory.Chime != 0 || w.active[k].action() != "idle" {
		t.Fatal(c)
	}
	for _, leave := range []bool{true, false} {
		challenge(t, w, k)
		steps(t, w, 6)
		if w.opponent() != k {
			t.Fatal("no opponent")
		}
		if leave {
			w.Leave(k)
			enter(t, w, "Fern")
		} else if err := w.Order(k, Command{Type: "stop"}, epoch); err != nil {
			t.Fatal(err)
		}
		if w.opponent() != "" || w.encounter(epoch).HP != 8 {
			t.Fatal("stale duel")
		}
	}
}

func TestSpriteRaceAndFault(t *testing.T) {
	for _, fail := range []bool{false, true} {
		w := memory(t)
		a, b := enter(t, w, "Aster"), enter(t, w, "Bea")
		for _, k := range []string{a, b} {
			c := w.save.Slots[k]
			c.Tile = Tile{13, 9}
			c.Equipped = "badge"
			w.save.Slots[k] = c
			challenge(t, w, k)
		}
		n, err := w.Advance(epoch)
		if err != nil || len(n) != 1 || w.opponent() == "" {
			t.Fatal(n, err)
		}
		if w.Order(n[0].Key, Command{Type: "guard"}, epoch) == nil {
			t.Fatal("spectator guarded")
		}
		steps(t, w, 14)
		if fail {
			w.commit = func(Save) error { return errors.New("write failure") }
		}
		_, err = w.Advance(epoch.Add(15 * Step))
		total := w.save.Slots[a].Inventory.Chime + w.save.Slots[b].Inventory.Chime
		if fail {
			if !errors.Is(err, ErrStorage) || total != 0 || w.save.ReedReadyAt != 0 || w.opponent() != "" {
				t.Fatal("partial award", err)
			}
		} else if err != nil || total != 1 || w.save.ReedReadyAt == 0 {
			t.Fatal("wrong award", err)
		}
	}
}
