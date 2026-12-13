extends SceneTree
## Start with a character who earned the four stories and collected both
## ingredients. Exercise the field guide, timing windows and journal in Godot.
var scene
var prefix := ""
var captured := {}
var tick := -1
var until: int
var slow := false
var fast := false


func _fail(detail: String) -> void:
	printerr("FAIL Veilfin ", detail)
	quit(1)


func _wait(test: Callable, detail: String) -> void:
	while not test.call():
		if Time.get_ticks_msec() >= until:
			_fail(detail)
			return
		await process_frame


func _capture(tag: String) -> void:
	if prefix.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := prefix + "-" + tag + ".png"
	if FileAccess.file_exists(path) or captured.has(path):
		_fail("unused screenshot path required")
		return
	# Encoding during the duel can delay the next command by a tick.
	captured[path] = root.get_texture().get_image()


func _click(button: Button) -> void:
	if button == null or button.disabled or not button.is_visible_in_tree():
		_fail("button unavailable")
		return
	var at := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = at
	root.push_input(motion, true)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = at
		e.global_position = at
		e.pressed = down
		root.push_input(e, true)


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		# The dummy display resets the root to 64x64 on the first frame.
		await process_frame
		root.size = Vector2i(1600, 900)
	var cfg := ClientConfig.from_args(OS.get_cmdline_user_args())
	if not cfg.url.begins_with("ws://127.0.0.1:") or cfg.url == ClientConfig.DEFAULT_URL:
		_fail("isolated loopback required")
		return
	prefix = cfg.screenshot_path.get_basename()
	cfg.screenshot_path = ""
	cfg.show_title = false
	until = Time.get_ticks_msec() + 95000
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = cfg
	root.add_child(scene)
	current_scene = scene
	await _wait(func(): return scene.state.has_state and scene.characters.has("Fern"), "join")
	var state: WorldState = scene.state
	scene.net.server_error.connect(func(code: String, message: String) -> void:
		_fail("command rejected at tick %d (%s) %s" % [state.tick, code, message]))
	if state.region() != "starwell" or state.quest("thread").get("status") != "active":
		_fail("missing fifth story")
		return
	if not state.monsters.has("veil"):
		_fail("missing Veilfin")
		return
	var m: Dictionary = state.monsters.veil
	if m.rare_one_in != 1250 or m.common != "veil_scale" or m.rare != "night_pearl" or m.get("locked", true) or m.get("requires") != "lantern":
		_fail("access or loot")
		return
	scene.rig._yaw_goal = 147.0
	scene.rig._pitch_goal = 25.0
	scene.rig._dist_goal = 4.8
	scene._request_move(Vector2i(30, 4))
	await _wait(func(): return state.local_player().x == 30 and state.local_player().y == 4, "mosaic")
	if not prefix.is_empty() and scene.world.atmosphere._preview:
		# Inspect the lit inlay and the fins at night.
		# Only the capture client changes light. World time stays live.
		var day: float = scene.world.atmosphere.minute
		scene.world.atmosphere.minute = 1320.0
		scene.rig._pitch_goal = 32.0
		scene.rig._dist_goal = 5.2
		await create_timer(2.0).timeout
		await _capture("starlight")
		scene.world.atmosphere.minute = day
		scene.rig._pitch_goal = 25.0
		scene.rig._dist_goal = 4.8
	await create_timer(1.6).timeout
	_key(KEY_M)
	await _wait(func(): return scene.combat.visible and scene.combat.hunts.has("veil"), "field guide")
	await create_timer(0.35).timeout
	_click(scene.combat.hunts.veil)
	await _wait(func(): return state.monsters.veil.phase == "duel", "engage")
	while state.monsters.veil.phase == "duel":
		if Time.get_ticks_msec() >= until:
			_fail("combat timeout")
			return
		if state.tick == tick:
			await process_frame
			continue
		tick = state.tick
		m = state.monsters.veil
		if (m.pulse_steps == 7 and m.get("rhythm") != "rush") or (m.pulse_steps == 10 and m.get("rhythm") != "swell"):
			_fail("wrong pulse duration")
			return
		if m.opponent != state.you or state.xp.magic != 0 or state.xp.defence != 0 or state.inventory.veil_scale != 0:
			_fail("wrong fighter or early reward")
			return
		if not scene.combat.visible or not root.get_visible_rect().encloses(scene.combat.get_global_rect()):
			_fail("action panel off screen")
			return
		if m.pulse_steps == 10 and m.pulse_in == 6 and not slow:
			slow = true
			await _capture("veilfin")
		elif m.pulse_steps == 7 and m.pulse_in == 4 and not fast:
			fast = true
			await _capture("rush")
		if m.recovery == 0:
			if m.pulse_in > m.guard_steps:
				_click(scene.combat.buttons.spark)
			elif not m.guarding:
				_click(scene.combat.buttons.ward)
		await process_frame
	if not slow or not fast or state.monsters.veil.phase != "rest" or state.inventory.veil_scale != 1 or state.xp.magic != 45 or state.xp.defence != 45:
		_fail("missed rhythm, victory or practice")
		return
	_key(KEY_J)
	await create_timer(0.6).timeout
	var book: QuestJournal = scene.hud.journal
	if book.selected != "thread" or not book.objectives_met(state.quest("thread")):
		_fail("missing objective")
		return
	var button := book.action_button()
	if button == null or button.text != "Complete quest":
		_fail("no claim")
		return
	var parent := button.get_parent()
	while parent is Control:
		if parent is ScrollContainer:
			parent.ensure_control_visible(button)
			await process_frame
		parent = parent.get_parent()
	await _capture("thread")
	_click(button)
	await _wait(func(): return state.quest("thread").status == "complete", "claim")
	await process_frame
	if book.action_button() != null or state.xp.fishing != 190 or state.xp.foraging != 190 or state.xp.magic != 75:
		_fail("reward or replay")
		return
	_key(KEY_J)
	await process_frame
	scene._request_move(Vector2i(29, 13))
	await _wait(func(): return state.local_player().x == 29 and state.local_player().y == 13, "pond")
	scene.rig._yaw_goal = 208.0
	scene.rig._dist_goal = 4.0
	scene.rig._pitch_goal = 47.0
	await create_timer(1.2).timeout
	scene._request_activity(scene.activity_views.pool3)
	await _wait(func(): return state.local_player().action == "gather", "cast")
	await create_timer(1.6).timeout
	await _capture("dace")
	await _wait(func(): return state.inventory.dace == 2 and state.xp.fishing == 235, "repeat activity")
	if state.quest("thread").status != "complete" or state.xp.magic != 75 or state.xp.foraging != 190:
		_fail("repeated award")
		return
	for path: String in captured:
		if FileAccess.file_exists(path) or captured[path].save_png(path) != OK:
			_fail("saving captured frame")
			return
	scene.queue_free()
	await create_timer(0.4).timeout
	print("PASS Veilfin, two rhythms, ward, loot and final story")
	quit(0)
