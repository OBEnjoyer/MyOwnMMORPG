// Package game owns the rules and durable state of a single Bellwater village.
// The caller serializes access. No socket or wall clock is needed to simulate it.
package game

import "slices"

const Width, Height = 33, 17

type Tile struct {
	X int `json:"x"`
	Y int `json:"y"`
}

type Resource struct {
	ID   string `json:"id"`
	Kind string `json:"kind"`
	Tile
}

func resource(id string) (Resource, bool) {
	for _, a := range activities {
		if a.ID == id {
			return a, true
		}
	}
	for _, r := range resources {
		if r.ID == id {
			return r, true
		}
	}
	return Resource{}, false
}

func (p Tile) add(other Tile) Tile { return Tile{p.X + other.X, p.Y + other.Y} }

func (p Tile) Cardinal() bool {
	return p == (Tile{1, 0}) || p == (Tile{-1, 0}) || p == (Tile{0, 1}) || p == (Tile{0, -1})
}

func (p Tile) solid() bool {
	return p.ridge() || p.Y >= 3 && p.Y <= 5 && ((p.X >= 3 && p.X <= 5) || (p.X >= 9 && p.X <= 11))
}

// Scenery lists solid cells in row order for route previews. The integration
// test compares it directly to the bounds emitted by the built Godot scene.
func Scenery() []Tile {
	return slices.Clone(permanentScenery)
}

func (p Tile) ground() bool {
	if p.X < 0 || p.Y < 0 || p.X >= Width || p.Y >= Height {
		return false
	}
	if p.X == 15 && p.Y != 8 {
		return false
	}
	return !p.solid()
}

func (p Tile) open() bool {
	if !p.ground() || p == nella.Tile {
		return false
	}
	for _, a := range activities {
		if p == a.Tile {
			return false
		}
	}
	for _, r := range resources {
		if p == r.Tile {
			return false
		}
	}
	for _, m := range monsters {
		if p == m.Tile {
			return false
		}
	}
	return true
}

func (p Tile) neighbors() [4]Tile {
	return [4]Tile{{p.X + 1, p.Y}, {p.X - 1, p.Y}, {p.X, p.Y + 1}, {p.X, p.Y - 1}}
}

func (p Tile) adjacent(other Tile) bool {
	for _, n := range p.neighbors() {
		if other == n {
			return true
		}
	}
	return false
}

// route finds a shortest path, excluding the start. The goal may be a set
// of tiles, e.g. all reachable neighbors of a tree.
func route(start Tile, goal func(Tile) bool) ([]Tile, bool) {
	return routeVia(start, goal, Tile.open)
}

func routeVia(start Tile, goal, walkable func(Tile) bool) ([]Tile, bool) {
	queue := []Tile{start}
	previous := map[Tile]Tile{start: start}
	for head := 0; head < len(queue); head++ {
		p := queue[head]
		if goal(p) {
			var path []Tile
			for p != start {
				path = append(path, p)
				p = previous[p]
			}
			slices.Reverse(path)
			return path, true
		}
		for _, n := range p.neighbors() {
			if _, seen := previous[n]; !seen && walkable(n) {
				previous[n] = p
				queue = append(queue, n)
			}
		}
	}
	return nil, false
}
