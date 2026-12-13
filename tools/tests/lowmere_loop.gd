extends SceneTree
## Check the southern pass and the open road to the new town.
var scene
var capture := ""


func _fail(detail: String) -> void:
	printerr("FAIL travel ", detail)
	quit(1)


func _shot(tag: String) -> void:
	if capture.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var dest := capture + "-" + tag + ".png"
	if FileAccess.file_exists(dest) or root.get_texture().get_image().save_png(dest) != OK:
		_fail("cannot save " + tag)


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	scene._unhandled_input(event)


func _wait_for(test: Callable, detail: String) -> void:
	var limit := Time.get_ticks_msec() + 12000
	while not test.call():
		if Time.get_ticks_msec() >= limit:
			_fail(detail)
			return
		await process_frame


func _at(x: int, y: int) -> bool:
	var p: Dictionary = scene.state.local_player()
	return p.get("x") == x and p.get("y") == y and p.get("action") == "idle"


func _view(yaw: float, pitch: float, distance: float, tag: String) -> void:
	scene.rig._yaw_goal = yaw
	scene.rig._pitch_goal = pitch
	scene.rig._dist_goal = distance
	await create_timer(1.8).timeout
	await _shot(tag)


## From the west road a low camera sees the bank first. Aim at two
## real village objects behind it using the same camera as the player.
func _bank_picks() -> void:
	scene.rig._yaw_goal = 0.0
	scene.rig._pitch_goal = 6.0
	scene.rig._dist_goal = 2.5
	await create_timer(1.5).timeout
	var camera: Camera3D = scene.rig.camera
	for id in ["t1", "herbs"]:
		var target = scene.node_views[id] if id == "t1" else scene.activity_views[id]
		var at := camera.unproject_position(target.global_position + Vector3.UP * 0.15)
		if not root.get_visible_rect().has_point(at) or scene.hud.is_over_ui(at):
			_fail("test target outside play area " + id)
			return
		var ray := camera.project_ray_normal(at)
		if target.ray_distance(camera.project_ray_origin(at), ray) >= 0.45:
			_fail("test ray missed " + id)
			return
		var hit: Variant = scene.rig.ground_point(at)
		if hit == null or not Grid.is_escarpment(Grid.world_to_tile(hit)):
			_fail("not stopped at escarpment " + id)
			return
		if scene._pick_node(at) == target or scene._pick_activity(at) == target:
			_fail("picked a hidden village target " + id)
			return


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var town := args.has("--town")
	args.erase("--town")
	var locked := args.has("--unearned")
	args.erase("--unearned")
	var cfg := ClientConfig.from_args(args)
	if not cfg.url.begins_with("ws://127.0.0.1:") or cfg.url == ClientConfig.DEFAULT_URL:
		_fail("isolated village required")
		return
	capture = cfg.screenshot_path.get_basename()
	cfg.screenshot_path = ""
	cfg.show_title = false
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = cfg
	root.add_child(scene)
	current_scene = scene
	var state: WorldState = scene.state
	await _wait_for(func(): return state.has_state and scene.characters.has("Fern"), "join")
	if town:
		await _visit_town(state)
		return
	if state.map.height != 29 or state.map.width != 56 or state.south_gate_open() == locked or state.gate_open():
		_fail("map size or wrong gate")
		return
	var route := Grid.find_path(Vector2i(10, 15), Vector2i(21, 23), state.blocked_tiles())
	if locked:
		if not route.is_empty() or not state.blocked_tiles().has(Vector2i(10, 17)):
			_fail("preview allows shortcut")
			return
		scene._request_move(Vector2i(10, 16))
		await _wait_for(func(): return _at(10, 16), "approach")
		_key(KEY_S)
		await _view(201.0, 21.0, 5.9, "lock")
		if not _at(10, 16) or state.region() != "bellwater":
			_fail("walked into locked region")
			return
		scene.queue_free()
		await create_timer(0.3).timeout
		print("PASS locked Lowmere")
		quit(0)
		return
	if not route.has(Vector2i(10, 17)) or not route.has(Vector2i(15, 23)) or state.xp.navigation != 60:
		_fail("earned route preview")
		return
	_key(KEY_S)
	await _wait_for(func(): return _at(10, 16), "near side")
	await _view(201.0, 21.0, 5.9, "pass")
	scene.hud._run_button.button_pressed = true
	await _wait_for(func(): return state.local_player().running, "run")
	# The camera faces south after the view of the pass. Up is forward.
	_key(KEY_UP)
	await _wait_for(func(): return _at(10, 18) and state.region() == "lowmere", "through pass")
	scene._request_move(Vector2i(4, 23))
	await _wait_for(func(): return _at(4, 23), "western marsh")
	await _view(106.0, 17.0, 7.1, "marsh")
	await _bank_picks()
	scene._request_move(Vector2i(15, 23))
	await _wait_for(func(): return _at(15, 23), "south bridge")
	await _view(142.0, 24.0, 7.4, "lowmere")
	scene._request_move(Vector2i(29, 23))
	await _wait_for(func(): return _at(29, 23), "east road")
	await _view(267.0, 13.0, 6.2, "hills")
	scene.net._ws.close(1000, "Lowmere reconnect")
	await _wait_for(func(): return not state.has_state, "drop")
	await _wait_for(func(): return state.has_state and _at(29, 23), "rejoin")
	if state.region() != "lowmere" or not state.south_gate_open() or state.xp.navigation != 60 or state.inventory.skiff != 1 or state.local_player().running:
		_fail("rejoin changed access, progress or movement")
		return
	scene.hud._run_button.button_pressed = true
	await _wait_for(func(): return state.local_player().running, "run home")
	scene._request_move(Vector2i(10, 8))
	await _wait_for(func(): return _at(10, 8) and state.region() == "bellwater", "road home")
	if scene.net.motion_fallbacks != 0 or scene.net.dropped_messages != 0 or scene.net.motion_frames < 3:
		_fail("lost movement packets")
		return
	scene.queue_free()
	await create_timer(0.3).timeout
	print("PASS Lowmere, two banks, bridge, reconnect, and return")
	quit(0)


func _visit_town(state: WorldState) -> void:
	if state.map.width != 56 or state.map.height != 29 or state.gate_open() or state.hollow_gate_open() or state.south_gate_open():
		_fail("town map or fresh gates")
		return
	var blocked := state.blocked_tiles()
	var preview := Grid.find_path(Vector2i(10, 8), Vector2i(55, 8), blocked)
	if preview.size() != 45 or not preview.has(Vector2i(33, 8)) or not preview.has(Vector2i(15, 8)):
		_fail("east road preview")
		return
	for tile: Vector2i in [Vector2i(33, 3), Vector2i(29, 4), Vector2i(41, 12), Vector2i(44, 17), Vector2i(41, 23)]:
		if not Grid.find_path(Vector2i(44, 8), tile, blocked).is_empty():
			_fail("town shortcut " + str(tile))
			return
	scene.hud._run_button.button_pressed = true
	await _wait_for(func(): return state.local_player().running, "run")
	scene._request_move(Vector2i(32, 8))
	await _wait_for(func(): return _at(32, 8) and state.region() == "bracken", "end of Bracken Rise")
	await _view(-90.0, 17.0, 5.7, "east-road")
	scene._request_move(Vector2i(44, 8))
	await _wait_for(func(): return _at(44, 8) and state.region() == "larkcross", "town crossing")
	await _view(42.0, 33.0, 8.7, "larkcross")
	scene._request_move(Vector2i(41, 11))
	await _wait_for(func(): return _at(41, 11), "bell tower approach")
	await _view(151.0, 15.0, 5.4, "belfry")
	scene.net._ws.close(1000, "Town reconnect")
	await _wait_for(func(): return not state.has_state, "drop")
	await _wait_for(func(): return state.has_state and _at(41, 11), "rejoin")
	if state.region() != "larkcross" or state.local_player().running or state.gate_open() or state.hollow_gate_open():
		_fail("changed access or pace")
		return
	scene._request_move(Vector2i(50, 8))
	await _wait_for(func(): return _at(50, 8), "east market")
	await _view(83.0, 13.0, 5.2, "market-street")
	scene.hud._run_button.button_pressed = true
	await _wait_for(func(): return state.local_player().running, "run home")
	scene._request_move(Vector2i(10, 8))
	await _wait_for(func(): return _at(10, 8) and state.region() == "bellwater", "return")
	if scene.net.motion_fallbacks != 0 or scene.net.dropped_messages != 0 or scene.net.motion_frames < 3:
		_fail("town movement packets")
		return
	scene.queue_free()
	await create_timer(0.3).timeout
	print("PASS Larkcross road, tower, reconnect and return")
	quit(0)
