extends SceneTree
## Run on a new test village with a second client already in the square.
## Feed actual pointer events through Godot and inspect authoritative results.
## Optional --screenshot captures the running viewport after both harvests.

var game
var deadline: int
var step := "join"
var next_ms := 0
var capture := ""


func _initialize() -> void:
	var config := ClientConfig.from_args(OS.get_cmdline_user_args())
	if not config.url.begins_with("ws://127.0.0.1:") or config.url == ClientConfig.DEFAULT_URL:
		_fail("supply an isolated test village on a separate loopback port")
		return
	capture = config.screenshot_path
	config.screenshot_path = ""
	game = load("res://scenes/main.tscn").instantiate()
	game.config = config
	root.add_child(game)
	current_scene = game
	deadline = Time.get_ticks_msec() + 45000


func _fail(reason: String) -> void:
	printerr("FAIL ", step, " ", reason)
	quit(1)


func _click(tile: Vector2i, height := 0.0) -> void:
	var pos: Vector2 = game.rig.camera.unproject_position(Grid.tile_to_world(tile) + Vector3.UP * height)
	if not root.get_visible_rect().has_point(pos) or game.hud.is_over_ui(pos):
		_fail("tile outside playable viewport " + str(tile) + " at " + str(pos))
		return
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = pos
		click.global_position = pos
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		root.push_input(click, true)
	print("Clicked ", tile, " at ", pos)


func _later(name: String, delay: int) -> void:
	step = name
	next_ms = Time.get_ticks_msec() + delay


func _journal() -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_J
		key.pressed = down
		root.push_input(key, true)


func _portrait_camera() -> void:
	var center := root.get_visible_rect().size * 0.5
	for i in range(16):
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP
		wheel.position = center
		wheel.pressed = true
		root.push_input(wheel, true)
	var drag := InputEventMouseButton.new()
	drag.button_index = MOUSE_BUTTON_RIGHT
	drag.position = center
	drag.pressed = true
	root.push_input(drag, true)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(60, -105)
	motion.position = center + motion.relative
	motion.button_mask = MOUSE_BUTTON_MASK_RIGHT
	root.push_input(motion, true)
	drag.position = motion.position
	drag.pressed = false
	root.push_input(drag, true)


func _quest_click(want: String) -> void:
	var button: Button = game.hud.journal.action_button()
	if button == null or button.disabled or button.text != want or not button.is_visible_in_tree():
		_fail("missing journal action " + want)
		return
	var pos := button.get_global_rect().get_center()
	var parent := button.get_parent()
	while parent is Control:
		if parent is ScrollContainer and not parent.get_global_rect().has_point(pos):
			parent.ensure_control_visible(button)
			_later(step, 70)
			return
		parent = parent.get_parent()
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = pos
		click.global_position = pos
		click.pressed = down
		root.push_input(click, true)
	step = "accepted" if want == "Accept quest" else "completed"


func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > deadline:
		_fail("timeout")
		return false
	if Time.get_ticks_msec() < next_ms or game == null or not game.state.has_state:
		return false
	var me: Dictionary = game.state.local_player()
	if me.is_empty():
		return false
	var tile := Vector2i(me.x, me.y)
	match step:
		"join":
			if game.characters.size() == 2 and game.node_views.size() == 6:
				if game.state.inventory.wood != 0 or game.state.inventory.ore != 0:
					_fail("expected a new character")
					return false
				# Zoom out through the same input handler a player uses so
				# the quarry stays visible from the alder on narrow screens.
				for i in range(5):
					var zoom := InputEventMouseButton.new()
					zoom.button_index = MOUSE_BUTTON_WHEEL_DOWN
					zoom.position = root.get_visible_rect().size * 0.5
					zoom.pressed = true
					root.push_input(zoom, true)
				_journal()
				_later("accept", 700)
		"accept":
			_quest_click("Accept quest")
		"accepted":
			if game.state.quest("frame").get("status") == "active":
				_journal()
				_later("walk", 400)
		"walk":
			_click(Vector2i(9, 9))
			step = "arrive"
		"arrive":
			if tile == Vector2i(9, 9):
				_later("tree", 800)
		"tree":
			_click(Vector2i(7, 7), 0.8)
			step = "wood"
		"wood":
			if game.state.inventory.wood == 1 and game.state.xp.woodcutting == 10:
				_later("rock", 500)
		"rock":
			_click(Vector2i(12, 6), 0.3)
			step = "ore"
		"ore":
			if game.state.inventory.ore == 1 and game.state.xp.mining == 10:
				_later("return", 700)
		"return":
			_click(Vector2i(9, 9))
			step = "square"
		"square":
			if tile == Vector2i(9, 9) and game.characters.size() == 2:
				_journal()
				_later("complete", 700)
		"complete":
			_quest_click("Complete quest")
		"completed":
			if game.state.quest("frame").get("status") == "complete":
				if game.state.quest("survey").get("status") != "available" or game.state.xp.mining != 20:
					_fail("incorrect quest progression")
					return false
				_later("check", 1700)
		"check":
			if game.hud.journal.action_button() != null or game.hud.skills_panel.row_text("mining") != "Lv 2|20 xp":
				_fail("quest action or skill display did not update")
				return false
			step = "journal capture"
			_after_quest.call_deferred()
		"finish":
			step = "saving"
			_finish.call_deferred()
	return false


func _after_quest() -> void:
	if capture != "":
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		if frame == null or frame.save_png(capture.get_basename() + "-journal.png") != OK:
			_fail("journal capture failed")
			return
	_journal()
	_portrait_camera()
	_later("finish", 1250)


func _finish() -> void:
	if game.characters.size() != 2 or game.rig.distance > 6.0:
		_fail("expected two villagers in a close view")
		return
	if capture != "":
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		if frame == null or frame.save_png(capture) != OK:
			_fail("viewport capture failed")
			return
	print("PASS two character views, click movement, both harvests, quest completion and level 2")
	quit(0)
