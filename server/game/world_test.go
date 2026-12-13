package game

import (
	"errors"
	"fmt"
	"reflect"
	"testing"
	"time"
)

var epoch = time.Unix(100, 0)

func memory(t *testing.T) *World {
	t.Helper()
	w, err := New(NewSave(), func(Save) error { return nil })
	if err != nil {
		t.Fatal(err)
	}
	return w
}
func enter(t *testing.T, w *World, name string) string {
	t.Helper()
	k, err := w.Join(name)
	if err != nil {
		t.Fatal(err)
	}
	return k
}
func steps(t *testing.T, w *World, n int) {
	t.Helper()
	for range n {
		if _, err := w.Advance(epoch.Add(time.Duration(w.tick) * Step)); err != nil {
			t.Fatal(err)
		}
	}
}

func TestEveryTileAndBridge(t *testing.T) {
	from := Tile{10, 8}
	for x := -1; x <= Width; x++ {
		for y := -1; y <= Height; y++ {
			goal := Tile{x, y}
			path, ok := route(from, func(p Tile) bool { return p == goal })
			if ok != goal.open() {
				t.Fatalf("reachability %v", goal)
			}
			if !ok {
				continue
			}
			prev := from
			bridge := false
			for _, p := range path {
				if !p.open() || !prev.adjacent(p) {
					t.Fatalf("invalid step %v -> %v", prev, p)
				}
				bridge = bridge || p == (Tile{15, 8}) || p == (Tile{15, 23})
				prev = p
			}
			if prev != goal || x > 15 && !bridge {
				t.Fatalf("failed route %v", goal)
			}
		}
	}
}

func TestCommandsAndCancel(t *testing.T) {
	w := memory(t)
	a := enter(t, w, "Fern")
	for _, bad := range []string{"fern", "Felix!", "_bad", "verylongname01234", "", "a\n", "É"} {
		if _, err := w.Join(bad); err == nil {
			t.Fatal(bad)
		}
	}
	for _, p := range []Tile{{-1, 0}, {12, 6}, {7, 7}, {15, 7}, {Width, 16}, {10, 4}, {3, 3}} {
		if err := w.Order(a, Command{Type: "move", Tile: p}, epoch); err == nil {
			t.Fatal(p)
		}
	}
	for i := 0; i < 10; i++ {
		if err := w.Order(a, Command{Type: "move", Tile: Tile{20, 8}}, epoch); err != nil {
			t.Fatal(err)
		}
	}
	if w.save.Slots[a].Tile != (Tile{10, 8}) {
		t.Fatal("moved outside tick")
	}
	steps(t, w, 1)
	if w.save.Slots[a].Tile != (Tile{11, 8}) {
		t.Fatal("wrong speed")
	}
	if err := w.Order(a, Command{Type: "stop"}, epoch); err != nil {
		t.Fatal(err)
	}
	steps(t, w, 3)
	if w.save.Slots[a].Tile != (Tile{11, 8}) {
		t.Fatal("failed to cancel")
	}
	if err := w.Order(a, Command{Type: "gather", ID: "t1"}, epoch); err != nil {
		t.Fatal(err)
	}
	steps(t, w, 6)
	w.Leave(a)
	if err := w.Order(a, Command{Type: "move"}, epoch); err == nil {
		t.Fatal("offline order")
	}
	enter(t, w, "FERN")
	steps(t, w, 10)
	s := w.Snapshot(a, epoch)
	if s.You != "Fern" || s.Inventory.Wood != 0 || s.Players[0].Action != "idle" {
		t.Fatal(s)
	}
}

func TestSingleAwardAndCooldown(t *testing.T) {
	w := memory(t)
	a, b := enter(t, w, "Fern"), enter(t, w, "Bea")
	for i, k := range []string{a, b} {
		c := w.save.Slots[k]
		c.Tile = Tile{6 + 2*i, 7}
		w.save.Slots[k] = c
		for range 4 {
			if err := w.Order(k, Command{Type: "gather", ID: "t1"}, epoch); err != nil {
				t.Fatal(err)
			}
		}
	}
	steps(t, w, 12-1)
	if w.save.Slots[a].Inventory.Wood+w.save.Slots[b].Inventory.Wood != 0 {
		t.Fatal("early reward")
	}
	steps(t, w, 1)
	at := epoch.Add((12 - 1) * Step)
	if w.save.Slots[a].Inventory.Wood+w.save.Slots[b].Inventory.Wood != 1 ||
		w.save.Slots[a].XP.Woodcutting+w.save.Slots[b].XP.Woodcutting != HarvestXP {
		t.Fatal("incorrect award")
	}
	for _, k := range []string{a, b} {
		s := w.Snapshot(k, at)
		if s.Nodes[0].Ready || w.Order(k, Command{Type: "gather", ID: "t1"}, at) == nil {
			t.Fatal("cooldown skipped")
		}
	}
	if !w.Snapshot(a, at.Add(Regrowth)).Nodes[0].Ready {
		t.Fatal("failed regrowth")
	}
}

func TestSaveFailureRollsBack(t *testing.T) {
	w := memory(t)
	a := enter(t, w, "Fern")
	if err := w.Order(a, Command{Type: "gather", ID: "r1"}, epoch); err != nil {
		t.Fatal(err)
	}
	steps(t, w, 3+14-1)
	before := w.save.Slots[a]
	if !before.Tile.adjacent(Tile{12, 6}) || w.active[a].elapsed != 14-1 {
		t.Fatal("setup")
	}
	w.commit = func(Save) error { return errors.New("disk full") }
	if _, err := w.Advance(epoch); !errors.Is(err, ErrStorage) {
		t.Fatal(err)
	}
	if !reflect.DeepEqual(w.save.Slots[a], before) || len(w.save.ReadyAt) != 0 || w.active[a].action() != "idle" {
		t.Fatal("partial commit")
	}
	if _, err := w.Join("Bea"); !errors.Is(err, ErrStorage) || len(w.save.Slots) != 1 {
		t.Fatal("unsaved slot")
	}
}

func TestRegrowthAndApproachForEachNode(t *testing.T) {
	for _, node := range resources {
		if node.work(XP{}).Level > 1 {
			continue
		} // Covered from unlock through restart in gathering tests.
		t.Run(node.ID, func(t *testing.T) {
			w := memory(t)
			k := enter(t, w, "Fern")
			if err := w.Order(k, Command{Type: "gather", ID: node.ID}, epoch); err != nil {
				t.Fatal(err)
			}
			steps(t, w, 35)
			c := w.save.Slots[k]
			if !c.Tile.adjacent(node.Tile) || c.Inventory.Wood+c.Inventory.Ore != 1 ||
				c.XP.Mining+c.XP.Woodcutting != 10 || (c.Inventory.Ore == 1) != (node.Kind == "rock") {
				t.Fatal(c)
			}
			if !reflect.DeepEqual(w.Snapshot(k, epoch).Nodes, w.Snapshot(k, epoch.Add(time.Second)).Nodes) {
				t.Fatal("early regrowth")
			}
		})
	}
}

func BenchmarkSnapshots16(b *testing.B) {
	w, _ := New(NewSave(), func(Save) error { return nil })
	for i := range 16 {
		w.Join(fmt.Sprintf("Guest%d", i))
	}
	for b.Loop() {
		for k := range w.active {
			_ = w.Snapshot(k, epoch)
		}
	}
}
