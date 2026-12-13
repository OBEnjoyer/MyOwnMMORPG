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
		print("PROBE ", root.size, " anchors ", moth, " / ", fern, " (", moth.distance_to(fern), " apart) rects ", rows[0].rect, " ", rows[1].rect)
		_check(not rows[0].rect.intersects(rows[1].rect), "measured bounds intersect")
		_check(rows[0].s.key == "creature:glimmer" and rows[0].anchor.distance_to(moth) < 0.5, "Power points at the moth")
		_check(rows[1].s.key == "player:Fern" and rows[1].anchor.distance_to(fern) < 0.5, "hurt points at Fern")
		for row: Dictionary in rows:
			_check(root.get_visible_rect().encloses(row.rect), "%s on screen" % row.s.key)

	# Journal and chat open and close, then the duel still plays from the field.
	var start := peer.received.size()
	_key(KEY_J)
	await _pump(3)
	_key(KEY_1)
	_click_moth()
	await _pump(3)
	_check(_orders(start).is_empty(), "nothing fires while the journal is open")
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
	if not await _send(_duel(tick + 2, {"hp": 8, "pulse_in": 6})):
		return
	_click_moth(true)
	await _pump(6)
	_check(_orders(start) == [{"type": "technique", "id": "power"}], "after closing both, Shift+click sends Power once (%s)" % [_orders(start)])
	if not await _send(_duel(tick + 3, {"hp": 8, "pulse_in": 4})):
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
	if not failed:
		print("PASS simultaneous splashes, single presentation and duel input after panels")
	quit(1 if failed else 0)
