package game

import (
	"errors"
	"slices"
)

// Bracken Rise starts east of the old village boundary. The outer edge
// and the stone ridge enclose Starwell except for one opening at (29,6).
var (
	starwellDoor      = Tile{29, 6}
	lowmereDoor       = Tile{10, 17}
	errStarwellLocked = errors.New("Finish A Lantern for the Ridge to enter Starwell.")
	errLowmereLocked  = errors.New("Finish Beneath the Ferry Wake to enter Lowmere.")
)

type Gate struct {
	Tile
	ID    string `json:"id"`
	Quest string `json:"quest"`
	Open  bool   `json:"open"`
}

type MapView struct {
	Width     int    `json:"width"`
	Height    int    `json:"height"`
	Region    string `json:"region"`
	Gate      Gate   `json:"gate"`
	SouthGate Gate   `json:"south_gate"`
}

func (p Tile) ridge() bool {
	return p.X == 27 && p.Y <= 6 || p.Y == 6 && p.X >= 28 && p != starwellDoor
}

func (p Tile) beyondGate() bool {
	return p == starwellDoor || p.X >= 28 && p.Y < 6
}

func (p Tile) scarp() bool {
	return p.Y == lowmereDoor.Y && p != lowmereDoor && p.X != 15
}

func (p Tile) southern() bool {
	return p == lowmereDoor || p.Y > lowmereDoor.Y
}

func (p Tile) region() string {
	if p.Y > lowmereDoor.Y {
		return "lowmere"
	}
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

func (j Journal) lowmere() bool {
	return j["soundings"].Status == "complete"
}

func (j Journal) restricted(p Tile) error {
	if p.beyondGate() && !j.starwell() {
		return errStarwellLocked
	}
	if p.southern() && !j.lowmere() {
		return errLowmereLocked
	}
	return nil
}

func (j Journal) walkable(p Tile) bool {
	return p.open() && j.restricted(p) == nil
}

func (c Character) mapView() MapView {
	return MapView{
		Width: Width, Height: Height, Region: c.Tile.region(),
		Gate:      Gate{starwellDoor, "starwell", "lantern", c.Quests.starwell()},
		SouthGate: Gate{lowmereDoor, "lowmere", "soundings", c.Quests.lowmere()},
	}
}

// Each story can be completed independently. Precompute the four
// combinations and return a private slice for each player.
var (
	permanentScenery = scenery(false, false)
	lockedScenery    = scenery(true, true)
	starwellLocked   = scenery(true, false)
	lowmereLocked    = scenery(false, true)
)

func (j Journal) blocked() []Tile {
	switch {
	case j.starwell() && j.lowmere():
		return Scenery()
	case j.starwell():
		return slices.Clone(lowmereLocked)
	case j.lowmere():
		return slices.Clone(starwellLocked)
	}
	return slices.Clone(lockedScenery)
}

func scenery(lockStarwell, lockLowmere bool) []Tile {
	out := make([]Tile, 0, 62)
	for y := range Height {
		for x := range Width {
			p := Tile{x, y}
			if p.solid() || (p == starwellDoor && lockStarwell) || (p == lowmereDoor && lockLowmere) {
				out = append(out, p)
			}
		}
	}
	return out
}
