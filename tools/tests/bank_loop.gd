extends SceneTree
## An earned inventory, a real chest click, bank button presses, a second
## character and a reconnect. Use a fresh isolated server from TestClientLoop.
var scene
var panel: BankPanel
var prefix := ""
var until: int


func _fail(detail: String) -> void:
	printerr("FAIL strongbox ", detail)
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
		_fail("new capture file required")


func _point(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	root.push_input(motion, true)
	await process_frame


func _click(at: Vector2) -> void:
	await _point(at)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = at
		e.global_position = at
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		root.push_input(e, true)
		await process_frame


func _press(id: String) -> void:
	await process_frame
	var button := panel.find_child(id, true, false) as Button
	if button == null or not button.is_visible_in_tree() or button.disabled or not root.get_visible_rect().encloses(button.get_global_rect()):
		_fail("cannot reach " + id)
		return
	await _click(button.get_global_rect().get_center())


func _initialize() -> void:
	var cfg := ClientConfig.from_args(OS.get_cmdline_user_args())
	if not cfg.url.begins_with("ws://127.0.0.1:") or cfg.url == ClientConfig.DEFAULT_URL:
		_fail("isolated server required")
		return
	prefix = cfg.screenshot_path.get_basename()
	cfg.screenshot_path = ""
	cfg.show_title = false
	until = Time.get_ticks_msec() + 36000
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = cfg
	root.add_child(scene)
	current_scene = scene
	var state: WorldState = scene.state
	await _wait(func(): return state.has_state and scene.strongbox_view != null, "join")
	panel = scene.hud.bank
	var xp := state.xp.duplicate()
	var start := state.inventory.duplicate()
	if state.at_bank() or state.bank.revision != 0 or start.wood != 7 or start.marks != 6 or panel.visible:
		_fail("starting balances")
		return
	var other := NetClient.new()
	var witness := WorldState.new()
	root.add_child(other)
	other.state_received.connect(func(s: Dictionary): witness.apply(s))
	other.start(cfg.url, "Pip")
	await _wait(func(): return witness.has_state and state.players.has("Pip"), "observer")
	scene.rig._yaw_goal = 158.0
	scene.rig._pitch_goal = 36.0
	# A square viewport leaves less horizontal room beside the satchel.
	# Zoom out enough to put the chest in the playable part of that view.
	var screen := root.get_visible_rect()
	scene.rig._dist_goal = 5.8 if screen.size.aspect() < 1.4 else 3.9
	await create_timer(1.8).timeout
	var at: Vector2 = scene.rig.camera.unproject_position(scene.strongbox_view.aim_point())
	if not screen.has_point(at) or scene.hud.is_over_ui(at) or not scene._pick_strongbox(at) or scene._pick_merchant(at):
		_fail("unreachable chest at %s in %s" % [at, screen])
		return
	await _point(at)
	await create_timer(0.35).timeout
	await _capture("strongbox")
	await _click(at)
	await _wait(func(): return state.at_bank() and panel.visible, "click, walk and open")
	await create_timer(0.4).timeout
	await _press("Amount5")
	await _press("deposit_wood")
	await _wait(func(): return panel.revision == 1 and not panel.pending, "deposit five")
	if state.inventory.wood != 2 or state.bank.items.wood != 5:
		_fail("partial stack")
		return
	await _press("deposit_marks")
	await _wait(func(): return panel.revision == 2, "deposit marks")
	await _press("AmountAll")
	await _press("deposit_willow")
	await _wait(func(): return panel.revision == 3, "move all willow")
	await _point(scene.hud.side_panel.tab("bag").get_global_rect().get_center())
	await create_timer(0.6).timeout
	if state.inventory.marks != 1 or state.bank.items.marks != 5 or state.bank.items.willow != 3 or not root.get_visible_rect().encloses(panel.get_global_rect()):
		_fail("visible quantities")
		return
	await _capture("bank")
	await _press("DepositAll")
	await _wait(func(): return panel.revision == 4, "bulk deposit")
	for item: String in start:
		if state.inventory.get(item, 0) != 0 or state.bank.items.get(item, 0) != start[item]:
			_fail("bulk transfer " + item)
			return
	if state.local_player().gear.trinket != "badge" or not panel._all.disabled:
		_fail("worn item or repeat transfer")
		return
	await _press("Amount1")
	await _press("withdraw_wood")
	await _wait(func(): return panel.revision == 5, "withdraw one")
	await _press("AmountAll")
	await _press("withdraw_marks")
	await _wait(func(): return panel.revision == 6, "withdraw marks")
	if state.inventory.wood != 1 or state.bank.items.wood != 6 or state.inventory.marks != 6 or state.bank.items.has("marks") or state.xp != xp:
		_fail("withdrawal totals")
		return
	var saved := state.bank.duplicate(true)
	await _press("Close")
	scene.net._ws.close(1000, "test reconnect")
	await _wait(func(): return not state.has_state and not witness.players.has("Fern"), "disconnected")
	if not witness.bank.items.is_empty() or witness.bank.revision != 0:
		_fail("another player saw a balance")
		return
	await _wait(func(): return state.has_state and state.at_bank(), "reconnect")
	if state.bank != saved or state.inventory.marks != 6 or state.inventory.wood != 1 or state.xp != xp or state.quest("frame").status != "complete":
		_fail("changed after reconnect")
		return
	await _click(scene.hud.side_panel.tab("gear").get_global_rect().get_center())
	await _click(scene.hud._gear_box.get_node("Trinket").get_global_rect().get_center())
	await _wait(func(): return state.inventory.badge == 1, "taking off badge")
	scene.open_strongbox()
	await create_timer(0.35).timeout
	await _press("deposit_badge")
	await _wait(func(): return panel.revision == 7 and state.inventory.badge == 0, "putting away badge")
	await _press("Close")
	scene.workshop.toggle()
	await create_timer(0.6).timeout
	var badge: Button = scene.workshop.choices.badge
	if not badge.disabled or not badge.text.contains("In your strongbox") or state.bank.items.badge != 1:
		_fail("stored badge offered again")
		return
	await _capture("stored")
	other.shutdown()
	other.queue_free()
	scene.queue_free()
	await create_timer(0.3).timeout
	print("PASS strongbox split, deposit, withdraw and reconnect")
	quit(0)
