extends RefCounted

var t

const NODES := {
	Vector2i(7, 7): "t1", Vector2i(4, 10): "t2", Vector2i(12, 12): "t3",
	Vector2i(12, 6): "r1", Vector2i(17, 7): "r2", Vector2i(18, 10): "r3",
}


func test_blocked_tiles_match_contract() -> void:
	t.check(Grid.is_walkable(Grid.SPAWN, NODES), "spawn walkable")
	t.check(Grid.is_walkable(Vector2i(15, 8), NODES), "bridge walkable")
	for y in Grid.HEIGHT:
		if y != Grid.BRIDGE.y and y != Grid.SOUTH_BRIDGE.y:
			t.check(not Grid.is_walkable(Vector2i(15, y)), "river blocks y=%d" % y)
	for x in [3, 4, 5, 9, 10, 11]:
		for y in [3, 4, 5]:
			t.check(not Grid.is_walkable(Vector2i(x, y)), "house blocks %d,%d" % [x, y])
	t.check(Grid.is_walkable(Vector2i(6, 4)), "between houses walkable")
	t.check(not Grid.is_walkable(Vector2i(7, 7), NODES), "node tile blocks")
	t.check(not Grid.is_walkable(Vector2i(-1, 0)) and not Grid.is_walkable(Vector2i(Grid.WIDTH, 0)) and not Grid.is_walkable(Vector2i(0, 17)) and Grid.is_walkable(Vector2i(21, 0)), "out of bounds past x = 32; Bracken Rise is walkable")


func test_path_crosses_bridge_cardinally() -> void:
	var path := Grid.find_path(Vector2i(10, 8), Vector2i(18, 8), NODES)
	t.eq(path.size(), 8, "shortest path length")
	t.check(path.has(Vector2i(15, 8)), "uses bridge")
	var prev := Vector2i(10, 8)
	for step in path:
		t.check(Grid.is_adjacent(prev, step), "cardinal step %s->%s" % [prev, step])
		prev = step
	var around := Grid.find_path(Vector2i(14, 2), Vector2i(16, 2), NODES)
	t.check(around.has(Vector2i(15, 8)), "detours via bridge")


func test_unreachable_and_trivial() -> void:
	t.eq(Grid.find_path(Vector2i(10, 8), Vector2i(10, 8)).size(), 0, "already there")
	t.eq(Grid.find_path(Vector2i(10, 8), Vector2i(15, 3)).size(), 0, "river goal unreachable")


func test_approach_node() -> void:
	var path := Grid.approach_path(Vector2i(10, 8), Vector2i(7, 7), NODES)
	t.check(path.size() > 0 and Grid.is_adjacent(path[-1], Vector2i(7, 7)), "ends adjacent to tree")
	t.eq(path.size(), 3, "nearest approach is 3 steps")
	t.eq(Grid.approach_path(Vector2i(8, 7), Vector2i(7, 7), NODES).size(), 0, "already adjacent")


func test_world_mapping() -> void:
	t.eq(Grid.tile_to_world(Vector2i(10, 8)), Vector3(10, 0, 8), "tile centre")
	t.eq(Grid.world_to_tile(Vector3(9.6, 0, 8.4)), Vector2i(10, 8), "rounds to nearest tile")
	t.check(Grid.surface_height(Grid.BRIDGE) > 0.0, "bridge deck raised")
