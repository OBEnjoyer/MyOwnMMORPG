class_name Grid
extends RefCounted
## Static description of the Bellwater village grid (protocol v1 contract).
## Used for rendering and for movement *previews* only. The server decides
## every real position.

## DEV-035: the bounding box reaches x = 55 for Larkcross, an open town east
## of Bracken Rise (x 33..55, y 0..16). Bellglass Hollow (DEV-031) stays a
## spur under the eastern hills (x 33..42, y 19..27); every other tile east
## of x = 32 is off the grid. The ridge and escarpment still end at x = 32.
const WIDTH := 56
const VALLEY_WIDTH := 33   # DEV-023: Bracken Rise extends the village east to x = 32
const HEIGHT := 29   # DEV-029: Lowmere extends the map south to y = 28
const RIVER_X := 15
const BRIDGE := Vector2i(15, 8)
const SPAWN := Vector2i(10, 8)
const HOUSES := [Rect2i(3, 3, 3, 3), Rect2i(9, 3, 3, 3)]
const BRIDGE_HEIGHT := 0.16
## DEV-023 Bracken Rise. The stone ridge closes the Starwell (x 28..32,
## y 0..5): a wall at x = 27 for y 0..6 and along y = 6 for x 28..32, with
## one gate at (29, 6). The ridge is permanent scenery; the gate is solid only
## while the server lists it in state.blocked (locked characters).
const RIDGE_X := 27
const RIDGE_Y := 6
const GATE := Vector2i(29, 6)
const STARWELL := Rect2i(28, 0, 5, 6)
const EAST_POND := Vector2i(30, 13)   # the dace pool: a one-tile pond on dry ground
## DEV-029 Lowmere. A natural escarpment closes the village along y = 17,
## broken only by the south gate (10, 17) and the river at x = 15. South of
## it lies Lowmere (y 18..28), crossed by a second bridge at (15, 23). The
## gate, like the Starwell's, is solid only while the server lists it in
## state.blocked (characters who have not opened it).
const ESCARPMENT_Y := 17
const SOUTH_GATE := Vector2i(10, 17)
const SOUTH_BRIDGE := Vector2i(15, 23)
## DEV-031 Bellglass Hollow: a cave entered from the Lowmere track through
## a mouth at (33, 23) in a rock wall down x = 33. The mouth, like the other
## gates, is solid only while the server lists it in state.blocked. Inside,
## ten rock pillars stand in two staggered rows before the Cairnweaver.
const HOLLOW := Rect2i(33, 19, 10, 9)
const HOLLOW_GATE := Vector2i(33, 23)
const HOLLOW_PILLARS: Array[Vector2i] = [Vector2i(36, 21), Vector2i(36, 22), Vector2i(36, 24), Vector2i(36, 25),
	Vector2i(38, 19), Vector2i(38, 20), Vector2i(38, 26), Vector2i(38, 27), Vector2i(40, 22), Vector2i(40, 24)]
## DEV-035 Larkcross: an open town (no gate) where the east road (y = 8)
## crosses a north-south street (x = 44). Its stone wall down x = 33
## (y 0..6) backs the ridge around the Starwell. Each block is a solid
## ground footprint (x, y, w, h): the wall, seven buildings and the 3x3 bell
## tower at (40, 12). The square between them stays open, and the tile
## north of the tower (41, 11) is reserved for a later story.
const LARKCROSS := Rect2i(33, 0, 23, 17)
const TOWN_STREET_X := 44
const TOWN_TOWER := Rect2i(40, 12, 3, 3)
const TOWN_SERVICE := Vector2i(41, 11)
const TOWN_BLOCKS: Array[Rect2i] = [Rect2i(33, 0, 1, 7), Rect2i(35, 2, 4, 4), Rect2i(40, 2, 3, 4), Rect2i(46, 1, 5, 5),
	Rect2i(52, 2, 3, 4), Rect2i(35, 11, 4, 4), TOWN_TOWER, Rect2i(46, 11, 4, 4), Rect2i(51, 11, 4, 4)]
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


## On the grid: the valley (x 0..32, y 0..28), Larkcross or the Bellglass
## Hollow spur.
static func in_bounds(t: Vector2i) -> bool:
	if t.x < 0 or t.y < 0 or t.y >= HEIGHT:
		return false
	return t.x < VALLEY_WIDTH or LARKCROSS.has_point(t) or HOLLOW.has_point(t)


static func is_house(t: Vector2i) -> bool:
	for r: Rect2i in HOUSES:
		if r.has_point(t):
			return true
	return false


## Permanent ridge stones (the gate tile is not one of them).
static func is_ridge(t: Vector2i) -> bool:
	if t == GATE:
		return false
	return (t.x == RIDGE_X and t.y >= 0 and t.y <= RIDGE_Y) or (t.y == RIDGE_Y and t.x > RIDGE_X and t.x < VALLEY_WIDTH)


## Permanent escarpment rocks along y = 17 (not the south gate, not the river).
static func is_escarpment(t: Vector2i) -> bool:
	return t.y == ESCARPMENT_Y and t.x >= 0 and t.x < VALLEY_WIDTH and t != SOUTH_GATE and t.x != RIVER_X


## DEV-031: the hollow's rock wall down x = 33 (not its mouth) and its pillars.
static func is_hollow_rock(t: Vector2i) -> bool:
	if not HOLLOW.has_point(t):
		return false
	return (t.x == HOLLOW.position.x and t != HOLLOW_GATE) or HOLLOW_PILLARS.has(t)


## DEV-035: a solid Larkcross footprint (the town wall, a building or the tower).
static func is_town_block(t: Vector2i) -> bool:
	if not LARKCROSS.has_point(t):
		return false
	for r: Rect2i in TOWN_BLOCKS:
		if r.has_point(t):
			return true
	return false


## A bridge deck over the river (the village bridge or Lowmere's).
static func is_bridge(t: Vector2i) -> bool:
	return t == BRIDGE or t == SOUTH_BRIDGE


## Every permanent solid scenery tile (houses, ridge, escarpment, the
## hollow's rock and the Larkcross blocks), in row order: the static
## collision manifest shared with the server (207).
static func permanent_solids() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in HEIGHT:
		for x in WIDTH:
			var t := Vector2i(x, y)
			if is_house(t) or is_ridge(t) or is_escarpment(t) or is_hollow_rock(t) or is_town_block(t):
				out.append(t)
	return out


## The named area a tile belongs to (matches state.map.region).
static func region_of(t: Vector2i) -> String:
	if LARKCROSS.has_point(t):
		return "larkcross"
	if t.x > HOLLOW_GATE.x:
		return "hollow"
	if t.y > ESCARPMENT_Y:
		return "lowmere"
	if STARWELL.has_point(t):
		return "starwell"
	return "bracken" if t.x >= 21 else "bellwater"


static func is_river(t: Vector2i) -> bool:
	return t.x == RIVER_X and not is_bridge(t)


static func is_terrain_blocked(t: Vector2i) -> bool:
	return is_river(t) or is_house(t) or is_ridge(t) or is_escarpment(t) or is_hollow_rock(t) or is_town_block(t)


## node_tiles: Dictionary of Vector2i -> node id. Resource nodes block movement.
static func is_walkable(t: Vector2i, node_tiles: Dictionary = {}) -> bool:
	return in_bounds(t) and not is_terrain_blocked(t) and not node_tiles.has(t)


static func surface_height(t: Vector2i) -> float:
	return BRIDGE_HEIGHT if is_bridge(t) else 0.0


static func tile_to_world(t: Vector2i) -> Vector3:
	return Vector3(t.x, surface_height(t), t.y)


static func world_to_tile(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x), roundi(p.z))


## Breadth-first cardinal path from start to goal. Excludes start, includes goal.
## Returns an empty array when unreachable or already there.
static func find_path(start: Vector2i, goal: Vector2i, node_tiles: Dictionary = {}) -> Array[Vector2i]:
	var empty: Array[Vector2i] = []
	if start == goal or not is_walkable(goal, node_tiles):
		return empty
	return _bfs(start, func(t: Vector2i) -> bool: return t == goal, node_tiles)


## Path to the nearest walkable tile cardinally adjacent to target.
## Empty when already adjacent or unreachable; check is_adjacent() to tell apart.
static func approach_path(start: Vector2i, target: Vector2i, node_tiles: Dictionary = {}) -> Array[Vector2i]:
	var empty: Array[Vector2i] = []
	if is_adjacent(start, target):
		return empty
	return _bfs(start, func(t: Vector2i) -> bool: return is_adjacent(t, target), node_tiles)


static func is_adjacent(a: Vector2i, b: Vector2i) -> bool:
	return absi(a.x - b.x) + absi(a.y - b.y) == 1


static func _bfs(start: Vector2i, is_goal: Callable, node_tiles: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var came := {start: start}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		if cur != start and is_goal.call(cur):
			var step := cur
			while step != start:
				result.push_front(step)
				step = came[step]
			return result
		for d: Vector2i in DIRS:
			var nxt: Vector2i = cur + d
			if came.has(nxt) or not is_walkable(nxt, node_tiles):
				continue
			came[nxt] = cur
			queue.append(nxt)
	return result
