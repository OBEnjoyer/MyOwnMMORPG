extends SceneTree
## Starts with earned progress. Complete the fourth quest through its
## journal button, follow the new road and gather inside Starwell.
var scene
var prefix := ""
const GATE := Vector2i(29, 6)
const ROCK := Vector2i(30, 2)
const ROAD := Vector2i(29, 8)


func _fail(detail: String) -> void:
	printerr("FAIL Bracken Rise ", detail)
	quit(1)


func _wait(test: Callable, detail: String) -> void:
	var until := Time.get_ticks_msec() + 16000
	while not test.call():
		if Time.get_ticks_msec() >= until:
			_fail(detail)
			return
		await process_frame


func _shot(tag: String) -> void:
	if prefix.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := prefix + "-" + tag + ".png"
	if FileAccess.file_exists(path) or root.get_texture().get_image().save_png(path) != OK:
		_fail("new capture file required")


func _journal() -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEY_J
		e.pressed = down
		root.push_input(e, true)
	await create_timer(0.5).timeout


func _claim(button: Button) -> void:
	if button == null or button.disabled or button.text != "Complete quest" or not button.is_visible_in_tree():
		_fail("missing lantern claim")
		return
	var parent := button.get_parent()
	while parent is Control:
		if parent is ScrollContainer:
			parent.ensure_control_visible(button)
			await process_frame
			if not parent.get_global_rect().encloses(button.get_global_rect()):
				_fail("clipped claim")
				return
		parent = parent.get_parent()
	await _shot("lantern")
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = button.get_global_rect().get_center()
		e.global_position = e.position
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		root.push_input(e, true)
		await process_frame


func _initialize() -> void:
	var cfg := ClientConfig.from_args(OS.get_cmdline_user_args())
	if not cfg.url.begins_with("ws://127.0.0.1:") or cfg.url == ClientConfig.DEFAULT_URL:
		_fail("use an isolated village")
		return
	prefix = cfg.screenshot_path.get_basename()
	cfg.screenshot_path = ""
	cfg.show_title = false
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = cfg
	root.add_child(scene)
	current_scene = scene
	await _wait(func(): return scene.state.has_state and scene.characters.has("Fern"), "join")
	var state: WorldState = scene.state
	if state.quest("lantern").get("status") != "active" or state.xp.mining != 95 or state.inventory.rowan != 1:
		_fail("missing earned progress")
		return
	if state.region() != "bracken" or state.gate_open() or not state.scenery.has(GATE) or not Grid.approach_path(ROAD, ROCK, state.blocked_tiles()).is_empty():
		_fail("closed route accessible")
		return
	if not scene.node_views.has("r5") or not scene.node_views.has("t5") or not scene.activity_views.has("herbs3") or not scene.activity_views.has("pool3"):
		_fail("missing eastern resources")
		return
	var tree := scene.node_views.t5.get_child(0).get_child(0) as MeshInstance3D
	var seam := scene.node_views.r5.get_child(0).get_child(0) as MeshInstance3D
	if tree.mesh.get_surface_count() != 3 or seam.mesh.get_surface_count() != 2:
		_fail("missing rowan berries or sunstone crystals")
		return
	scene.rig._dist_goal = 9.5
	scene.rig._yaw_goal = -21.0
	scene.rig._pitch_goal = 28.0
	await create_timer(2.5).timeout
	await _shot("bracken")
	scene.combat.toggle(state)
	await create_timer(0.4).timeout
	if not state.monsters.has("veil") or not state.monsters.veil.get("locked", false) or not scene.combat.hunts.has("veil") or not scene.combat.hunts.veil.disabled:
		_fail("Veilfin offered before opening the gate")
		return
	scene.combat.toggle(state)
	await _journal()
	var book: QuestJournal = scene.hud.journal
	if book.selected != "lantern":
		_fail("expected active quest selected")
		return
	await _claim(book.action_button())
	await _wait(func(): return state.quest("lantern").get("status") == "complete", "reward")
	await process_frame
	var route := Grid.approach_path(ROAD, ROCK, state.blocked_tiles())
	if not state.gate_open() or state.scenery.has(GATE) or not route.has(GATE) or book.action_button() != null or state.monsters.veil.locked:
		_fail("gate, preview or re-claim")
		return
	if state.xp.mining != 125 or state.xp.weaving != 45 or state.xp.woodcutting != 175:
		_fail("quest XP")
		return
	await _journal()
	# The capture harness uses dusk for the lanterns. Inspect both new
	# resources in daylight. Normal sessions always follow the shared sky.
	if not prefix.is_empty() and scene.world.atmosphere._preview:
		scene.world.atmosphere.minute = 630.0
	scene._request_gather(scene.node_views.r5)
	await _wait(func(): return state.local_player().y < 6 and state.local_player().action == "gather", "enter")
	scene.rig._dist_goal = 5.7
	scene.rig._yaw_goal = 214.0
	scene.rig._pitch_goal = 31.0
	await create_timer(1.8).timeout
	if state.region() != "starwell" or scene.hud.region_name() != "The Starwell" or scene.world.gate_swing() < 0.95:
		_fail("region, name or open gate")
		return
	await _shot("starwell")
	await _wait(func(): return state.inventory.sunstone == 1 and state.xp.mining == 170, "sunstone yield")
	scene._request_move(ROAD)
	await _wait(func(): return state.local_player().x == ROAD.x and state.local_player().y == ROAD.y, "return")
	scene._request_move(Vector2i(24, 5))
	await _wait(func(): return state.local_player().x == 24 and state.local_player().y == 5, "rowan")
	scene.rig._dist_goal = 7.8
	scene.rig._yaw_goal = 48.0
	scene.rig._pitch_goal = 10.0
	await create_timer(1.5).timeout
	scene._request_gather(scene.node_views.t5)
	await _wait(func(): return state.local_player().action == "gather", "cut")
	await create_timer(1.3).timeout
	await _shot("rowan")
	await _wait(func(): return state.inventory.rowan == 2 and state.xp.woodcutting == 220, "rowan yield")
	scene.queue_free()
	await create_timer(0.2).timeout
	print("PASS fourth quest, personal gate, sunstone and return")
	quit(0)
