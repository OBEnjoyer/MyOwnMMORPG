package game

import "slices"

// Bracken Rise starts east of the old village boundary. The outer edge
// and the stone ridge enclose Starwell except for one opening at (29,6).
var starwellDoor = Tile{29, 6}

type Gate struct {
	Tile
	ID    string `json:"id"`
	Quest string `json:"quest"`
	Open  bool   `json:"open"`
}

type MapView struct {
	Width  int    `json:"width"`
	Height int    `json:"height"`
	Region string `json:"region"`
	Gate   Gate   `json:"gate"`
}

func (p Tile) ridge() bool {
	return p.X == 27 && p.Y <= 6 || p.Y == 6 && p.X >= 28 && p != starwellDoor
}

func (p Tile) beyondGate() bool {
	return p == starwellDoor || p.X >= 28 && p.Y < 6
}

func (p Tile) region() string {
	if p.beyondGate() && p != starwellDoor {
		return "starwell"
	}
	if p.X >= 21 {
		return "bracken"
	}
	return "bellwater"
}

func (j Journal) starwell() bool {
	return j["lantern"].Status == "complete"
}

func (j Journal) walkable(p Tile) bool {
	return (!p.beyondGate() || j.starwell()) && p.open()
}

func (c Character) mapView() MapView {
	return MapView{Width, Height, c.Tile.region(), Gate{starwellDoor, "starwell", "lantern", c.Quests.starwell()}}
}

// Derive both manifests once. Return independent slices to each client.
var (
	permanentScenery = scenery(false)
	lockedScenery    = scenery(true)
)

func (j Journal) blocked() []Tile {
	if j.starwell() {
		return Scenery()
	}
	return slices.Clone(lockedScenery)
}

func scenery(lockGate bool) []Tile {
	out := make([]Tile, 0, 30)
	for y := range Height {
		for x := range Width {
			p := Tile{x, y}
			if p.solid() || (p == starwellDoor && lockGate) {
				out = append(out, p)
			}
		}
	}
	return out
}
