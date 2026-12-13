extends SceneTree
## Two real clients, no fixture HP or loot. Fern fights entirely through
## pointer gestures on the creature and Space. Milo watches the same turn.
const TellOverlay := preload("res://scripts/combat/tell_overlay.gd")
var scene
var state: WorldState
var observer := false
var prefix := ""
var hits: Array[Dictionary] = []
var sounds: Array = []
var poses: Array[String] = []
var deadline := 0


func _fail(where: String) -> void:
	printerr("FAIL field ", where, " observer=", observer, " hits=", hits.size())
	quit(1)


func _until(test: Callable, where: String) -> void:
	while not test.call():
		if Time.get_ticks_msec() >= deadline:
			_fail(where)
			return
		await process_frame


func _shot(tag: String) -> void:
	if prefix.is_empty() or observer or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var file := prefix + "-field-" + tag + ".png"
	if FileAccess.file_exists(file) or root.get_texture().get_image().save_png(file) != OK:
		_fail("capture")


func _press(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		root.push_input(event, true)


func _target(kind: String) -> void:
	var at: Vector2 = scene.rig.camera.unproject_position(scene.monster_views.glimmer.aim_point())
	if not root.get_visible_rect().has_point(at) or scene.hud.is_over_ui(at) or scene._pick_monster(at) != "glimmer":
		_fail("moth hidden " + kind)
		return
	var motion := InputEventMouseMotion.new()
	motion.position = at
	root.push_input(motion, true)
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = at
		click.global_position = at
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.shift_pressed = kind == "power"
		click.ctrl_pressed = kind == "spark"
		root.push_input(click, true)


func _shown(hit: Dictionary) -> bool:
	for row: Dictionary in scene.splats.layout():
		var info: Dictionary = row.s.info
		if info.tick == hit.tick and info.index == hit.index and row.s.age >= 0.07:
			return root.get_visible_rect().encloses(row.rect)
	return false


# Poll the real bodies after the splash delays. Both clients must see the
# fighter recoil, Ward and finish while the spectator stays out of the fight.
func _observe_poses() -> void:
	var fighter = scene.characters.get("Fern")
	var witness = scene.characters.get("Milo")
	if is_instance_valid(witness) and (witness._react_kind != "" or witness._final_hold or witness._won):
		_fail("spectator reacted to someone else's contact")
		return
	if not is_instance_valid(fighter):
		return
	if fighter._react_time < 0.5 and not poses.has(fighter._react_kind):
		poses.append(fighter._react_kind)
	if fighter._won and fighter._final_hold and fighter._technique == "power" and not poses.has("finish"):
		poses.append("finish")


func _check_warning(phase: String) -> bool:
	var overlay = scene.combat.tell
	var point: Variant = overlay.creature_point()
	if point == null or overlay.fight.get("id") != "glimmer":
		return false
	var projected: Vector2 = scene.rig.camera.unproject_position(scene.monster_views.glimmer.aim_point())
	return point.distance_to(projected) < 0.5 and TellOverlay.tell_state(overlay.fight, 0.0).phase == phase


func _fight() -> void:
	_target("engage")
	await _until(func(): return state.monsters.glimmer.phase == "duel", "engage")
	_press(KEY_J)
	await _until(func(): return scene.hud.journal.visible, "open journal")
	_press(KEY_1)
	# Polling a physically held key spans at least one server turn.
	# A leaked step would leave the duel or move the actor.
	var held := InputEventKey.new()
	held.keycode = KEY_D
	held.physical_keycode = KEY_D
	held.pressed = true
	Input.parse_input_event(held)
	await create_timer(0.45).timeout
	var down := Input.is_physical_key_pressed(KEY_D)
	var released := held.duplicate() as InputEventKey
	released.pressed = false
	Input.parse_input_event(released)
	await process_frame
	var me := state.local_player()
	if not down or me.action != "duel" or me.x != 4 or me.y != 12 or not hits.is_empty() or state.monsters.glimmer.hp != 12:
		_fail("journal leaked Quick or held movement")
		return
	_press(KEY_J)
	await _until(func(): return not scene.hud.journal.visible, "close journal")
	await _until(func(): return state.monsters.glimmer.pulse_in == 2, "first warning")
	if not _check_warning("window"):
		_fail("missing pulse warning on moth")
		return
	_target("quick")
	await _until(func(): return hits.size() == 2 and state.monsters.glimmer.recovery == 0, "strike and missed block")
	_target("spark")
	await _until(func(): return hits.size() == 3, "cast")
	await _until(func(): return _shown(hits[2]), "Spark reached the moth")
	await _shot("spark")
	await _until(func(): return state.monsters.glimmer.pulse_in == 3 and state.monsters.glimmer.recovery == 0, "second warning")
	_press(KEY_SPACE)
	await _until(func(): return state.monsters.glimmer.guarding, "guarding")
	if not _check_warning("warded"):
		_fail("guard cue")
		return
	await _shot("ward")
	await _until(func(): return hits.size() == 4, "block")
	_target("power")
	await _until(func(): return hits.size() == 5 and state.monsters.glimmer.recovery == 0, "power")
	_target("power")
	await _until(func(): return hits.size() == 6, "finish")
	await _until(func(): return _shown(hits[5]), "finishing damage at the last visible position")
	await _shot("finish")


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		# The dummy display resets the root to 64x64 on the first frame.
		await process_frame
		root.size = Vector2i(1600, 900)
	var args := OS.get_cmdline_user_args()
	observer = args.has("--watch")
	args.erase("--watch")
	args.erase("--field")
	var cfg := ClientConfig.from_args(args)
	if not cfg.url.begins_with("ws://127.0.0.1:") or cfg.url == ClientConfig.DEFAULT_URL:
		_fail("temporary loopback only")
		return
	cfg.show_title = false
	prefix = cfg.screenshot_path.get_basename()
	cfg.screenshot_path = ""
	deadline = Time.get_ticks_msec() + 48000
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = cfg
	root.add_child(scene)
	current_scene = scene
	await process_frame
	state = scene.state
	var sound_link := false
	for link: Dictionary in scene.combat.impact_cue.get_connections():
		var callback: Callable = link.callable
		if callback.get_object() == scene.sfx and callback.get_method() == "impact_cue":
			sound_link = true
	if not sound_link:
		_fail("audio disconnected")
		return
	for id: String in scene.combat.buttons:
		scene.combat.buttons[id].pressed.connect(func(): _fail("pressed a panel button"))
	scene.net.server_error.connect(func(code, msg): _fail(code + " " + msg))
	scene.combat.impact.connect(func(hit: Dictionary): hits.append(hit.duplicate()))
	scene.combat.impact_cue.connect(func(kind: String, n: int, local: bool): sounds.append([kind, n, local]))
	await _until(func(): return state.has_state and state.players.size() == 2, "two players")
	if state.you != ("Milo" if observer else "Fern") or state.inventory.dust != 0 or state.xp.attack != 0:
		_fail("fresh characters")
		return
	scene._request_move(Vector2i(5 if observer else 4, 12))
	await _until(func(): return state.players.Fern.x == 4 and state.players.Fern.y == 12 and state.players.Milo.x == 5 and state.players.Milo.y == 12, "meadow")
	scene.rig._dist_goal = 4.6
	scene.rig._pitch_goal = 21.0
	scene.rig._yaw_goal = 16.0
	await create_timer(1.25).timeout
	process_frame.connect(_observe_poses)
	if not observer:
		await _fight()
	await _until(func(): return state.monsters.glimmer.phase == "rest" and hits.size() >= 6, "victory")
	if scene.splats.live_count() < 1:
		_fail("missing finishing splash")
		return
	await create_timer(0.6).timeout
	process_frame.disconnect(_observe_poses)
	if poses != ["hurt", "block", "finish"]:
		_fail("wrong reactions " + str(poses))
		return
	var expected := [["quick", 2, false], ["hurt", 3, not observer], ["spark", 3, false], ["ward", 0, not observer], ["power", 4, false], ["power", 3, false]]
	if sounds != expected or hits.size() != expected.size():
		_fail("unexpected cues " + str(sounds))
		return
	var last_tick := -1
	for i in hits.size():
		var hit := hits[i]
		if i in [0, 2, 4] and not is_equal_approx(hit.contact, CombatMotion.CONTACT[hit.kind]):
			_fail("unexpected delay on " + str(hit.kind))
			return
		var target := "player" if i == 1 or i == 3 else "creature"
		if hit.player != "Fern" or hit.monster_id != "glimmer" or hit.target != target or hit.mine == observer or hit.x != 4 or hit.y != 12:
			_fail("wrong body")
			return
		if hit.tick < last_tick or hit.kind != expected[i][0] or hit.amount != expected[i][1] or hit.final != (i == 5) or hit.absorbed != (3 if i == 3 else 0) or hit.healed != 0:
			_fail("wrong contact " + str(hit))
			return
		last_tick = hit.tick
	for skill: String in ["attack", "strength", "defence", "magic"]:
		if state.xp[skill] != (0 if observer else 10):
			_fail("wrong XP " + skill)
			return
	if state.inventory.dust != (0 if observer else 1) or not state.impacts.is_empty() or scene.net.motion_fallbacks != 0 or scene.net.dropped_messages != 0:
		_fail("loot, stale hits or dropped frames")
		return
	scene.queue_free()
	await create_timer(0.25).timeout
	print("PASS field observer, six contacts and private rewards" if observer else "PASS field pointer, Ward, six contacts and one victory")
	quit(0)
