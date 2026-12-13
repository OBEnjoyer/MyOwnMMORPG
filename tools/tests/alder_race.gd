extends SceneTree
## Both clients inspect both bodies, but each sees only its own bag and XP.
var scene
var state: WorldState
var until_ms := 0
var busy := 0


func _fail(reason: String) -> void:
	printerr("FAIL alder race ", reason, " at ", state.tick, " for ", state.you)
	quit(1)


func _wait(test: Callable, step: String) -> void:
	while not test.call():
		if Time.get_ticks_msec() > until_ms:
			_fail(step)
			return
		await process_frame


func _error(code: String, message: String) -> void:
	if code == "busy" and message == "Another gatherer got there first.":
		busy += 1
	else:
		_fail(code + " " + message)


func _in_position() -> bool:
	for name: String in ["Fern", "Milo"]:
		var p: Dictionary = state.players.get(name, {})
		if p.get("action") != "idle" or Vector2i(p.x, p.y) != _place(name):
			return false
	return true


func _place(name: String) -> Vector2i:
	return Vector2i(7, 8) if name == "Fern" else Vector2i(8, 7)


func _race(cancel: bool) -> void:
	# Both clients choose the first shared ready frame. Each sends its own
	# order and observes a full twelve-tick job on the unmodified server.
	await _wait(func(): return _in_position() and state.nodes.t1.ready, "waiting for both workers and a fresh alder")
	var start := state.tick
	var wood := int(state.inventory.wood)
	var xp := int(state.xp.woodcutting)
	if not scene.net.send_gather("t1"):
		_fail("order")
		return
	await _wait(func(): return state.tick >= start + 11, "last work frame")
	for name: String in ["Fern", "Milo"]:
		var work: Dictionary = state.players[name].gather
		if work.get("id") != "t1" or work.elapsed != 11 or work.steps != 12:
			_fail("workers out of step " + name + " " + str(work))
			return
	if cancel and state.you == "Milo" and not scene.net.send_stop():
		_fail("stop")
		return
	await _wait(func(): return state.tick > start + 11, "finish")
	var winners: Array[String] = []
	for name: String in ["Fern", "Milo"]:
		var p: Dictionary = state.players[name]
		var actor: CharacterView = scene.characters[name]
		var won: bool = p.get("harvest_id", "") == "t1"
		if won:
			winners.append(name)
		if p.action != "idle" or not p.gather.is_empty() or actor.harvest_node() != "":
			_fail("job still open for " + name)
			return
		if won != (actor._finish_time < GatherMotion.FINISH):
			_fail("wrong finishing pose for " + name)
			return
	if winners.size() != 1 or (cancel and winners[0] != "Fern") or state.nodes.t1.ready:
		_fail("wrong winner " + str(winners))
		return
	var gain := int(winners[0] == state.you)
	if state.inventory.wood != wood + gain or state.xp.woodcutting != xp + gain * 10:
		_fail("incorrect private reward")
		return
	if busy != (0 if cancel else 1 - gain):
		_fail("unexpected contention notice")
		return
	await _wait(func(): return state.tick >= start + 13, "marker expiry")
	for p: Dictionary in state.players.values():
		if p.get("harvest_id", "") != "":
			_fail("stale result")
			return
	await _wait(func(): return state.tick >= start + 16, "pose expiry")
	for actor: CharacterView in scene.characters.values():
		if actor._finish_time < GatherMotion.FINISH:
			_fail("pose restarted")


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		await process_frame
		root.size = Vector2i(1600, 900)
	var args := OS.get_cmdline_user_args()
	args.erase("--alder")
	args.erase("--watch")
	var cfg := ClientConfig.from_args(args)
	if not cfg.url.begins_with("ws://127.0.0.1:") or cfg.url == ClientConfig.DEFAULT_URL:
		quit(1)
		return
	cfg.show_title = false
	cfg.screenshot_path = ""
	until_ms = Time.get_ticks_msec() + 52000
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = cfg
	root.add_child(scene)
	current_scene = scene
	state = scene.state
	scene.net.server_error.connect(_error)
	await _wait(func(): return state.has_state and state.players.size() == 2, "join")
	var who := state.you
	scene._request_move(_place(who))
	await _race(true)
	await _race(false)
	if scene.net.dropped_messages != 0 or scene.net.motion_fallbacks != 0:
		_fail("lost frame")
		return
	scene.net.shutdown()
	scene.queue_free()
	await create_timer(0.25).timeout
	print("PASS alder race ", who, " late stop, sole winner and private XP")
	quit(0)
