extends SceneTree
## Run on a new test village with a second client already in the square.
## Feed actual pointer events through Godot and inspect authoritative results.
## Optional --screenshot captures harvesting, the journal and both villagers.

var game
var deadline: int
var step := "join"
var next_ms := 0
var capture := ""
# (10, 8) is Milo's spawn. Clicking another player's tile now offers an
# exchange, so walk to the empty lane beside the quarry instead.
const QUARRY_APPROACH := Vector2i(11, 9)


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
	deadline = Time.get_ticks_msec() + 100000


func _fail(reason: String) -> void:
	printerr("FAIL ", step, " ", reason)
	quit(1)


func _click(tile: Vector2i, height := 0.0) -> void:
	var pos: Vector2 = game.rig.camera.unproject_position(Grid.tile_to_world(tile) + Vector3.UP * height)
	if not root.get_visible_rect().has_point(pos) or game.hud.is_over_ui(pos):
		_fail("tile outside playable viewport " + str(tile) + " at " + str(pos) + " viewport " + str(root.get_visible_rect()) + " HUD " + str(game.hud.is_over_ui(pos)))
		return
	_pointer(pos)
	print("Clicked ", tile, " at ", pos)


func _pointer(pos: Vector2) -> void:
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = pos
		click.global_position = pos
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		root.push_input(click, true)


func _later(name: String, delay: int) -> void:
	step = name
	next_ms = Time.get_ticks_msec() + delay


func _key(code: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = down
		root.push_input(key, true)


func _journal() -> void:
	_key(KEY_J)


func _zoom_out() -> void:
	# Tilt above the crowns for ground clicks behind the harvestable trees.
	_orbit(Vector2(0, 105))
	for i in range(9):
		var zoom := InputEventMouseButton.new()
		zoom.button_index = MOUSE_BUTTON_WHEEL_DOWN
		zoom.position = root.get_visible_rect().size * 0.5
		zoom.pressed = true
		root.push_input(zoom, true)


func _portrait_camera(turns := 16, orbit := 60.0) -> void:
	var center := root.get_visible_rect().size * 0.5
	for i in range(turns):
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP
		wheel.position = center
		wheel.pressed = true
		root.push_input(wheel, true)
	_orbit(Vector2(orbit, -210))


func _orbit(offset: Vector2) -> void:
	var center := root.get_visible_rect().size * 0.5
	var drag := InputEventMouseButton.new()
	drag.button_index = MOUSE_BUTTON_RIGHT
	drag.position = center
	drag.pressed = true
	root.push_input(drag, true)
	var motion := InputEventMouseMotion.new()
	motion.relative = offset
	motion.position = center + motion.relative
	motion.button_mask = MOUSE_BUTTON_MASK_RIGHT
	root.push_input(motion, true)
	drag.position = motion.position
	drag.pressed = false
	root.push_input(drag, true)


func _quest_click(want: String, after: String) -> void:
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
	_pointer(pos)
	step = after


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
			if game.characters.size() == 2:
				if game.state.nodes.size() != 12 or game.state.activities.size() != 8 or game.node_views.size() != game.state.nodes.size() or game.activity_views.size() != game.state.activities.size():
					_fail("expected views for twelve nodes and eight activities")
					return false
				if game.state.inventory.wood != 0 or game.state.inventory.ore != 0:
					_fail("expected a new character")
					return false
				# Zoom out through the same input handler a player uses so
				# the quarry stays visible from the alder on narrow screens.
				_zoom_out()
				_later("show quests", 400)
		"show quests":
			if game.hud.side_panel.badge_text("quests") != "1":
				_fail("expected one available story")
				return false
			_key(KEY_F4)
			_later("open first row", 350)
		"open first row":
			var row: Button = game.hud.quest_summary.get_node("Row_frame")
			if not row.is_visible_in_tree() or game.hud.side_panel.current != "quests":
				_fail("F4 did not show the quest list")
				return false
			_pointer(row.get_global_rect().get_center())
			_later("accept", 700)
		"accept":
			_quest_click("Accept quest", "accepted")
		"accepted":
			if game.state.quest("frame").get("status") == "active":
				_journal()
				_later("fold quests", 300)
		"fold quests":
			_key(KEY_F4)
			_later("open skills", 300)
		"open skills":
			if not game.hud.side_panel.collapsed:
				_fail("same tab key did not fold the list")
				return false
			_key(KEY_F3)
			_later("walk", 400)
		"walk":
			if not game.hud.skills_panel.is_visible_in_tree() or game.hud.side_panel.current != "skills":
				_fail("F3 did not restore the panel")
				return false
			_click(Vector2i(9, 9))
			step = "arrive"
		"arrive":
			if tile == Vector2i(9, 9):
				_portrait_camera(9, 150.0)
				_later("alder view", 1200)
		"alder view":
			step = "saving alder"
			_harvest_view.call_deferred("alder", "tree")
		"tree":
			_click(Vector2i(7, 7), 2.3)
			step = "wood"
		"wood":
			if game.state.inventory.wood == 1 and game.state.xp.woodcutting == 10:
				_later("to quarry", 500)
		"to quarry":
			if game.hud.side_panel.badge_text("bag") != "+" or game.hud.skills_panel.row_text("woodcutting") != "Lv 1|10 xp":
				_fail("hidden bag or visible woodcutting progress")
				return false
			_key(KEY_F1)
			_click(QUARRY_APPROACH)
			step = "near quarry"
		"near quarry":
			if tile == QUARRY_APPROACH:
				_later("rock", 900)
		"rock":
			_click(Vector2i(12, 6), 0.3)
			_portrait_camera(16, 396.0)
			step = "mining"
		"mining":
			if me.action == "gather":
				_later("ore view", 420)
		"ore view":
			step = "saving ore"
			_harvest_view.call_deferred("ore", "ore")
		"ore":
			if game.state.inventory.ore == 1 and game.state.xp.mining == 10:
				_later("return", 700)
		"return":
			if game.hud.side_panel.current != "bag" or game.hud.side_panel.badge_text("bag") != "" or game.hud.quest_summary.ready_count != 1:
				_fail("bag badge or first quest completion hint")
				return false
			_click(Vector2i(9, 9))
			step = "square"
		"square":
			if tile == Vector2i(9, 9) and game.characters.size() == 2:
				_journal()
				_later("complete", 700)
		"complete":
			_quest_click("Complete quest", "completed")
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
		"select survey":
			for button: Button in game.hud.journal.find_children("*", "Button", true, false):
				if button.text.begins_with("Where the Water Turns"):
					_pointer(button.get_global_rect().get_center())
					_later("accept survey", 350)
					return false
			_fail("missing second story")
		"accept survey":
			_quest_click("Accept quest", "survey active")
		"survey active":
			if game.state.quest("survey").get("status") == "active":
				_journal()
				_later("approach river", 450)
		"approach river":
			_click(Vector2i(12, 9))
			step = "river bank"
		"river bank":
			if tile == Vector2i(12, 9):
				_later("pool", 900)
		"pool":
			_click(Vector2i(15, 10), 0.1)
			step = "fish"
		"fish":
			if game.state.inventory.fish == 1 and game.state.xp.fishing == 10:
				_later("herbs", 500)
		"herbs":
			_click(Vector2i(6, 10), 0.15)
			step = "forage"
		"forage":
			if game.state.inventory.herbs == 1 and game.state.xp.foraging == 10:
				_journal()
				_later("complete survey", 400)
		"complete survey":
			_quest_click("Complete quest", "check survey")
		"check survey":
			if game.state.quest("survey").get("status") == "complete":
				if game.hud.journal.action_button() != null or game.state.xp.foraging != 25 or game.state.xp.fishing != 25 or game.state.quest("echo").get("status") != "available":
					_fail("incorrect survey rewards")
					return false
				for sound in ["chop", "mine", "rustle", "splash", "level"]:
					if not game.sfx.played.has(sound):
						_fail("no sound requested for " + sound)
						return false
				step = "closing"
				_finish_audio.call_deferred()
	return false


func _finish_audio() -> void:
	var before: int = game.sfx.played.size()
	var toggle: Rect2 = game.hud._sound_button.get_global_rect()
	if toggle.intersects(game.workshop.opener.get_global_rect()):
		_fail("Sound and Village activities overlap")
		return
	_pointer(toggle.get_center())
	await process_frame
	game.sfx.play("coin")
	if game.sfx.enabled or game.sfx.played.size() != before or Sfx.load_enabled():
		_fail("sound switch did not mute and save")
		return
	_pointer(toggle.get_center())
	await process_frame
	if not game.sfx.enabled or not Sfx.load_enabled():
		_fail("sound switch did not restore effects")
		return
	await create_timer(0.25).timeout
	print("PASS two character views, four activities, two quests and level 2, five effects and mute")
	quit(0)


func _harvest_view(subject: String, after: String) -> void:
	if capture != "":
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		if frame == null or frame.save_png(capture.get_basename() + "-" + subject + ".png") != OK:
			_fail("harvest capture failed")
			return
	_key(KEY_HOME)
	_zoom_out()
	_later(after, 800)


func _after_quest() -> void:
	if capture != "":
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		if frame == null or frame.save_png(capture.get_basename() + "-journal.png") != OK:
			_fail("journal capture failed")
			return
	_journal()
	_key(KEY_F3)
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
	_key(KEY_HOME)
	_zoom_out()
	_journal()
	_later("select survey", 600)
