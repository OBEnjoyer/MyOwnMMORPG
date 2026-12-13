extends SceneTree
## Walk a server-authorized character across the south pass and back.
var scene
var capture := ""


func _fail(detail: String) -> void:
	printerr("FAIL Lowmere ", detail)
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


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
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
	if state.map.height != 29 or state.map.width != 33 or state.south_gate_open() == locked or state.gate_open():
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
