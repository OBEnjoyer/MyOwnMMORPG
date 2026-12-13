package game

import (
	"errors"
	"slices"
	"testing"
)

func TestLarkcrossFootprintsAndEdges(t *testing.T) {
	blocks := Scenery()
	street := func(p Tile) bool { return p.Y == 8 || p.X == 44 || p == (Tile{41, 11}) }
	walls := 0
	open := 0
	for y := 0; y < 17; y++ {
		for x := 33; x < 56; x++ {
			p := Tile{x, y}
			if !p.InBounds() || p.region() != "larkcross" || p.southern() || p.beyondGate() || p.hollow() {
				t.Fatal("region overlap", p)
			}
			if p.open() {
				if slices.Contains(blocks, p) || !(Journal{}).walkable(p) {
					t.Fatal("unavailable street", p)
				}
				open++
				continue
			}
			if street(p) || !slices.Contains(blocks, p) {
				t.Fatal("blocked road or invisible wall", p)
			}
			walls++
		}
	}
	if walls != 129 || open != 262 {
		t.Fatal("town footprint", walls, open)
	}
	for y := 0; y < 7; y++ {
		if (Tile{33, y}).open() {
			t.Fatal("gap into Starwell", y)
		}
	}
	for x := 33; x < Width; x++ {
		for _, y := range []int{17, 18, 28} {
			if (Tile{x, y}).InBounds() {
				t.Fatal("unexpected branch", x, y)
			}
		}
	}
	// Check all building faces, the prior world boundary and every
	// open edge by issuing the same step a keyboard player sends.
	w := memory(t)
	k := enter(t, w, "Fern")
	issueRun := func(run bool) {
		if err := w.Order(k, Command{Type: "run", Enabled: run}, epoch); err != nil {
			t.Fatal(err)
		}
	}
	for _, run := range []bool{false, true} {
		issueRun(run)
		for y := 0; y < 17; y++ {
			for x := 33; x < 56; x++ {
				p := Tile{x, y}
				if !p.open() {
					continue
				}
				for _, d := range []Tile{{1, 0}, {-1, 0}, {0, 1}, {0, -1}} {
					c := w.save.Slots[k]
					c.Tile = p
					w.save.Slots[k] = c
					first := p.add(d)
					err := w.Order(k, Command{Type: "step", Tile: d}, epoch)
					valid := first.open() && !first.beyondGate() && !first.southern()
					if (err == nil) != valid {
						t.Fatal("step", p, d, err)
					}
					want := p
					if valid {
						want = first
						second := first.add(d)
						if run && second.open() && !second.beyondGate() && !second.southern() {
							want = second
						}
					}
					steps(t, w, 1)
					if w.save.Slots[k].Tile != want {
						t.Fatal("crossed an edge", run, p, d, w.save.Slots[k].Tile, want)
					}
				}
			}
		}
	}
}

func TestLarkcrossWorldBoundary(t *testing.T) {
	w := memory(t)
	k := enter(t, w, "Fern")
	c := w.save.Slots[k]
	c.Tile = Tile{32, 8}
	w.save.Slots[k] = c
	if err := w.Order(k, Command{Type: "move", Tile: Tile{55, 8}}, epoch); err != nil {
		t.Fatal(err)
	}
	commit := w.commit
	w.commit = func(Save) error { return errors.New("unavailable") }
	if _, err := w.Advance(epoch); !errors.Is(err, ErrStorage) || w.save.Slots[k].Tile != c.Tile || w.Snapshot(k, epoch).Map.Region != "bracken" {
		t.Fatal("failed crossing changed position")
	}
	w.commit = commit
	if err := w.Order(k, Command{Type: "move", Tile: Tile{55, 8}}, epoch); err != nil {
		t.Fatal(err)
	}
	steps(t, w, 23)
	if got := w.Snapshot(k, epoch); got.Players[0].Tile != (Tile{55, 8}) || got.Map.Region != "larkcross" {
		t.Fatal(got.Map)
	}
	for _, dest := range []Tile{{33, 6}, {32, 4}, {33, 23}, {39, 21}, {43, 23}, {41, 12}, {35, 2}, {46, 3}, {54, 14}, {44, 17}} {
		if w.Order(k, Command{Type: "move", Tile: dest}, epoch) == nil {
			t.Fatal("bypassed boundary", dest)
		}
	}
	legacy := NewSave()
	legacy.Version = 25
	legacy.Slots[k] = w.save.Slots[k]
	if legacy.MigrateOccupancy() == nil {
		t.Fatal("accepted town in version 25")
	}
	legacy.Slots[k] = c
	if err := legacy.MigrateOccupancy(); err != nil || legacy.Slots[k].Tile != c.Tile {
		t.Fatal(err)
	}
}
