extends SceneTree
## Real server check for DEV-027: the client opts in to motion frames after
## its first full state, walks on rebuilt states with no fallback, opts in
## again after a reconnect and walks back. Needs an isolated loopback server.
## godot --path client --script res://tests/motion_loop.gd -- --url=ws://127.0.0.1:8795/ws --name=Fern

var scene
var until: int


func _fail(detail: String) -> void:
	printerr("FAIL motion ", detail)
	quit(1)


func _wait(test: Callable, detail: String) -> bool:
	while not test.call():
		if Time.get_ticks_msec() >= until:
			_fail(detail)
			return false
		await process_frame
	return true


func _walk(state: WorldState, net: NetClient, goal: Vector2i, detail: String) -> bool:
	if not net.send_move(goal):
		_fail("cannot send move for " + detail)
		return false
	return await _wait(func(): return state.local_player().get("x") == goal.x and state.local_player().get("y") == goal.y and state.local_player().get("action") == "idle", detail)


func _initialize() -> void:
	var cfg := ClientConfig.from_args(OS.get_cmdline_user_args())
	if not cfg.url.begins_with("ws://127.0.0.1:") or cfg.url == ClientConfig.DEFAULT_URL:
		_fail("isolated server required")
		return
	cfg.screenshot_path = ""
	cfg.show_title = false
	until = Time.get_ticks_msec() + 60000
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = cfg
	root.add_child(scene)
	current_scene = scene
	var state: WorldState = scene.state
	if not await _wait(func(): return scene.net != null and state.has_state, "join"):
		return
	var net: NetClient = scene.net   # main creates it once the scene starts connecting
	if not await _wait(func(): return net.motion_enabled, "opt in after the first full state (%d fallbacks)" % net.motion_fallbacks):
		return
	var me: Dictionary = state.local_player()
	var start := Vector2i(me.x, me.y)
	var goal := start
	for r in range(4, 9):
		for d: Vector2i in [Vector2i(r, 0), Vector2i(-r, 0), Vector2i(0, r), Vector2i(0, -r)]:
			var p := Grid.find_path(start, start + d, state.blocked_tiles())
			if goal == start and p.size() >= 4:
				goal = start + d
	if goal == start:
		_fail("no walkable goal near %s" % start)
		return
	if not await _walk(state, net, goal, "walk on motion frames"):
		return
	if net.motion_frames < 3 or net.motion_fallbacks != 0 or net.dropped_messages != 0:
		_fail("walk used %d frames, %d fallbacks, %d dropped" % [net.motion_frames, net.motion_fallbacks, net.dropped_messages])
		return
	var walked := net.motion_frames
	# Reconnect: the baseline is cleared and the client opts in again.
	net._ws.close()
	if not await _wait(func(): return not net.is_open(), "drop"):
		return
	if not await _wait(func(): return net.is_open() and net.motion_enabled, "reconnect and opt in again"):
		return
	if not await _walk(state, net, start, "walk back after reconnecting"):
		return
	if net.motion_frames <= walked or net.motion_fallbacks != 0:
		_fail("after reconnect %d frames (was %d), %d fallbacks" % [net.motion_frames, walked, net.motion_fallbacks])
		return
	print("PASS motion frames %d, walk, reconnect and walk back with no fallback" % net.motion_frames)
	quit(0)
