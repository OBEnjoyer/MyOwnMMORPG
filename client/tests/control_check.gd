extends SceneTree
## Run with --headless --path client --script res://tests/control_check.gd.
const MockServer := preload("res://tests/mock_ws_server.gd")
var server := MockServer.new()
var scene
var errors := 0


func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL ", message)
		errors += 1


func _pump(count := 10) -> void:
	for frame: int in count:
		server.poll()
		await process_frame


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	scene._unhandled_input(event)


func _initialize() -> void:
	if server.start() != OK:
		quit(1)
		return
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = ClientConfig.from_args(["--name=Fern", "--url=ws://127.0.0.1:%d/ws" % server.port])
	root.add_child(scene)
	await _pump(50)
	check(server.raw.size() == 1, "one hello")
	var data := MockServer.state(1, "Fern", 10, 8)
	server.send_all(data)
	await _pump()
	_key(KEY_W)
	_key(KEY_UP)
	await _pump()
	check(server.raw.size() == 2 and server.raw[-1] == '{"type":"move","x":10,"y":7}', "one walk request per tick")
	data.players[0].running = false
	data.blocked = [{"x": 11, "y": 8}]
	data.tick = 2
	server.send_all(data)
	await _pump()
	_key(KEY_RIGHT)
	await _pump()
	check(server.raw.size() == 2 and scene.state.blocked_tiles().has(Vector2i(11, 8)), "solid scenery")
	data.tick = 3
	server.send_all(data)
	await _pump()
	var edit := LineEdit.new()
	root.add_child(edit)
	edit.grab_focus()
	_key(KEY_A)
	await _pump()
	check(server.raw.size() == 2, "no movement in text fields")
	edit.release_focus()
	edit.queue_free()
	_key(KEY_LEFT)
	await _pump()
	check(server.raw[-1] == '{"type":"step","dx":-1,"dy":0}', "left step")
	scene.hud._run_button.button_pressed = true
	await _pump()
	check(server.raw[-1] == '{"type":"run","enabled":true}', "run request")
	data.tick = 4
	data.players[0].running = true
	data.players[0].equipped = "badge"
	server.send_all(data)
	await _pump()
	check(scene.hud.is_running() and scene.characters.Fern.running, "run from server")
	var cell: Control = scene.hud._gear_box.get_node("Trinket")
	check(cell.find_child("Icon", true, false).visible, "equipped badge")
	_key(KEY_S)
	await _pump()
	check(server.raw[-1] == '{"type":"step","dx":0,"dy":1}', "south step")
	scene.queue_free()
	await process_frame
	server.stop()
	if errors == 0:
		print("PASS keyboard, text focus, scenery, timing, gear and run")
	quit(0 if errors == 0 else 1)
