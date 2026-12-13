package game

import (
	"slices"
	"testing"
)

// Keep the old end points alongside routes through both new gates.
func BenchmarkVillageRoutes(b *testing.B) {
	start := Tile{10, 8}
	for _, test := range []struct {
		name    string
		dest    Tile
		found   bool
		journal Journal
	}{
		{"next", Tile{11, 8}, true, nil},
		{"east", Tile{32, 8}, true, nil},
		{"locked", Tile{29, 4}, false, nil},
		{"lowmere", Tile{32, 28}, true, lowmereJournal(false, true)},
		{"hollow", Tile{42, 27}, true, hollowJournal(false)},
		{"larkcross", Tile{55, 8}, true, nil},
	} {
		b.Run(test.name, func(b *testing.B) {
			b.ReportAllocs()
			goal := func(p Tile) bool { return p == test.dest }
			for b.Loop() {
				path, ok := test.journal.route(start, goal)
				if ok != test.found || ok && path[len(path)-1] != test.dest {
					b.Fatal("route")
				}
			}
		})
	}
}

// Compare cached geometry to the live catalog, including the holes
// in the expanded map and a one-tile border outside its bounds.
func TestOpenGroundMatchesCatalog(t *testing.T) {
	for y := -1; y <= Height; y++ {
		for x := -1; x <= Width; x++ {
			p := Tile{x, y}
			if p.open() != p.unoccupied() {
				t.Fatal("stale terrain", p)
			}
		}
	}
}

// Build one reference tree per gate combination. Retain complete paths
// in a map so neither the compact queue nor its parent links are used.
func referenceRoutes(start Tile, allowed func(Tile) bool) map[Tile][]Tile {
	paths := map[Tile][]Tile{start: nil}
	queue := []Tile{start}
	for len(queue) > 0 {
		p := queue[0]
		queue = queue[1:]
		// The tie order is part of the route preview contract.
		for _, d := range []Tile{{1, 0}, {-1, 0}, {0, 1}, {0, -1}} {
			n := p.add(d)
			if _, seen := paths[n]; seen || !allowed(n) {
				continue
			}
			paths[n] = append(slices.Clip(paths[p]), n)
			queue = append(queue, n)
		}
	}
	return paths
}

// Exercise every destination using the live catalog and three story
// states directly, without the compiled grid or journal mask.
func TestRouteMatchesDirectAccess(t *testing.T) {
	start := Tile{10, 8}
	for _, star := range []bool{false, true} {
		for stage, journal := range []Journal{lowmereJournal(star, false), lowmereJournal(star, true), hollowJournal(star)} {
			allowed := func(p Tile) bool {
				return p.unoccupied() && (star || !p.beyondGate()) &&
					(stage >= 1 || !p.southern()) && (stage == 2 || p.X < ValleyWidth || p.Y <= 16)
			}
			reference := referenceRoutes(start, allowed)
			for y := range Height {
				for x := range Width {
					dest := Tile{x, y}
					goal := func(p Tile) bool { return p == dest }
					want, reachable := reference[dest]
					got, ok := journal.route(start, goal)
					if ok != reachable || !slices.Equal(got, want) {
						t.Fatalf("different route to %v with Starwell %t, southern stage %d: %v vs %v", dest, star, stage, got, want)
					}
				}
			}
		}
	}
}

// Keep tie-breaking stable for auto-walk and multi-tile interaction goals.
func TestRouteChoiceAndOwnership(t *testing.T) {
	if _, ok := route(Tile{Width, Height}, Tile.open); ok {
		t.Fatal("out of bounds")
	}
	start := Tile{10, 8}
	goal := func(p Tile) bool { return p == (Tile{11, 9}) || p == (Tile{9, 9}) }
	for range 2 {
		path, ok := route(start, goal)
		if !ok || !slices.Equal(path, []Tile{{11, 8}, {11, 9}}) {
			t.Fatal("unexpected route", path)
		}
		path[0] = Tile{-1, -1}
	}
	if path, ok := route(start, func(p Tile) bool { return p == start }); !ok || len(path) != 0 {
		t.Fatal("already there")
	}
	// An old character standing on a newly occupied cell must be able
	// to start there and migrate to the nearest open neighbor.
	if path, ok := route(Tile{12, 6}, Tile.open); !ok || !slices.Equal(path, []Tile{{13, 6}}) {
		t.Fatal("migration", path)
	}
}
