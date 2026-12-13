extends SceneTree
## godot --headless --path client --script res://tests/qa_battle.gd
## Exercise the real viewport, HUD, picking and wire encoder on a private loopback peer.
const Peer := preload("res://tests/mock_ws_server.gd")
const MOTH := {
	"id": "glimmer", "name": "Glimmer moth", "x": 3, "y": 12, "phase": "ready",
	"hp": 12, "max_hp": 12, "player_hp": 0, "player_max_hp": 12, "pulse_in": 0,
	"pulse_steps": 10, "guard_steps": 4, "damage": 3, "rest_ms": 0, "recovery": 0,
	"common": "dust", "rare": "moon_glass", "rare_one_in": 100000, "xp": 10,
}

var peer := Peer.new()
var main
var failed := false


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
	await _pump(5)
	return arrived


func _click_moth() -> void:
	var at: Vector2 = main.rig.camera.unproject_position(main.monster_views.glimmer.aim_point())
	_check(root.get_visible_rect().has_point(at), "moth %s outside %s" % [at, root.get_visible_rect()])
	_check(main._pick_monster(at) == "glimmer", "moth is occluded")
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
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = down
		root.push_input(e, true)


func _exercise(tick: int) -> void:
	var s := Peer.state(tick, "Fern", 4, 12)
	s.players[0].running = false
	s.monsters = [MOTH.duplicate()]
	if not await _send(s) or not main.monster_views.has("glimmer"):
		_check(false, "missing moth")
		return
	# Start from the settled orbit, independent of how fast headless frames run.
	main.rig.focus = main.rig.target.global_position + Vector3.UP * main.rig.focus_height()
	main.rig._apply(1.0)
	var start := peer.received.size()
	_click_moth()
	await _pump(12)
	_check(peer.received.slice(start) == [{"type": "engage", "id": "glimmer"}], "world click must engage once")

	s.tick += 1
	s.players[0].merge({"action": "duel", "monster_id": "glimmer"}, true)
	s.monsters[0].merge({"phase": "duel", "opponent": "Fern", "player_hp": 12, "pulse_in": 10}, true)
	if not await _send(s):
		return
	_check(main.combat.visible and root.get_visible_rect().encloses(main.combat.get_global_rect()), "duel strip outside viewport")
	start = peer.received.size()
	_click_moth()
	await _pump(12)
	var orders := peer.received.slice(start)
	print("PROBE ", root.size, " ready engage then in-duel target click -> ", orders)
	_check(orders.is_empty() or orders == [{"type": "technique", "id": "quick"}], "unexpected target order")

	s.tick += 1
	s.monsters[0].pulse_in = 9
	if not await _send(s):
		return
	start = peer.received.size()
	_key(KEY_1)
	_key(KEY_1)
	await _pump(12)
	_check(peer.received.slice(start) == [{"type": "technique", "id": "quick"}], "same tick Quick must send once")


func _run() -> void:
	if peer.start() != OK:
		printerr("FAIL loopback listen")
		quit(1)
		return
	main = load("res://scenes/main.tscn").instantiate()
	main.config = ClientConfig.from_args(["--name=Fern", "--url=ws://127.0.0.1:%d/ws" % peer.port])
	root.add_child(main)
	_check(await _pump(400, func(): return not peer.received.is_empty()), "missing hello")
	var tick := 10
	for size in [Vector2i(1024, 576), Vector2i(3440, 1440)]:
		if failed:
			break
		root.size = size
		await _exercise(tick)
		tick += 100
	main.queue_free()
	await process_frame
	peer.stop()
	if not failed:
		print("PASS battle input")
	quit(1 if failed else 0)
