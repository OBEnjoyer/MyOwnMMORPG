// Package game owns the rules and durable state of a single Bellwater village.
// The caller serializes access. No socket or wall clock is needed to simulate it.
package game

import "slices"

// East of the valley, the Larkcross road and the underground branch
// have separate outlines. There is no north entrance to the Hollow.
const Width, Height = 56, 29
const ValleyWidth = 33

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
	if p.larkcross() {
		return p.townWall()
	}
	if p.X >= ValleyWidth {
		return p.hollowWall()
	}
	return p.ridge() || p.scarp() || p.Y >= 3 && p.Y <= 5 && ((p.X >= 3 && p.X <= 5) || (p.X >= 9 && p.X <= 11))
}

// Scenery lists solid cells in row order for route previews. The integration
// test compares it directly to the bounds emitted by the built Godot scene.
func Scenery() []Tile {
	return slices.Clone(permanentScenery)
}

func (p Tile) ground() bool {
	if !p.InBounds() {
		return false
	}
	if p.X == 15 && p.Y != 8 && p.Y != 23 {
		return false
	}
	return !p.solid()
}

// Only permanent obstacles belong here. Journal gates are checked
// for the requesting character both when routing and when stepping.
// One blocked cell of padding lets searches inspect all four neighbors
// of a valid tile, including at the outer edge of the map.
var staticBlocked [Height + 2][Width + 2]bool

func (p Tile) open() bool {
	return p.InBounds() && !staticBlocked[p.Y+1][p.X+1]
}

func (p Tile) unoccupied() bool {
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
	return routeVia(start, goal, 0)
}

func routeVia(start Tile, goal func(Tile) bool, locks gateLocks) ([]Tile, bool) {
	// A migration may start on occupied ground. Only the neighbors
	// need to be walkable, but all indices must be inside the grid.
	if !start.InBounds() {
		return nil, false
	}
	// Store small coordinates and parent indices in the search queue.
	// An oversized map fails the typed constant check at build time.
	const cells uint16 = Width * Height
	type visit struct {
		x, y, parent uint16
	}
	var queue [cells]visit
	// Copy the obstacles for this search. A tile that fails a personal
	// gate check stays unavailable for the remainder of this route.
	seen := staticBlocked
	queue[0] = visit{uint16(start.X), uint16(start.Y), 0}
	seen[start.Y+1][start.X+1] = true
	tail := 1
	for head := 0; head < tail; head++ {
		p := Tile{int(queue[head].x), int(queue[head].y)}
		if goal(p) {
			if head == 0 {
				return nil, true
			}
			length := 0
			for i := uint16(head); i > 0; i = queue[i].parent {
				length++
			}
			path := make([]Tile, length)
			for i := uint16(head); i > 0; i = queue[i].parent {
				length--
				path[length] = Tile{int(queue[i].x), int(queue[i].y)}
			}
			return path, true
		}
		for _, n := range p.neighbors() {
			if seen[n.Y+1][n.X+1] {
				continue
			}
			seen[n.Y+1][n.X+1] = true
			if locks != 0 && locks.restricted(n) != nil {
				continue
			}
			queue[tail] = visit{uint16(n.X), uint16(n.Y), uint16(head)}
			tail++
		}
	}
	return nil, false
}

// InBounds checks the valley, the town and the narrower eastern spur.
// It includes occupied tiles but excludes the unused corners of the grid.
func (p Tile) InBounds() bool {
	return p.X >= 0 && p.X < Width && p.Y >= 0 && p.Y < Height &&
		(p.X < ValleyWidth || p.larkcross() || p.hollow())
}
