extends SceneTree
## Start with survey ingredients. Use actual journal, recipe and encounter buttons.
var scene
var prefix := ""
var tick := -1
var until: int


func _fail(detail: String) -> void:
	printerr("FAIL soundings ", detail)
	quit(1)


func _wait(test: Callable, detail: String) -> void:
	while not test.call():
		if Time.get_ticks_msec() >= until:
			_fail(detail)
			return
		await process_frame


func _capture(tag: String) -> void:
	if prefix.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := prefix + "-" + tag + ".png"
	if FileAccess.file_exists(path) or root.get_texture().get_image().save_png(path) != OK:
		_fail("unused screenshot path required")


func _click(button: Button) -> void:
	if button == null or button.disabled or not button.is_visible_in_tree():
		_fail("button unavailable")
		return
	var at := button.get_global_rect().get_center()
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
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var measure := args.has("--measure")
	args.erase("--measure")
	var cfg := ClientConfig.from_args(args)
	if not cfg.url.begins_with("ws://127.0.0.1:") or cfg.url == ClientConfig.DEFAULT_URL:
		_fail("isolated loopback required")
		return
	prefix = cfg.screenshot_path.get_basename()
	cfg.screenshot_path = ""
	cfg.show_title = false
	until = Time.get_ticks_msec() + 95000
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = cfg
	root.add_child(scene)
	current_scene = scene
	await _wait(func(): return scene.state.has_state and scene.characters.has("Fern"), "join")
	var state: WorldState = scene.state
	var book: QuestJournal = scene.hud.journal
	if measure:
		await _measure(state, book)
		return
	if state.quest("soundings").get("status") != "available" or state.inventory.herbs != 2:
		_fail("missing story or supplies")
		return
	await create_timer(0.75).timeout
	_key(KEY_J)
	await create_timer(0.4).timeout
	var row: Button
	for child in book._list.get_children():
		if child is Button and child.text.begins_with("Beneath the Ferry Wake"):
			row = child
	if row == null:
		_fail("missing journal entry")
		return
	await _reveal(row)
	_click(row)
	await create_timer(0.3).timeout
	var accept := book.action_button()
	if book.selected != "soundings" or accept == null or accept.text != "Accept quest":
		_fail("selection")
		return
	await _reveal(accept)
	_click(accept)
	await _wait(func(): return state.quest("soundings").status == "active", "accept")
	# Scroll away before closing. The next open after the fight must
	# bring the chosen seventh story back into view on its own.
	var rows: ScrollContainer = book.find_child("ListScroll", true, false)
	rows.scroll_vertical = 0
	await process_frame
	_key(KEY_J)
	await process_frame
	_key(KEY_B)
	await create_timer(0.4).timeout
	var shop = scene.workshop
	for id: String in ["stew", "flax", "cloth", "board", "rivets", "skiff", "chart"]:
		var button: Button = shop.choices[id]
		await _reveal(button)
		_click(button)
		await _wait(func(): return state.inventory.get(id, 0) == 1, id)
		await process_frame
	_key(KEY_B)
	scene.rig._yaw_goal = 162.0
	scene.rig._pitch_goal = 30.0
	scene.rig._dist_goal = 5.5
	await create_timer(1.5).timeout
	if state.inventory.stew != 0 or state.inventory.skiff != 1 or state.xp.navigation != 20:
		_fail("chart cost and practice")
		return
	await _capture("shoals")
	_key(KEY_M)
	await _wait(func(): return scene.combat.visible and scene.combat.hunts.has("mire"), "field guide")
	await create_timer(0.35).timeout
	_click(scene.combat.hunts.mire)
	scene.rig._yaw_goal = 65.0
	scene.rig._pitch_goal = 37.0
	scene.rig._dist_goal = 8.0
	await _wait(func(): return state.monsters.mire.phase == "duel", "engage")
	while state.monsters.mire.phase == "duel":
		if Time.get_ticks_msec() >= until:
			_fail("combat timeout")
			return
		if tick == state.tick:
			await process_frame
			continue
		tick = state.tick
		var m: Dictionary = state.monsters.mire
		if m.opponent != state.you or state.xp.magic != 0 or state.inventory.peat != 0:
			_fail("fighter or early credit")
			return
		if m.recovery == 0:
			if m.pulse_in <= m.guard_steps and not m.guarding:
				_click(scene.combat.buttons.ward)
			else:
				_click(scene.combat.buttons.spark)
		await process_frame
	if state.inventory.peat != 1 or state.xp.defence != 25 or state.xp.magic != 25:
		_fail("Mireback loot or practice")
		return
	_key(KEY_J)
	await create_timer(0.8).timeout
	var selected: Button = book.find_child("Quest_soundings", true, false)
	if selected == null or not rows.get_global_rect().grow(1.0).encloses(selected.get_global_rect()):
		_fail("selected row missing after reopening the journal")
		return
	var claim := book.action_button()
	if state.south_gate_open() or not state.blocked_tiles().has(Grid.SOUTH_GATE):
		_fail("gate opened before completing the story")
		return
	if book.selected != "soundings" or not book.objectives_met(state.quest("soundings")) or claim == null or claim.text != "Complete quest":
		_fail("journal completion")
		return
	var detail: ScrollContainer = book.find_child("DetailScroll", true, false)
	detail.scroll_vertical = 0
	await process_frame
	await _capture("soundings")
	await _reveal(claim)
	_click(claim)
	await _wait(func(): return state.quest("soundings").status == "complete", "claim")
	await _wait(func(): return scene.world.south_gate_swing() >= 0.99, "gate swing")
	if not state.south_gate_open() or state.gate_open() or state.blocked_tiles().has(Grid.SOUTH_GATE):
		_fail("claim did not open exactly the southern pass")
		return
	await create_timer(0.25).timeout
	if book.action_button() != null or state.xp.boatbuilding != 65 or state.xp.cooking != 35 or state.xp.navigation != 60:
		_fail("award totals or second claim")
		return
	if state.quest("echo").status != "available" or state.quest("colours").status != "available":
		_fail("another quest changed")
		return
	detail.scroll_vertical = int(detail.get_v_scroll_bar().max_value)
	await process_frame
	await _capture("soundings-done")
	scene.queue_free()
	await create_timer(0.3).timeout
	print("PASS shipwright, shoals, Mireback and permanent XP")
	quit(0)


func _open_measure(book: QuestJournal) -> void:
	_key(KEY_J)
	await create_timer(0.4).timeout
	var row: Button = book.find_child("Quest_measure", true, false)
	if row == null:
		_fail("no tenth row")
		return
	await _reveal(row)
	_click(row)
	await create_timer(0.35).timeout
	if book.selected != "measure":
		_fail("could not select The Long Measure")


func _measure(state: WorldState, book: QuestJournal) -> void:
	if state.quest("measure").get("status") != "available" or state.inventory.wood != 1 or state.inventory.ore != 1:
		_fail("frame reward or survey supplies")
		return
	await create_timer(0.8).timeout
	await _open_measure(book)
	var accept := book.action_button()
	if accept == null or accept.text != "Accept quest":
		_fail("measure acceptance")
		return
	await _reveal(accept)
	_click(accept)
	await _wait(func(): return state.quest("measure").status == "active", "measure active")
	_key(KEY_J)
	await process_frame
	_key(KEY_B)
	await create_timer(0.4).timeout
	for id: String in ["board", "rivets"]:
		var button: Button = scene.workshop.choices[id]
		await _reveal(button)
		_click(button)
		await _wait(func(): return state.inventory.get(id, 0) == 1, id)
		await process_frame
	_key(KEY_B)
	scene._request_move(Vector2i(14, 8))
	await _wait(func(): return state.local_player().x == 14 and state.local_player().y == 8, "bridge approach")
	scene.hud._run_button.button_pressed = true
	await _wait(func(): return state.local_player().running, "run")
	scene._request_move(Vector2i(16, 8))
	await _wait(func(): return state.local_player().x == 16, "bridge crossing")
	var tasks: Array = state.quest("measure").objectives
	if tasks.size() != 4 or tasks[0].current != 1 or tasks[1].current != 1 or tasks[2].current != 1 or tasks[3].current != 0:
		_fail("progress at far bank")
		return
	if state.xp.carpentry != 15 or state.xp.smithing != 15 or state.xp.navigation != 0:
		_fail("early story XP")
		return
	scene.rig._yaw_goal = 151.0
	scene.rig._pitch_goal = 16.0
	scene.rig._dist_goal = 6.1
	scene._request_move(Vector2i(41, 11))
	await _wait(func(): return state.region() == "larkcross" and book.objectives_met(state.quest("measure")), "bell tower steps")
	await create_timer(1.2).timeout
	await _capture("measure-tower")
	scene.net._ws.close(1000, "Return to the tower")
	await _wait(func(): return not state.has_state, "disconnect")
	await _wait(func(): return state.has_state and state.region() == "larkcross", "return")
	await _open_measure(book)
	var claim := book.action_button()
	if claim == null or claim.text != "Complete quest" or state.xp.navigation != 0:
		_fail("measure claim unavailable")
		return
	await _reveal(claim)
	await _capture("measure")
	_click(claim)
	await _wait(func(): return state.quest("measure").status == "complete", "measure completion")
	await create_timer(0.6).timeout
	if book.action_button() != null:
		_fail("second payment button")
		return
	await _capture("measure-done")
	scene.net._ws.close(1000, "Return after payment")
	await _wait(func(): return not state.has_state, "drop")
	await _wait(func(): return state.has_state and state.region() == "larkcross", "restore")
	if state.quest("measure").status != "complete" or state.xp.carpentry != 40 or state.xp.smithing != 40 or state.xp.navigation != 20:
		_fail("measure XP changed")
		return
	if state.inventory.board != 1 or state.inventory.rivets != 1 or state.south_gate_open() or state.gate_open() or state.hollow_gate_open():
		_fail("unexpected items or gate access")
		return
	scene.queue_free()
	await create_timer(0.3).timeout
	print("PASS workshop, bridge stride, tower and one claim")
	quit(0)


func _reveal(button: Button) -> void:
	var parent := button.get_parent()
	while parent is Control:
		if parent is ScrollContainer:
			parent.ensure_control_visible(button)
			await create_timer(0.15).timeout
			if not parent.get_global_rect().has_point(button.get_global_rect().get_center()):
				_fail("button outside scroll area")
				return
		parent = parent.get_parent()
