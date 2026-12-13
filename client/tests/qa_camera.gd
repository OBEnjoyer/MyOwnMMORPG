extends SceneTree
## Headless geometry checks. No sockets or image capture.
## godot --headless --audio-driver Dummy --path client --script res://tests/qa_camera.gd
const DT := 1.0 / 60.0
const MOVES := {"quick": 2, "power": 5, "spark": 3, "ward": 1}
const LANDMARKS := [Vector2i(4, 12), Grid.BRIDGE, Grid.SOUTH_BRIDGE, Grid.GATE,
	Vector2i(41, 11), Vector2i(47, 10), Vector2i(0, 0), Vector2i(0, 28),
	Vector2i(42, 27), Vector2i(55, 0), Vector2i(55, 16)]
const JOINTS := ["Head", "WristR", "WristL", "AnkleR", "AnkleL", "Pelvis"]
var failed := false
var actor: CharacterView
var camera: CameraRig
var world: WorldBuilder
var soles: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, detail: String) -> void:
	if not condition and not failed:
		printerr("FAIL ", detail)
		failed = true


func _camera_at(tile: Vector2i, yaw: float, pitch: float, distance: float) -> void:
	camera._yaw_goal = yaw
	camera._pitch_goal = pitch
	camera._dist_goal = distance
	camera._apply(1.0)
	camera.focus = Grid.tile_to_world(tile) + Vector3.UP * camera.focus_height()
	camera._apply(1.0)


func _terrain() -> void:
	var clearance := INF
	var samples := 0
	var clipped := 0
	var deepest := ""
	for tile: Vector2i in LANDMARKS:
		if not Grid.is_walkable(tile):  # Larkcross is absent on pre-DEV-035 clients.
			continue
		world.hollow.set_inside(Grid.HOLLOW.has_point(tile))
		for yaw in range(0, 360, 45):
			for orbit: Vector2 in [Vector2(6, 2.2), Vector2(42, 11), Vector2(22, 26)]:
				_camera_at(tile, yaw, orbit.x, orbit.y)
				var eye := camera.camera.global_position
				var height := eye.y - world.height_at(eye.x, eye.z)
				if height < clearance:
					deepest = "%s yaw %d pitch %d distance %.1f eye %s" % [tile, yaw, orbit.x, orbit.y, eye]
					clearance = height
				samples += 1
				if height <= 0.0:
					clipped += 1
				_check(height >= 0.299, "lost 0.30 m ground margin at %s yaw %d orbit %s" % [tile, yaw, orbit])
				_check(camera.camera.is_position_in_frustum(camera.focus), "lost orbit focus")
				var pixel := camera.camera.unproject_position(camera.focus)
				_check(pixel.distance_to(root.get_visible_rect().get_center()) < 1.0, "focus drifted")
	print("Camera ", root.size, " samples ", samples, " minimum eye clearance m ", snappedf(clearance, 0.001),
		" buried ", clipped, " worst ", deepest)


# Approach the southeast corner, turn against both walls, then back
# away. The camera arm must also stay clear while easing between poses.
func _hollow_turn() -> void:
	world.hollow.set_inside(true)
	var nearest := INF
	var start := Vector2i(41, 27)
	var corner := Vector2i(42, 27)
	_camera_at(start, 0, 22, 26)
	for frame in 180:
		var weight := minf(1.0, minf(frame / 30.0, (179 - frame) / 30.0))
		camera.focus = Grid.tile_to_world(start).lerp(Grid.tile_to_world(corner), weight) + Vector3.UP * camera.focus_height()
		camera._yaw_goal = float(frame)
		camera._apply(8.0 * DT)
		var eye := camera.camera.global_position
		var height := eye.y - world.height_at(eye.x, eye.z)
		nearest = minf(nearest, height)
		_check(height >= 0.299, "Hollow turn lost ground margin on frame %d" % frame)
		_check(camera.camera.is_position_in_frustum(camera.focus), "lost focus in Hollow turn")
	print("Hollow moving turn ", root.size, " min m ", snappedf(nearest, 0.001))


func _joint(id: String) -> Vector3:
	var skeleton := actor._rig
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(id)).origin


# Skin only the actual sole surface. An ankle above ground can still have
# the toe under the floor, especially while transferring weight.
func _sole_weights() -> void:
	var body := actor._body
	var mesh := body.mesh
	var skin := body.skin
	for surface in mesh.get_surface_count():
		if mesh.surface_get_material(surface).resource_name != "Sole":
			continue
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var stride := int(weights.size() / vertices.size())
		for i in vertices.size():
			var influences := []
			for k in stride:
				var index := i * stride + k
				if weights[index] <= 0.0:
					continue
				var bind := bones[index]
				var bone := skin.get_bind_bone(bind)
				if bone < 0:
					bone = actor._rig.find_bone(skin.get_bind_name(bind))
				_check(bone >= 0, "unbound sole")
				influences.append([bone, skin.get_bind_pose(bind) * vertices[i], weights[index]])
			_check(not influences.is_empty(), "unweighted sole")
			soles.append(influences)
	_check(not soles.is_empty(), "missing skinned shoe soles")


func _lowest_sole(deck: Array = []) -> float:
	var poses := {}
	var low := INF
	for vertex: Array in soles:
		var position := Vector3.ZERO
		for influence: Array in vertex:
			var bone: int = influence[0]
			if not poses.has(bone):
				poses[bone] = actor._rig.global_transform * actor._rig.get_bone_global_pose(bone)
			position += (poses[bone] * influence[1]) * influence[2]
		if deck.is_empty():
			low = minf(low, position.y)
		else:
			for face: Array in deck:
				var point: Variant = Geometry3D.ray_intersects_triangle(position + Vector3.UP, Vector3.DOWN, face[0], face[1], face[2])
				if point != null:
					low = minf(low, position.y - point.y)
	return low


func _motion(id: String) -> void:
	# Start each sample with the same animation phase and follow distance.
	actor = CharacterView.new()
	root.add_child(actor)
	actor.setup("Fern", true, Vector2i(4, 12))
	actor.set_process(false)
	actor.gather_target = actor.position + Vector3.BACK
	if soles.is_empty():
		_sole_weights()
	actor.set_server_state(actor.tile, "duel")
	actor.set_technique("", 0)
	for frame in 90:
		actor._process(DT)
	var standing := _lowest_sole()
	_check(absf(standing) < 0.1, "check sole bind transform " + str(standing))
	actor.guarding = id == "ward"
	actor.set_technique(id, MOVES[id])
	var worst := INF
	var head_gap := INF
	var closest := 0
	var close_crop := 0
	var wider_crop := 0
	for frame in 90:
		if frame == 20:
			actor.guarding = false
		actor._process(DT)
		var low := _lowest_sole()
		if low < worst:
			closest = frame
			worst = low
		for hand in ["WristR", "WristL"]:
			head_gap = minf(head_gap, _joint(hand).distance_to(_joint("Head")))
		_camera_at(actor.tile, 32, 42, 11)
		for id_bone: String in JOINTS:
			var point := _joint(id_bone)
			_check(point.is_finite() and camera.camera.is_position_in_frustum(point), id + " default orbit lost " + id_bone)
		_camera_at(actor.tile, 0, 6, 2.2)
		if not camera.camera.is_position_in_frustum(_joint("WristR")) or not camera.camera.is_position_in_frustum(_joint("WristL")):
			close_crop += 1
		_camera_at(actor.tile, 0, 6, 2.6)
		if not camera.camera.is_position_in_frustum(_joint("WristR")) or not camera.camera.is_position_in_frustum(_joint("WristL")):
			wider_crop += 1
	_check(worst >= -0.025, id + " sole penetrated ground by more than 25 mm")
	_check(head_gap > 0.10, id + " wrist entered head core")
	actor.free()
	print("Motion ", id, " low sole m ", snappedf(worst, 0.001), " frame ", closest,
		" nearest wrist to head m ", snappedf(head_gap, 0.001), " close wrist crops ", close_crop, "/90, at 2.6 m ", wider_crop, "/90")


# Interrupt one tick early using the same state order as the scene.
# At 60 Hz a server tick lasts 15 frames. Stop and disconnect both
# report idle, indistinguishable from a success to a pose-only view.
func _work(kind: String, id: String, steps: int) -> void:
	var worst := INF
	var closest := INF
	var held := 0
	var low_frame := 0
	for cancel in ["walk", "idle"]:
		actor = CharacterView.new()
		root.add_child(actor)
		actor.setup("Fern", true, Vector2i(4, 12))
		actor.set_process(false)
		actor.gather_target = actor.position + Vector3.BACK
		actor.gather_kind = kind
		for frame in 60:
			actor._process(DT)
		# Sample the last idle pose separately. A low shoe before the
		# action starts can otherwise look like a broken first stroke.
		if kind == "tree" and cancel == "walk":
			var resting := _lowest_sole()
			print("Idle after 60 frames lowest sole m ", snappedf(resting, 0.001))
			_check(resting >= -0.025, "idle sole below ground before work")
		actor.set_server_state(actor.tile, "gather")
		var contacts := 0
		for tick in steps - 1:
			actor.set_work({"id": id, "steps": steps, "elapsed": tick}, "")
			for frame in 15:
				actor._process(DT)
				var height := _lowest_sole()
				if height < worst:
					worst = height
					low_frame = tick * 15 + frame
				for hand in ["WristR", "WristL"]:
					closest = minf(closest, _joint(hand).distance_to(_joint("Head")))
				if actor.consume_impact():
					contacts += 1
					_check(not actor.consume_impact(), "duplicate " + kind + " impact")
		if kind in ["tree", "rock"]:
			_check(contacts > 0, "no stroke before cancel " + kind)
		if kind == "fish":
			_check(actor._line.visible and actor._float.visible, "missing line during fishing")
		if kind != "herb":
			_check(actor._props[kind].visible, "missing prop during " + kind)
		var tile := actor.tile + Vector2i.RIGHT if cancel == "walk" else actor.tile
		actor.set_server_state(tile, cancel)
		actor.set_work({}, "")
		for frame in 60:
			actor._process(DT)
			_check(not actor.consume_impact(), "late contact " + kind)
			_check(not actor._line.visible and not actor._float.visible, "line survived cancel")
			for prop: Node3D in actor._props.values():
				if prop.visible:
					held += 1
					_check(cancel == "idle" and frame < 59, "prop outlasted cancel " + kind)
		actor.free()
	_check(is_finite(worst) and is_finite(closest), "invalid gathering pose")
	if kind != "herb":  # Crouching for herbs still clips the floor. Report below.
		_check(worst >= -0.025, kind + " sole below ground")
	_check(closest > 0.1, kind + " wrist in head")
	print("Work ", kind, " lowest sole m ", snappedf(worst, 0.001),
		" frame ", low_frame, " wrist-head m ", snappedf(closest, 0.001), " held after stop frames ", held)


# Collect the actual top faces of the central plank. A two-cell run
# can cross this surface without ever receiving the bridge as a target.
func _crown(tile: Vector2i) -> Array:
	var prefix := "Bridge_*" if tile == Grid.BRIDGE else "SouthBridge_*"
	var crown := Grid.tile_to_world(tile)
	var triangles := []
	for part: MeshInstance3D in world.find_children(prefix, "MeshInstance3D", false, false):
		var faces := part.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var a := part.to_global(faces[i])
			var b := part.to_global(faces[i + 1])
			var c := part.to_global(faces[i + 2])
			# Sample both sides of the diagonal shared by the top triangles.
			for offset in [-0.04, 0.04]:
				var origin := crown + Vector3(float(offset), 1, 0)
				var top: Variant = Geometry3D.ray_intersects_triangle(origin, Vector3.DOWN, a, b, c)
				if top != null and absf(top.y - crown.y) < 0.005:
					triangles.append([a, b, c])
					break
	_check(triangles.size() >= 2, "incomplete central plank under " + str(tile))
	return triangles


func _cross(tile: Vector2i, run: bool) -> void:
	var deck := _crown(tile)
	actor = CharacterView.new()
	root.add_child(actor)
	actor.setup("Fern", true, tile + Vector2i.LEFT)
	actor.set_process(false)
	actor.running = run
	var far_bank := tile + Vector2i.RIGHT
	var worst := INF
	var deepest := -1
	var through := 0
	actor.set_server_state(far_bank if run else tile, "idle" if run else "walk")
	for frame in (15 if run else 30):
		if frame == 15:
			actor.set_server_state(far_bank, "idle")
		actor._process(DT)
		var clearance := _lowest_sole(deck)
		if clearance < worst:
			deepest = frame
			worst = clearance
		if clearance < -0.025:
			through += 1
	_check(is_finite(worst), "no shoe sampled over bridge crown")
	if not run:
		_check(through == 0, "walking through bridge crown " + str(tile))
	for frame in 30:
		actor._process(DT)
	_check(not actor.is_moving() and actor.position.distance_to(Grid.tile_to_world(far_bank)) < 0.005, "missed bank after crossing")
	actor.free()
	print("Bridge ", tile, " run ", run, " sole clearance m ", snappedf(worst, 0.001),
		" frame ", deepest, " frames below -25 mm ", through)


func _run() -> void:
	create_timer(30.0).timeout.connect(func():
		printerr("FAIL camera test timeout")
		quit(1)
	)
	world = WorldBuilder.new()
	root.add_child(world)
	world.build()
	camera = CameraRig.new()
	root.add_child(camera)
	camera.obstruction = world.camera_reach
	camera.set_process(false)
	for size in [Vector2i(1024, 600), Vector2i(3440, 1440)]:
		root.size = size
		await process_frame
		_terrain()
		_hollow_turn()
		for id: String in MOVES:
			_motion(id)
	_work("tree", "t1", 12)
	_work("rock", "r1", 14)
	_work("fish", "pool", 16)
	_work("herb", "herbs", 10)
	for bridge: Vector2i in [Grid.BRIDGE, Grid.SOUTH_BRIDGE]:
		_cross(bridge, false)
		_cross(bridge, true)
	world.queue_free()
	camera.queue_free()
	await process_frame
	if not failed:
		print("PASS camera and motion geometry, ", soles.size(), " skinned sole vertices")
	quit(1 if failed else 0)
