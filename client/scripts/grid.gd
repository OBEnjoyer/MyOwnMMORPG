class_name Grid
extends RefCounted
## Static description of the Bellwater village grid (protocol v1 contract).
## Used for rendering and for movement *previews* only. The server decides
## every real position.

const WIDTH := 21
const HEIGHT := 17
const RIVER_X := 15
const BRIDGE := Vector2i(15, 8)
const SPAWN := Vector2i(10, 8)
const HOUSES := [Rect2i(3, 3, 3, 3), Rect2i(9, 3, 3, 3)]
const BRIDGE_HEIGHT := 0.16
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


static func in_bounds(t: Vector2i) -> bool:
	return t.x >= 0 and t.y >= 0 and t.x < WIDTH and t.y < HEIGHT


static func is_house(t: Vector2i) -> bool:
	for r: Rect2i in HOUSES:
		if r.has_point(t):
			return true
	return false


static func is_river(t: Vector2i) -> bool:
	return t.x == RIVER_X and t != BRIDGE


static func is_terrain_blocked(t: Vector2i) -> bool:
	return is_river(t) or is_house(t)


## node_tiles: Dictionary of Vector2i -> node id. Resource nodes block movement.
static func is_walkable(t: Vector2i, node_tiles: Dictionary = {}) -> bool:
	return in_bounds(t) and not is_terrain_blocked(t) and not node_tiles.has(t)


static func surface_height(t: Vector2i) -> float:
	return BRIDGE_HEIGHT if t == BRIDGE else 0.0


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
