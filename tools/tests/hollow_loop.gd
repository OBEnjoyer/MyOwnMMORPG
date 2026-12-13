extends SceneTree
## Follow an earned path into Bellglass Hollow, read all three warnings,
## ward in real time and return after an ordinary disconnect.
var scene
var prefix := ""
var deadline: int
var captures := {}
var chord := false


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
	if chord != tag.begins_with("chord"):
		return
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


func _scroll_click(button: Button) -> void:
	if button == null:
		_fail("missing button")
		return
	var parent := button.get_parent()
	while parent is Control:
		if parent is ScrollContainer:
			parent.ensure_control_visible(button)
			await create_timer(0.3).timeout
			if not parent.get_global_rect().has_point(button.get_global_rect().get_center()):
				_fail("offscreen choice")
				return
			break
		parent = parent.get_parent()
	_click(button)


func _chord_journal(accepting: bool) -> void:
	var book: QuestJournal = scene.hud.journal
	var state: WorldState = scene.state
	_key(KEY_J)
	await create_timer(0.45).timeout
	await _scroll_click(book.find_child("Quest_overtone", true, false))
	await create_timer(0.35).timeout
	var button := book.action_button()
	if book.selected != "overtone" or button == null or button.text != ("Accept quest" if accepting else "Complete quest"):
		_fail("ninth story action")
		return
	if not accepting:
		if not book.objectives_met(state.quest("overtone")):
			_fail("missing credit")
			return
		var detail: ScrollContainer = book.find_child("DetailScroll", true, false)
		detail.scroll_vertical = 0
		await create_timer(0.4).timeout
		await _shot("chord")
	await _scroll_click(button)
	var status := "active" if accepting else "complete"
	await _wait(func(): return state.quest("overtone").status == status, status)
	await create_timer(0.7).timeout
	if not accepting:
		if book.action_button() != null:
			_fail("repeat claim")
			return
		var completed: ScrollContainer = book.find_child("DetailScroll", true, false)
		completed.scroll_vertical = int(completed.get_v_scroll_bar().max_value)
		await create_timer(0.3).timeout
		await _shot("chord-done")
	_key(KEY_J)
	await create_timer(0.35).timeout


func _finish_chord(expected: Dictionary) -> void:
	var state: WorldState = scene.state
	if scene.combat.visible:
		_key(KEY_M)
	if state.quest("overtone").objectives[0].current != 1 or state.inventory.plate != 1 or state.inventory.chart != 1:
		_fail("missing credit or supplies")
		return
	_key(KEY_B)
	await create_timer(0.5).timeout
	await _scroll_click(scene.workshop.choices.get("bellwork"))
	scene.rig._yaw_goal = 27.0
	scene.rig._pitch_goal = 24.0
	scene.rig._dist_goal = 6.0
	await _wait(func(): return state.local_player().get("craft_id") == "bellwork", "workshop")
	await create_timer(0.65).timeout
	await _shot("chord-fitting")
	await _wait(func(): return state.inventory.bellwork == 1, "finished fitting")
	scene.workshop.close()
	expected.restoration += 25
	if state.xp != expected or state.inventory.chart != 0 or state.inventory.plate != 0:
		_fail("workshop debit")
		return
	var bag := state.inventory.duplicate()
	await _chord_journal(false)
	expected.attack += 40
	expected.defence += 40
	expected.restoration += 55
	if state.xp != expected or state.inventory != bag:
		_fail("ninth reward")
		return
	scene.net._ws.close(1000, "Return to the workshop")
	await _wait(func(): return not state.has_state, "second disconnect")
	await _wait(func(): return state.has_state, "second rejoin")
	if state.xp != expected or state.inventory != bag or state.quest("overtone").status != "complete":
		_fail("lost ninth story")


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


func _camera_check(yaw: float, pitch: float, distance: float, tag: String) -> void:
	# These views used to show just a name above a wall or pillar.
	scene.rig._yaw_goal = yaw
	scene.rig._pitch_goal = pitch
	scene.rig._dist_goal = distance
	await create_timer(1.7).timeout
	var eye: Vector3 = scene.rig.camera.global_position
	var chest: Vector3 = scene.characters.Fern.global_position + Vector3.UP * Occlusion.FOCUS_Y
	if eye.x < 33.65 or eye.distance_to(chest) < 2.5 or not scene.rig.camera.is_position_in_frustum(chest):
		_fail("camera trapped at " + tag)
		return
	if scene.world.ray_sight(eye, eye.direction_to(chest)) < eye.distance_to(chest) - 0.1:
		_fail("view obstructed at " + tag)
		return
	if tag == "hollow-pillar":
		var i := Grid.HOLLOW_PILLARS.find(Vector2i(36, 24))
		if i < 0 or not scene.world.occlusion.faded().has(scene.world.hollow.pillars[i]):
			_fail("foreground pillar did not fade")
			return
	await _shot(tag)


func _ensemble(state: WorldState) -> void:
	root.size = Vector2i(1024, 600)
	scene.rig._yaw_goal = 37.0
	scene.rig._pitch_goal = 39.0
	scene.rig._dist_goal = 4.95
	await create_timer(1.4).timeout
	var panel = scene.combat
	if not _at(Vector2i(40, 23)):
		_fail("ensemble entry")
		return
	var original: Dictionary = state.xp.duplicate()
	_key(KEY_M)
	await _wait(func(): return panel.visible and panel.hunts.has("weaver"), "guide")
	await create_timer(0.3).timeout
	_click(panel.hunts.weaver)
	await _wait(func(): return state.monsters.weaver.phase == "duel", "ensemble duel")
	# Two ordinary Sparks, two Wards and then the late window in beat three.
	for i in 2:
		await _wait(func(): return not panel.buttons.spark.disabled, "ready")
		_click(panel.buttons.spark)
		await _wait(func(): return state.monsters.weaver.get("rain_notes", 0) == i + 1, "notes")
	for i in 2:
		await _wait(func(): return not panel.buttons.ward.disabled, "ward opportunity")
		_click(panel.buttons.ward)
		await _wait(func(): return state.monsters.weaver.get("ward_chain", 0) == i + 1, "chain")
	await _wait(func(): return state.monsters.weaver.pulse_in == 2, "mantle window")
	await process_frame
	await process_frame
	var box: Rect2 = panel.get_global_rect()
	for other: String in ["Identity", "RightColumn"]:
		if box.intersects(scene.hud._root.get_node(other).get_global_rect()):
			_fail("covers " + other)
			return
	var cues: Label = panel._timing
	if not root.get_visible_rect().encloses(box) or cues.get_visible_line_count() != cues.get_line_count():
		_fail("hidden cues")
		return
	for cue: String in ["Aftertone", "Ward", "Chain 2/3", "Next Spark +6", "Late ward mends 2", "Spark charged", "Guard ready"]:
		if not cues.text.contains(cue):
			_fail("missing " + cue + " from " + cues.text)
			return
	await _shot("ensemble")
	_click(panel.buttons.ward)
	await _wait(func(): return state.monsters.weaver.get("ward_chain", 0) == 3, "late Ward")
	await _wait(func(): return not panel.buttons.spark.disabled, "release")
	if panel.buttons.quick.bonus != "+6" or panel.buttons.spark.bonus != "+6":
		_fail("two counters")
		return
	var hp: int = state.monsters.weaver.hp
	var damage := 11
	for skill: Dictionary in state.skills:
		if skill.id == "magic":
			damage += mini(4, int(skill.level) >> 1)
	_click(panel.buttons.spark)
	await _wait(func(): return state.monsters.weaver.hp < hp, "charged Spark")
	var m: Dictionary = state.monsters.weaver
	if m.get("charged", false) or m.get("rain_notes", 0) != 0 or m.get("ward_chain", 0) != 3 or m.hp != hp - damage:
		_fail("overlapping bonuses")
		return
	await _shot("ensemble-cast")
	_key(KEY_ESCAPE)
	await _wait(func(): return state.monsters.weaver.phase == "ready", "retreat")
	if state.xp != original or not _write_shots():
		_fail("reward on retreat")
		return
	scene.queue_free()
	await create_timer(0.25).timeout
	print("PASS combined bonuses in a small window")
	quit(0)


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		# The dummy display resets the root to 64x64 on the first frame.
		await process_frame
		root.size = Vector2i(1600, 900)
	var args := OS.get_cmdline_user_args()
	var ensemble := args.has("--ensemble")
	args.erase("--ensemble")
	chord = args.has("--chord")
	args.erase("--chord")
	var cfg := ClientConfig.from_args(args)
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
	if ensemble:
		await _ensemble(state)
		return
	if not _at(Vector2i(32, 23)) or state.region() != "lowmere" or not state.map.get("hollow_gate", {}).get("open", false) or not state.monsters.has("weaver"):
		_fail("missing earned entry")
		return
	var route := Grid.find_path(Vector2i(32, 23), Vector2i(40, 23), state.blocked_tiles())
	if not route.has(Vector2i(33, 23)) or route.size() != 8 or Grid.in_bounds(Vector2i(34, 18)):
		_fail("entrance route or bounds")
		return
	scene.rig._yaw_goal = -85.0
	scene.rig._pitch_goal = 15.0
	scene.rig._dist_goal = 6.2
	await create_timer(2.2).timeout
	await _shot("hollow-gate")
	if chord:
		await _chord_journal(true)
	await _walk_through()
	if not chord:
		await _camera_check(-65.0, 24.0, 5.9, "hollow-wall")
		await _camera_check(-44.0, 26.0, 5.8, "hollow-pillar")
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
			if scene.combat.buttons.quick.bonus != "+6" or scene.combat.buttons.quick.disabled:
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
	if chord:
		await _finish_chord(original)
		if not _write_shots():
			return
		scene.queue_free()
		await create_timer(0.25).timeout
		print("PASS counter, fitting, one claim and restored ninth story")
		quit(0)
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
