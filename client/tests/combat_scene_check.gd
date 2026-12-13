extends SceneTree
## The real client scene on a private loopback peer, at QA's geometry:
## Fern at (4,12) facing the Glimmer moth at (3,12), yaw 90, pitch 43,
## distance 26. Power 4 and a hurt of 3 resolve in one tick. At each QA
## window size the two splashes' measured bounds must not touch, each must
## point at its own body, and the pair must show once. Then the journal and
## chat open and close and the duel keeps working from the field.
##   godot --headless --audio-driver Dummy --path client --script res://tests/combat_scene_check.gd
const Peer := preload("res://tests/mock_ws_server.gd")
const MOTH := {
	"id": "glimmer", "name": "Glimmer moth", "x": 3, "y": 12, "phase": "duel", "opponent": "Fern",
	"hp": 12, "max_hp": 12, "player_hp": 12, "player_max_hp": 12, "pulse_in": 9, "guarding": false,
	"pulse_steps": 10, "guard_steps": 4, "damage": 3, "rest_ms": 0, "recovery": 0, "locked": false,
	"charged": false, "guard_ready": false,
	"common": "dust", "rare": "moon_glass", "rare_one_in": 100000, "xp": 10,
}

var peer := Peer.new()
var main
var failed := false
var cues: Array = []
var field_clicks := 0
var focus_steps := 0
var reaction_runs := 0
var labels_seen := 0
var focus_probes := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL ", root.size, " ", message)


func _pump(frames: int, until := Callable()) -> bool:
	for i in frames:
		peer.poll()
		await process_frame
		if until.is_valid() and until.call():
			return true
	return false


func _send(s: Dictionary) -> bool:
	peer.send_all(s)
	var arrived := await _pump(200, func(): return main.state.tick == s.tick)
	_check(arrived, "snapshot %d" % s.tick)
	await _pump(2)
	return arrived


func _duel(tick: int, extra := {}) -> Dictionary:
	var s := Peer.state(tick, "Fern", 4, 12)
	s.players[0].merge({"action": "duel", "monster_id": "glimmer", "running": false}, true)
	s.monsters = [MOTH.duplicate()]
	s.monsters[0].merge(extra, true)
	return s


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = down
		root.push_input(e, true)


func _click_moth(shift := false) -> void:
	var at: Vector2 = main.rig.camera.unproject_position(main.monster_views.glimmer.aim_point())
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = at
		e.global_position = at
		e.pressed = down
		e.shift_pressed = shift
		root.push_input(e, true)


func _orders(from: int) -> Array:
	return peer.received.slice(from).filter(func(m: Dictionary) -> bool: return m.get("type") == "technique")


func _exercise(tick: int) -> void:
	if not await _send(_duel(tick)):
		return
	main.rig.yaw = 90.0
	main.rig.pitch = 43.0
	main.rig.distance = 26.0
	main.rig._yaw_goal = 90.0
	main.rig._pitch_goal = 43.0
	main.rig._dist_goal = 26.0
	main.rig.focus = main.rig.target.global_position + Vector3.UP * main.rig.focus_height()
	main.rig._apply(1.0)
	await _pump(3)
	main.splats.clear()   # the previous size's pair may still be fading
	var before := cues.size()
	var hits := [
		{"tick": tick + 1, "monster_id": "glimmer", "player": "Fern", "kind": "power", "amount": 4, "absorbed": 0, "healed": 0, "final": false, "x": 4, "y": 12},
		{"tick": tick + 1, "monster_id": "glimmer", "player": "Fern", "kind": "hurt", "amount": 3, "absorbed": 0, "healed": 0, "final": false, "x": 4, "y": 12},
	]
	var s := _duel(tick + 1, {"hp": 8, "player_hp": 9, "pulse_in": 10, "recovery": 5})
	s.players[0].technique = "power"
	s.impacts = hits
	if not await _send(s):
		return
	var resend := _duel(tick + 1, {"hp": 8, "player_hp": 9, "pulse_in": 10, "recovery": 5})
	resend.impacts = hits
	peer.send_all(resend)   # a duplicate of the same tick
	await _pump(4)
	_check(cues.slice(before) == [["power", 4, false], ["hurt", 3, true]], "one cue each, in order (%s)" % [cues.slice(before)])
	var rows: Array = main.splats.layout()
	_check(rows.size() == 2, "two splashes (%d)" % rows.size())
	if rows.size() == 2:
		var cam: Camera3D = main.rig.camera
		var moth: Vector2 = cam.unproject_position(main.monster_views.glimmer.aim_point())
		var fern: Vector2 = cam.unproject_position(main._impact_anchor(rows[1].s.info))
		print("PROBE ", root.size, " anchors ", moth, " / ", fern, " (", moth.distance_to(fern), " apart) rects ", rows[0].rect, " ", rows[1].rect, " labels ", main.splats.label_rects())
		_check(not rows[0].rect.intersects(rows[1].rect), "measured bounds intersect")
		_check(rows[0].s.key == "creature:glimmer" and rows[0].anchor.distance_to(moth) < 0.5, "Power points at the moth")
		_check(rows[1].s.key == "player:Fern" and rows[1].anchor.distance_to(fern) < 0.5, "hurt points at Fern")
		var names: Array[Rect2] = main.splats.label_rects()
		labels_seen += names.size()
		for row: Dictionary in rows:
			for taken: Rect2 in names:
				_check(not row.rect.intersects(taken), "%s covers a field label %s" % [row.s.key, taken])
		for row: Dictionary in rows:
			_check(root.get_visible_rect().encloses(row.rect), "%s on screen" % row.s.key)

	# With Animation's MOTION-03 view, Fern flinches with the hurt splash, not before.
	var fern: Node = main.characters.get("Fern")
	if fern != null and fern.has_method("react_to_impact"):
		reaction_runs += 1
		var reacted := false
		for frame: int in 600:
			if fern._react_kind == "hurt" and fern._react_time < 0.5:
				var hurt: Array = main.splats._live.filter(func(h: Dictionary) -> bool: return h.info.kind == "hurt")
				_check(not hurt.is_empty() and float(hurt[0].age) >= -0.05, "the flinch waits for the hurt splash (%s)" % [hurt.map(func(h: Dictionary) -> float: return h.age)])
				reacted = true
				break
			await process_frame
		_check(reacted, "Fern reacts to the confirmed hurt")

	# Journal and chat open and close, then the duel still plays from the field.
	var start := peer.received.size()
	_key(KEY_J)
	await _pump(3)
	_key(KEY_1)
	_click_moth()
	await _pump(3)
	_check(_orders(start).is_empty(), "nothing fires while the journal is open")
	# Beside the journal the field stays held: a click there neither walks nor
	# strikes, and a held movement key never steps.
	var page: Rect2 = main.hud.journal.get_global_rect()
	var beside := Vector2(page.position.x - 30.0, page.get_center().y)
	if beside.x < 10.0:
		beside = Vector2(page.end.x + 30.0, page.get_center().y)
	if root.get_visible_rect().has_point(beside) and not main.hud.is_over_ui(beside):
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.position = beside
			e.global_position = beside
			e.pressed = down
			root.push_input(e, true)
		field_clicks += 1
	var walkable := 0
	var me := Vector2i(4, 12)
	for i: int in 4:
		var code: Key = [KEY_W, KEY_A, KEY_S, KEY_D][i]
		var held := InputEventKey.new()
		held.keycode = code
		held.physical_keycode = code
		held.pressed = true
		Input.parse_input_event(held)
		if not await _send(_duel(tick + 2 + i, {"hp": 8, "pulse_in": 8})):
			return
		await _pump(4)
		main._keyboard_move()
		if main.get_window().has_focus():
			focus_steps += 1
		for step: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			if Grid.is_walkable(me + step, main.state.blocked_tiles()):
				walkable += 1
		held.pressed = false
		Input.parse_input_event(held)
		await _pump(2)
	_check(walkable > 0, "a held key had somewhere to step")
	_check(peer.received.slice(start).is_empty(), "no order of any kind while the journal is open (%s)" % [peer.received.slice(start)])
	_key(KEY_J)
	await _pump(3)
	main.hud.chat.focus_input()
	await _pump(2)
	_key(KEY_SPACE)
	_key(KEY_2)
	await _pump(3)
	_check(_orders(start).is_empty(), "nothing fires while typing in chat")
	main.get_viewport().gui_release_focus()
	await _pump(2)
	# A HUD button holding keyboard focus (QA: the Friends tab) holds the field
	# too: movement keys held across ticks and 1 send nothing.
	var run_button: Button = main.hud._run_button
	if run_button != null and run_button.focus_mode != Control.FOCUS_NONE and run_button.is_visible_in_tree():
		var focus_start := peer.received.size()
		for i: int in 4:
			run_button.grab_focus()
			var code: Key = [KEY_D, KEY_W, KEY_A, KEY_S][i]
			var held := InputEventKey.new()
			held.keycode = code
			held.physical_keycode = code
			held.pressed = true
			Input.parse_input_event(held)
			if not await _send(_duel(tick + 6 + i, {"hp": 8, "pulse_in": 8})):
				return
			await _pump(4)
			main._keyboard_move()
			_check(run_button.has_focus(), "the HUD button keeps focus while %s is held" % OS.get_keycode_string(code))
			held.pressed = false
			Input.parse_input_event(held)
			await _pump(2)
		_key(KEY_1)
		await _pump(3)
		_check(peer.received.slice(focus_start).is_empty(), "no order while a HUD button holds focus (%s)" % [peer.received.slice(focus_start)])
		focus_probes += 1
		main.get_viewport().gui_release_focus()
		await _pump(2)
	if not await _send(_duel(tick + 10, {"hp": 8, "pulse_in": 6})):
		return
	_click_moth(true)
	await _pump(6)
	_check(_orders(start) == [{"type": "technique", "id": "power"}], "after closing both, Shift+click sends Power once (%s)" % [_orders(start)])
	if not await _send(_duel(tick + 11, {"hp": 8, "pulse_in": 4})):
		return
	_key(KEY_SPACE)
	await _pump(6)
	_check(_orders(start).back() == {"type": "technique", "id": "ward"}, "Space wards during the tell")


func _run() -> void:
	if peer.start() != OK:
		printerr("FAIL loopback listen")
		quit(1)
		return
	main = load("res://scenes/main.tscn").instantiate()
	main.config = ClientConfig.from_args(["--name=Fern", "--url=ws://127.0.0.1:%d/ws" % peer.port])
	root.add_child(main)
	_check(await _pump(400, func(): return not peer.received.is_empty()), "missing hello")
	main.combat.impact_cue.connect(func(k: String, a: int, l: bool) -> void: cues.append([k, a, l]))
	var tick := 10
	for size in [Vector2i(1024, 576), Vector2i(1024, 600), Vector2i(1280, 720), Vector2i(3440, 1440)]:
		if failed:
			break
		root.size = size
		await _exercise(tick)
		tick += 100
	main.queue_free()
	await process_frame
	peer.stop()
	_check(field_clicks > 0, "a field click beside the journal was tried at some size")
	print("journal field clicks %d, held-key frames with window focus %d, reaction checks %d, field labels kept clear %d, focused-button probes %d" % [field_clicks, focus_steps, reaction_runs, labels_seen, focus_probes])
	_check(focus_probes == 4, "the focused HUD button was probed at every size")
	_check(labels_seen > 0, "the real scene has field labels to keep clear")
	if not failed:
		print("PASS simultaneous splashes, single presentation and duel input after panels")
	quit(1 if failed else 0)
