extends SceneTree
## godot --headless --audio-driver Dummy --path client --script res://tests/qa_streets.gd
## Trace a standing villager along continuous tile-centre segments. Nominal
## building footprints alone miss rails, counters and door trim. Pair with
## TestQAStreetRoutes in tools/tests/qa_progress_test.go for server movement.
const ROUTES := {
	"village doors": [Vector2i(2, 6), Vector2i(11, 6)],
	"north porches": [Vector2i(34, 6), Vector2i(55, 6)],
	"south porches": [Vector2i(34, 10), Vector2i(55, 10)],
	"tower steps": [Vector2i(41, 8), Vector2i(41, 11)],
	"through street": [Vector2i(44, 0), Vector2i(44, 16)],
	"shop approach": [Vector2i(47, 8), Vector2i(47, 10)],
}
# An explicit test envelope, independent of animation phase.
const HEIGHTS := [0.45, 1.15, 1.65]
const RADIUS := 0.20
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		printerr("FAIL ", detail)
		failed = true


# Slice a triangle at the selected height. Test the resulting segment
# against the entire route, including between the two cells of a run.
func _gap(a: Vector3, b: Vector3, c: Vector3, start: Vector3, end: Vector3) -> float:
	var y := start.y
	if minf(a.y, minf(b.y, c.y)) > y or maxf(a.y, maxf(b.y, c.y)) <= y:
		return INF
	var cut: Array[Vector3] = []
	var prev := c
	for point: Vector3 in [a, b, c]:
		if (prev.y > y) != (point.y > y):
			cut.append(prev.lerp(point, (y - prev.y) / (point.y - prev.y)))
		prev = point
	var pair := Geometry3D.get_closest_points_between_segments(start, end, cut[0], cut[1])
	return pair[0].distance_to(pair[1])


func _lane(world: WorldBuilder, label: String, first: Vector2i, last: Vector2i) -> void:
	if first.x != last.x and first.y != last.y:
		_check(false, "expected a straight lane")
		return
	var delta := (last - first).sign()
	var tile := first
	while true:
		_check(Grid.is_walkable(tile), "blocked " + label + " at " + str(tile))
		if tile == last:
			break
		tile += delta
	var origin := Grid.tile_to_world(first)
	var target := Grid.tile_to_world(last)
	var bounds := AABB(origin, target - origin).grow(2.0)
	var closest := INF
	var part := ""
	var height := 0.0
	for node: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null or not node.is_visible_in_tree():
			continue
		var transform := node.global_transform
		if not bounds.intersects(transform * node.get_aabb()):
			continue
		var faces := transform * node.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var a := faces[i]
			var b := faces[i + 1]
			var c := faces[i + 2]
			if not bounds.intersects(AABB(a, Vector3.ZERO).expand(b).expand(c)):
				continue
			for y: float in HEIGHTS:
				var gap := _gap(a, b, c, origin + Vector3.UP * y, target + Vector3.UP * y)
				if gap < closest:
					closest = gap
					part = str(node.name)
					height = y
	print(label, " min m ", snappedf(closest, 0.001), " height ", height, " nearest ", part)
	_check(is_finite(closest), "no nearby geometry for " + label)
	_check(closest >= RADIUS, "insufficient clearance on " + label)


func _run() -> void:
	# A thin obstruction halfway between endpoints must not be missed.
	var cross := _gap(Vector3(0.5, 0, -1), Vector3(0.5, 2, 0), Vector3(0.5, 0, 1), Vector3.UP, Vector3(1, 1, 0))
	_check(is_zero_approx(cross), "missed a mid-step intersection")
	var world := WorldBuilder.new()
	root.add_child(world)
	world.build()
	for key: String in ROUTES:
		var route: Array = ROUTES[key]
		if Grid.in_bounds(route[1]):
			_lane(world, key, route[0], route[1])
	world.queue_free()
	await process_frame
	if not failed:
		print("PASS street clearance")
	quit(1 if failed else 0)
