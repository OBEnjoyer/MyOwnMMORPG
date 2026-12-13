extends SceneTree
## Follow an earned path into Bellglass Hollow, read all three warnings,
## ward in real time and return after an ordinary disconnect.
var scene
var prefix := ""
var deadline: int
var captures := {}


func _fail(reason: String) -> void:
	printerr("FAIL Hollow ", reason)
	quit(1)


func _wait(test: Callable, reason: String) -> void:
	while not test.call():
		if Time.get_ticks_msec() >= deadline:
			_fail(reason)
			return
		await process_frame


func _shot(tag: String) -> void:
	if prefix.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := prefix + "-" + tag + ".png"
	if FileAccess.file_exists(path) or captures.has(path):
		_fail("capture " + tag)
		return
	# Encoding a PNG during a 250 ms input window can outlast the
	# current beat. Keep the frame and encode after the playthrough.
	captures[path] = root.get_texture().get_image()


func _write_shots() -> bool:
	for path: String in captures:
		if FileAccess.file_exists(path) or captures[path].save_png(path) != OK:
			_fail("saving captured frame")
			return false
	captures.clear()
	return true


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = down
		root.push_input(e, true)


func _click(button: Button) -> void:
	if button == null or button.disabled or not button.is_visible_in_tree() or not root.get_visible_rect().encloses(button.get_global_rect()):
		_fail("missing action")
		return
	var p := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = p
	root.push_input(motion, true)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = p
		e.global_position = p
		e.pressed = down
		root.push_input(e, true)


func _at(tile: Vector2i) -> bool:
	var p: Dictionary = scene.state.local_player()
	return p.get("x") == tile.x and p.get("y") == tile.y and p.get("action") == "idle"


func _walk_through() -> void:
	var roof: MeshInstance3D = scene.world.hollow.roof
	if not roof.visible or roof.transparency > 0.001 or not scene.world.hollow.roof_shown():
		_fail("missing roof outside the cave")
		return
	scene._request_move(Vector2i(37, 23))
	var previous := 0.0
	var mid := false
	while not _at(Vector2i(37, 23)) or roof.visible:
		await process_frame
		if Time.get_ticks_msec() >= deadline or roof.transparency + 0.001 < previous:
			_fail("walk inside or roof flicker")
			return
		previous = roof.transparency
		if not mid and previous >= 0.4 and previous < 0.95:
			mid = true
			await _shot("hollow-fade")
	if not mid and DisplayServer.get_name() != "headless":
		_fail("missing intermediate roof frame")
		return
	if scene.state.region() != "hollow" or scene.world.hollow.roof_shown():
		_fail("cave still covered")


func _initialize() -> void:
	var cfg := ClientConfig.from_args(OS.get_cmdline_user_args())
	if not cfg.url.begins_with("ws://127.0.0.1:") or cfg.url == ClientConfig.DEFAULT_URL:
		_fail("isolated loopback required")
		return
	prefix = cfg.screenshot_path.get_basename()
	cfg.screenshot_path = ""
	cfg.show_title = false
	deadline = Time.get_ticks_msec() + 100000
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = cfg
	root.add_child(scene)
	current_scene = scene
	var state: WorldState = scene.state
	await _wait(func(): return state.has_state and scene.characters.has("Fern"), "join")
	scene.net.server_error.connect(func(code: String, message: String) -> void:
		_fail("command rejected at tick %d (%s) %s" % [state.tick, code, message]))
	if not _at(Vector2i(32, 23)) or state.region() != "lowmere" or not state.map.get("hollow_gate", {}).get("open", false) or not state.monsters.has("weaver"):
		_fail("missing earned entry")
		return
	var route := Grid.find_path(Vector2i(32, 23), Vector2i(40, 23), state.blocked_tiles())
	if not route.has(Vector2i(33, 23)) or route.size() != 8 or Grid.in_bounds(Vector2i(34, 8)):
		_fail("entrance route or bounds")
		return
	scene.rig._yaw_goal = -85.0
	scene.rig._pitch_goal = 15.0
	scene.rig._dist_goal = 6.2
	await create_timer(2.2).timeout
	await _shot("hollow-gate")
	await _walk_through()
	scene.rig._yaw_goal = -78.0
	scene.rig._pitch_goal = 22.0
	scene.rig._dist_goal = 3.7
	await create_timer(1.6).timeout
	await _shot("hollow")
	var original: Dictionary = state.xp.duplicate()
	_key(KEY_M)
	await _wait(func(): return scene.combat.visible and scene.combat.hunts.has("weaver"), "field guide")
	await create_timer(0.4).timeout
	_click(scene.combat.hunts.weaver)
	await _wait(func(): return state.monsters.weaver.phase == "duel", "engage")
	scene.rig._yaw_goal = 37.0
	scene.rig._pitch_goal = 39.0
	scene.rig._dist_goal = 4.95
	var ticks := -1
	var beats := {}
	var counter := false
	var intervals := {"toll": 12, "echo": 7, "aftertone": 6}
	while state.monsters.weaver.phase == "duel":
		if Time.get_ticks_msec() > deadline:
			_fail("fight timeout")
			return
		if ticks == state.tick:
			await process_frame
			continue
		ticks = state.tick
		var m: Dictionary = state.monsters.weaver
		if m.opponent != state.you or m.get("rare_one_in") != 625 or m.get("common") != "chitin" or m.get("rare") != "star_opal":
			_fail("opponent or loot")
			return
		if state.xp != original or state.inventory.get("chitin", -1) != 0 or intervals.get(m.get("rhythm")) != m.pulse_steps:
			_fail("early reward or missing beat")
			return
		if not scene.combat.visible or not root.get_visible_rect().encloses(scene.combat.get_global_rect()):
			_fail("fight panel clipped")
			return
		var warning: bool = m.pulse_in <= m.guard_steps and not m.guarding and m.recovery == 0
		# Keep an actionable orange warning and the two distinct cooler
		# beats, before their common warning colour takes over.
		var sample: bool = warning if m.rhythm == "toll" else m.pulse_in == m.pulse_steps - 1
		if not beats.has(m.rhythm) and sample:
			beats[m.rhythm] = true
			await _shot(m.rhythm)
		if not counter and m.get("ward_chain", 0) == 3 and m.recovery == 0:
			if not scene.combat.buttons.quick.text.contains("+6") or scene.combat.buttons.quick.disabled:
				_fail("missing playable counter")
				return
			counter = true
			await _shot("counter")
		if m.recovery == 0:
			if m.pulse_in <= m.guard_steps and not m.guarding:
				_click(scene.combat.buttons.ward)
			else:
				_click(scene.combat.buttons.quick)
		await process_frame
	original.attack += 65
	original.defence += 65
	if beats.size() != 3 or not counter or state.inventory.chitin != 1 or state.xp != original or state.monsters.weaver.phase != "rest":
		_fail("rhythm, counter or payout")
		return
	await create_timer(0.3).timeout
	var item: Control = scene.hud.find_child("Item_chitin", true, false)
	if item == null or not item.tooltip_text.contains("Bellglass chitin"):
		_fail("missing chitin in satchel")
		return
	var bag: ScrollContainer = scene.hud.find_child("SatchelScroll", true, false)
	bag.ensure_control_visible(item)
	await create_timer(0.4).timeout
	if not bag.get_global_rect().encloses(item.get_global_rect()):
		_fail("hidden chitin")
		return
	await _shot("weaver-loot")
	scene.net._ws.close(1000, "Return to the hollow")
	await _wait(func(): return not state.has_state, "disconnect")
	await _wait(func(): return state.has_state and state.region() == "hollow", "rejoin")
	if state.xp != original or state.inventory.chitin != 1 or state.monsters.weaver.phase != "rest":
		_fail("lost XP, item or rest")
		return
	scene._request_move(Vector2i(10, 8))
	await _wait(func(): return _at(Vector2i(10, 8)) and state.region() == "bellwater", "return across both passes")
	if not scene.world.hollow.roof_shown() or scene.world.hollow.roof.transparency > 0.001:
		_fail("roof not restored")
		return
	if not _write_shots():
		return
	scene.queue_free()
	await create_timer(0.3).timeout
	print("PASS Bellglass Hollow, three beats, counter, reconnect and return")
	quit(0)
