extends SceneTree
## Real server check for targeting, timed defences, practice and loot.
## First start a new village on a separate loopback port with an empty save.
## godot --path client --script res://tests/monster_loop.gd -- --url=ws://127.0.0.1:8795/ws

var scene
var state: WorldState
var stage := "join"
var tick := -1
var deadline := 0
var prefix := ""
var presses := 0
var defended := false
var captured := false


func _initialize() -> void:
	var config := ClientConfig.from_args(OS.get_cmdline_user_args())
	if not config.url.begins_with("ws://127.0.0.1:") or config.url == ClientConfig.DEFAULT_URL:
		_fail("use an isolated loopback village with a new database")
		return
	prefix = config.screenshot_path.get_basename()
	config.screenshot_path = ""
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = config
	root.add_child(scene)
	current_scene = scene
	state = scene.state
	deadline = Time.get_ticks_msec() + 90000
	await process_frame
	scene.net.server_error.connect(func(code, detail): _fail(code + " " + detail))


func _fail(message: String) -> void:
	printerr("FAIL ", stage, " ", message)
	quit(1)


func _capture(tag: String) -> void:
	if prefix.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := prefix + "-" + tag + ".png"
	if FileAccess.file_exists(path) or root.get_texture().get_image().save_png(path) != OK:
		_fail("cannot create capture")


func _process(_delta: float) -> bool:
	if scene == null:
		return false
	if Time.get_ticks_msec() >= deadline:
		_fail("timed out")
		return false
	if not state.has_state or tick == state.tick:
		return false
	tick = state.tick
	if stage == "join":
		if not state.monsters.has("glimmer") or state.xp.get("attack", -1) != 0:
			_fail("requires a fresh character and a server with monsters")
			return false
		if state.monsters.glimmer.rare_one_in <= state.monsters.mire.rare_one_in:
			_fail("rare odds should improve on the harder encounter")
			return false
		_begin("glimmer")
		return false
	var m: Dictionary = state.monsters[stage]
	if m.phase == "rest":
		if state.inventory.get(m.common) != 1 or not defended:
			_fail("missing loot or timed defence")
			return false
		print("Victory ", stage, "   ", state.inventory, "  ", state.xp)
		if stage == "glimmer":
			for skill: String in ["attack", "strength", "defence", "magic"]:
				if state.xp.get(skill) != m.xp:
					_fail("missing practice " + skill)
					return false
			_begin("mire")
		else:
			if state.xp.get("strength") != m.xp + state.monsters.glimmer.xp:
				_fail("wrong total strength")
				return false
			print("PASS two victories, loot, four techniques and server XP")
			quit(0)
		return false
	if m.phase != "duel":
		return false
	if m.opponent != state.you or state.local_player().monster_id != stage or not scene.combat.visible:
		_fail("mismatched fighter")
		return false
	var panel: Rect2 = scene.combat.get_global_rect()
	if not root.get_visible_rect().encloses(panel) or absf(panel.get_center().x - root.get_visible_rect().get_center().x) > 2:
		_fail("action panel not centered " + str(panel))
		return false
	if stage == "glimmer" and state.xp.attack != 0:
		_fail("practice awarded before victory")
		return false
	if m.guarding:
		defended = true
	if m.recovery != 0:
		return false
	if m.pulse_in <= m.guard_steps:
		if not m.guarding:
			if not captured:
				_capture(stage)
				captured = true
			_press("ward")
		return false
	if stage == "glimmer" and presses < 2:
		_press("quick" if presses == 0 else "spark")
		presses += 1
	elif m.pulse_in >= 7:
		_press("power")
	return false


func _begin(id: String) -> void:
	stage = id
	captured = false
	defended = false
	scene.combat.toggle(state)
	scene.combat.hunts[id].pressed.emit()


func _press(id: String) -> void:
	var button: Button = scene.combat.buttons[id]
	if button.disabled:
		_fail("unavailable technique " + id)
		return
	button.pressed.emit()
