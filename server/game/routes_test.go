package game

import (
	"slices"
	"testing"
)

// Keep the old end points alongside a journey using the southern pass.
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
	} {
		b.Run(test.name, func(b *testing.B) {
			b.ReportAllocs()
			goal := func(p Tile) bool { return p == test.dest }
			for b.Loop() {
				path, ok := routeVia(start, goal, test.journal.walkable)
				if ok != test.found || ok && path[len(path)-1] != test.dest {
					b.Fatal("route")
				}
			}
		})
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
