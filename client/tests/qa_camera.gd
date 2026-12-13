extends SceneTree
## Headless geometry checks. No sockets or image capture.
## godot --headless --audio-driver Dummy --path client --script res://tests/qa_camera.gd
const DT := 1.0 / 60.0
const MOVES := {"quick": 2, "power": 5, "spark": 3, "ward": 1}
const LANDMARKS := [Vector2i(4, 12), Grid.BRIDGE, Grid.SOUTH_BRIDGE, Vector2i(29, 6), Vector2i(41, 11)]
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
	for tile: Vector2i in LANDMARKS:
		for yaw in range(0, 360, 45):
			for orbit: Vector2 in [Vector2(6, 2.2), Vector2(42, 11), Vector2(22, 26)]:
				_camera_at(tile, yaw, orbit.x, orbit.y)
				var eye := camera.camera.global_position
				var height := eye.y - world.height_at(eye.x, eye.z)
				clearance = minf(clearance, height)
				samples += 1
				_check(height > 0.0, "camera under ground at %s yaw %d" % [tile, yaw])
				_check(camera.camera.is_position_in_frustum(camera.focus), "lost orbit focus")
				var pixel := camera.camera.unproject_position(camera.focus)
				_check(pixel.distance_to(root.get_visible_rect().get_center()) < 1.0, "focus drifted")
	print("Camera ", root.size, " samples ", samples, " minimum eye clearance m ", snappedf(clearance, 0.001))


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


func _lowest_sole() -> float:
	var poses := {}
	var low := INF
	for vertex: Array in soles:
		var position := Vector3.ZERO
		for influence: Array in vertex:
			var bone: int = influence[0]
			if not poses.has(bone):
				poses[bone] = actor._rig.global_transform * actor._rig.get_bone_global_pose(bone)
			position += (poses[bone] * influence[1]) * influence[2]
		low = minf(low, position.y)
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
		for id: String in MOVES:
			_motion(id)
	world.queue_free()
	camera.queue_free()
	await process_frame
	if not failed:
		print("PASS camera and motion geometry, ", soles.size(), " skinned sole vertices")
	quit(1 if failed else 0)
