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
	return j.locks().restricted(p)
}

func (locks gateLocks) restricted(p Tile) error {
	if p.beyondGate() && locks&lockRidge != 0 {
		return errStarwellLocked
	}
	if p.southern() && locks&lockSouth != 0 {
		return errLowmereLocked
	}
	return nil
}

func (j Journal) walkable(p Tile) bool {
	return j.locks().walkable(p)
}

func (locks gateLocks) walkable(p Tile) bool {
	return p.open() && locks.restricted(p) == nil
}

// Read the journal once per search. Execution still checks the
// current journal on every tile, including the second step of a run.
func (j Journal) route(start Tile, goal func(Tile) bool) ([]Tile, bool) {
	return routeVia(start, goal, j.locks().walkable)
}

func (c Character) mapView() MapView {
	return MapView{
		Width: Width, Height: Height, Region: c.Tile.region(),
		Gate:      Gate{starwellDoor, "starwell", "lantern", c.Quests.starwell()},
		SouthGate: Gate{lowmereDoor, "lowmere", "soundings", c.Quests.lowmere()},
	}
}

type gateLocks uint8

const (
	lockRidge gateLocks = 1 << iota
	lockSouth
	lockCombinations
)

// Cache each combination of closed gates in row order. Give the
// transport its own copy so it cannot mutate another character's view.
var sceneryByLocks = func() [lockCombinations][]Tile {
	var rows [lockCombinations][]Tile
	for locks := range rows {
		rows[locks] = scenery(gateLocks(locks))
	}
	return rows
}()
var permanentScenery = sceneryByLocks[0]

func (j Journal) locks() gateLocks {
	var locks gateLocks
	if !j.starwell() {
		locks |= lockRidge
	}
	if !j.lowmere() {
		locks |= lockSouth
	}
	return locks
}

func (j Journal) blocked() []Tile {
	return slices.Clone(sceneryByLocks[j.locks()])
}

func scenery(locks gateLocks) []Tile {
	out := make([]Tile, 0, 62)
	for y := range Height {
		for x := range Width {
			p := Tile{x, y}
			if p.solid() || p == starwellDoor && locks&lockRidge != 0 ||
				p == lowmereDoor && locks&lockSouth != 0 {
				out = append(out, p)
			}
		}
	}
	return out
}
