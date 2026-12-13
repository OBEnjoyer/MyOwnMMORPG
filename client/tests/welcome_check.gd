extends SceneTree
## Local title, music, guide, and dev bypass against an isolated fixture.
const MockServer := preload("res://tests/mock_ws_server.gd")
var server := MockServer.new()
var errors := 0


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL ", message)
		errors += 1


func _pump(frames: int) -> void:
	for i in frames:
		server.poll()
		await process_frame


func _initialize() -> void:
	if server.start() != OK:
		quit(1)
		return
	_check(ClientConfig.from_args([]).show_title, "normal launch")
	_check(not ClientConfig.from_args(["--name=Fern"]).show_title, "QA bypass")
	var scene = load("res://scenes/main.tscn").instantiate()
	scene.config = ClientConfig.from_args(["--title", "--url=ws://127.0.0.1:%d/ws" % server.port])
	root.add_child(scene)
	await _pump(20)
	var w = scene.welcome
	_check(w.worlds.item_count == 1 and w.worlds.selected == 0, "one world")
	_check(w.music.stream.get_length() > 35.9 and w.music.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "instrumental loop")
	w.sound.pressed.emit()
	_check(w.music.stream_paused, "mute")
	w.sound.pressed.emit()
	for viewport: Vector2i in [Vector2i(1024, 600), Vector2i(1600, 900)]:
		root.size = viewport
		await _pump(5)
		var rect := Rect2(w.card.position, w.card.size * w.card.scale)
		_check(root.get_visible_rect().encloses(rect), "card fits " + str(viewport))
		_check(rect.encloses(w.launch.get_global_rect()), "enter button fits")
	w.player.text = "123"
	w.launch.pressed.emit()
	await _pump(5)
	_check(server.received.is_empty() and scene.welcome != null, "invalid name stays local")
	w.player.text = "Hazel"
	w.launch.pressed.emit()
	await _pump(50)
	_check(server.received == [{"type": "hello", "name": "Hazel"}], "local join by name")
	server.send_all(MockServer.state(1, "Hazel", 10, 8))
	await _pump(12)
	_check(scene.welcome == null and scene.introduction.visible and scene.hud.visible, "arrival guide opens")
	for i in scene.introduction.PAGES.size():
		scene.introduction.next.pressed.emit()
		await _pump(2)
	_check(not scene.introduction.visible, "guide completes")
	var key := InputEventKey.new()
	key.keycode = KEY_H
	key.pressed = true
	scene._unhandled_input(key)
	_check(scene.introduction.visible, "guide replay")
	scene.introduction.dismiss.pressed.emit()
	_check(not scene.introduction.visible, "guide skip")
	scene.queue_free()
	await _pump(12)
	server.stop()
	if not errors:
		print("PASS local selector, loop, mute, name validation, guide, skip and replay")
	quit(0 if not errors else 1)
