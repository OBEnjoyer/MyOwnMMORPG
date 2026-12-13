extends SceneTree
## Repeat camera angles that obscured Fern in playtests. Render
## each to a separate PNG for inspection. Only the camera uses fixed poses.
var scene
var prefix := ""


func _fail(message: String) -> void:
	printerr("FAIL orbit ", message)
	quit(1)


func _pose(tile: Vector2i, yaw: float, pitch: float, distance: float, tag: String) -> void:
	scene._request_move(tile)
	var deadline := Time.get_ticks_msec() + 15000
	while scene.characters.Fern.tile != tile or scene.characters.Fern.is_moving():
		if Time.get_ticks_msec() >= deadline:
			_fail("walk to " + tag)
			return
		await process_frame
	scene.rig._yaw_goal = yaw
	scene.rig._pitch_goal = pitch
	scene.rig._dist_goal = distance
	await create_timer(1.7).timeout
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := prefix + "-orbit-" + tag + ".png"
	if FileAccess.file_exists(path) or img.save_png(path) != OK:
		_fail("new PNG file required")
		return
	# At these poses a tree sits between the camera and Fern. A ray
	# through the gap at chest height must not pick the hidden canopy.
	var id := "t3" if tag == "south" else "t1"
	if tag in ["south", "mine", "box"]:
		var chest: Vector3 = scene.characters.Fern.global_position + Vector3.UP
		var at: Vector2 = scene.rig.camera.unproject_position(chest)
		if scene._pick_node(at) == scene.node_views[id]:
			_fail("hidden tree intercepts the pointer at " + tag)
			return


## Aim at the ground under an alder through the north cottage. A ground
## request must not recover a target that the first sight test rejected.
func _hidden_alder() -> void:
	var camera: Camera3D = scene.rig.camera
	var saved := camera.global_transform
	camera.global_position = Vector3(4, 2.6, 1)
	var target := Vector3(4, 0, 10)
	camera.look_at(target, Vector3.UP)
	var pos := camera.unproject_position(target)
	var origin := camera.project_ray_origin(pos)
	var dir := camera.project_ray_normal(pos)
	var wall: float = scene.world.ray_sight(origin, dir)
	var ground: Variant = scene.rig.ground_point(pos)
	if ground == null or Grid.world_to_tile(ground) != Vector2i(4, 10) or wall + 1.0 >= origin.distance_to(target):
		_fail("test ray must meet the cottage before the alder")
		return
	var hovered: bool = scene._pick_node(pos) == scene.node_views.t2
	scene._click(pos)
	camera.global_transform = saved
	if hovered or scene._gather_target == "t2":
		_fail("alder through cottage, hover=%s, gather=%s, wall=%.2f" % [hovered, scene._gather_target, wall])


func _initialize() -> void:
	var cfg := ClientConfig.from_args(OS.get_cmdline_user_args())
	if not cfg.url.begins_with("ws://127.0.0.1:") or cfg.url == ClientConfig.DEFAULT_URL or cfg.screenshot_path.is_empty() or DisplayServer.get_name() == "headless":
		_fail("isolated rendered village required")
		return
	prefix = cfg.screenshot_path.get_basename()
	cfg.screenshot_path = ""
	cfg.show_title = false
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = cfg
	root.add_child(scene)
	current_scene = scene
	var deadline := Time.get_ticks_msec() + 10000
	while not scene.state.has_state or not scene.characters.has("Fern"):
		if Time.get_ticks_msec() >= deadline:
			_fail("join")
			return
		await process_frame
	await _pose(Vector2i(29, 4), 211, 32, 6.6, "wall")
	_hidden_alder()
	await _pose(Vector2i(30, 3), 132, 26, 5.7, "seam")
	await _pose(Vector2i(10, 8), 16, 17, 4.3, "square")
	await _pose(Vector2i(10, 10), 45, 25, 4.6, "south")
	await _pose(Vector2i(11, 6), 284, 23, 4.6, "mine")
	await _pose(Vector2i(6, 5), 36, 25, 4.6, "box")
	scene.queue_free()
	await create_timer(0.25).timeout
	print("PASS six orbit captures")
	quit(0)
