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
	hollowDoor        = Tile{ValleyWidth, 23}
	errStarwellLocked = errors.New("Finish A Lantern for the Ridge to enter Starwell.")
	errLowmereLocked  = errors.New("Finish Beneath the Ferry Wake to enter Lowmere.")
	errHollowLocked   = errors.New("Finish The Cold Light Below to enter Bellglass Hollow.")
)

type Gate struct {
	Tile
	ID    string `json:"id"`
	Quest string `json:"quest"`
	Open  bool   `json:"open"`
}

type MapView struct {
	Width      int    `json:"width"`
	Height     int    `json:"height"`
	Region     string `json:"region"`
	Gate       Gate   `json:"gate"`
	SouthGate  Gate   `json:"south_gate"`
	HollowGate Gate   `json:"hollow_gate"`
}

func (p Tile) ridge() bool {
	return p.X == 27 && p.Y <= 6 || p.Y == 6 && p.X >= 28 && p.X < ValleyWidth && p != starwellDoor
}

func (p Tile) larkcross() bool {
	return p.X >= ValleyWidth && p.X < Width && p.Y >= 0 && p.Y < 17
}

// Ground footprints, including any steps, awnings or storage at street
// level. Leave the east road, cross street and tower approach clear.
var townBlocks = [...]struct{ x, y, w, h int }{
	{33, 0, 1, 7}, // backs the ridge around Starwell
	{35, 2, 4, 4}, {40, 2, 3, 4}, {46, 1, 5, 5}, {52, 2, 3, 4},
	{35, 11, 4, 4}, {40, 12, 3, 3}, {46, 11, 4, 4}, {51, 11, 4, 4},
}

func (p Tile) townWall() bool {
	for _, b := range townBlocks {
		if p.X >= b.x && p.X < b.x+b.w && p.Y >= b.y && p.Y < b.y+b.h {
			return true
		}
	}
	return false
}

func (p Tile) hollow() bool {
	return p.X >= ValleyWidth && p.X <= 42 && p.Y >= 19 && p.Y <= 27
}

func (p Tile) beyondGate() bool {
	return p == starwellDoor || p.X >= 28 && p.X < ValleyWidth && p.Y < 6
}

func (p Tile) hollowWall() bool {
	if !p.hollow() {
		return false
	}
	switch p.X {
	case ValleyWidth:
		return p != hollowDoor
	case 36:
		return p.Y == 21 || p.Y == 22 || p.Y == 24 || p.Y == 25
	case 38:
		return p.Y < 21 || p.Y > 25
	case 40:
		return p.Y == 22 || p.Y == 24
	}
	return false
}

func (p Tile) scarp() bool {
	return p.Y == lowmereDoor.Y && p != lowmereDoor && p.X != 15
}

func (p Tile) southern() bool {
	return p == lowmereDoor || p.Y > lowmereDoor.Y
}

func (p Tile) region() string {
	if p.larkcross() {
		return "larkcross"
	}
	if p.X > hollowDoor.X {
		return "hollow"
	}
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

func (j Journal) hollow() bool {
	return j["coldlight"].Status == "complete"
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
	if p.hollow() && locks&lockHollow != 0 {
		return errHollowLocked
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
	return routeVia(start, goal, j.locks())
}

func (c Character) mapView() MapView {
	return MapView{
		Width: Width, Height: Height, Region: c.Tile.region(),
		Gate:       Gate{starwellDoor, "starwell", "lantern", c.Quests.starwell()},
		SouthGate:  Gate{lowmereDoor, "lowmere", "soundings", c.Quests.lowmere()},
		HollowGate: Gate{hollowDoor, "hollow", "coldlight", c.Quests.hollow()},
	}
}

type gateLocks uint8

const (
	lockRidge gateLocks = 1 << iota
	lockSouth
	lockHollow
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
	if !j.hollow() {
		locks |= lockHollow
	}
	return locks
}

func (j Journal) blocked() []Tile {
	return slices.Clone(sceneryByLocks[j.locks()])
}

func scenery(locks gateLocks) []Tile {
	out := make([]Tile, 0, 210)
	for y := range Height {
		for x := range Width {
			p := Tile{x, y}
			if p.solid() || p == starwellDoor && locks&lockRidge != 0 ||
				p == lowmereDoor && locks&lockSouth != 0 || p == hollowDoor && locks&lockHollow != 0 {
				out = append(out, p)
			}
		}
	}
	return out
}
