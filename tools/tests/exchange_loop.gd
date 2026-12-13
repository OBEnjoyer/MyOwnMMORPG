extends SceneTree
## A real player click, cancellation, revised offer and two-party settlement.
var scene
var panel: ExchangePanel
var prefix := ""
var until: int


func _fail(detail: String) -> void:
	printerr("FAIL exchange ", detail)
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


func _logged(part: String) -> bool:
	for line: Label in scene.hud._log.get_children():
		if line.text.contains(part):
			return true
	return false


func _initialize() -> void:
	var cfg := ClientConfig.from_args(OS.get_cmdline_user_args())
	if not cfg.url.begins_with("ws://127.0.0.1:") or cfg.url == ClientConfig.DEFAULT_URL:
		_fail("isolated village required")
		return
	prefix = cfg.screenshot_path.get_basename()
	cfg.screenshot_path = ""
	cfg.show_title = false
	until = Time.get_ticks_msec() + 35000
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = cfg
	root.add_child(scene)
	current_scene = scene
	var a: WorldState = scene.state
	await _wait(func(): return a.has_state, "Fern")
	panel = scene.hud.exchange
	var pip := NetClient.new()
	var b := WorldState.new()
	root.add_child(pip)
	pip.state_received.connect(func(s: Dictionary): b.apply(s))
	pip.start(cfg.url, "Pip")
	await _wait(func(): return b.has_state and scene.characters.has("Pip"), "Pip")
	var before := [a.inventory, b.inventory, a.xp, b.xp, a.quests, b.quests].duplicate(true)
	if a.inventory.wood != 2 or b.inventory.ore != 2 or panel.visible:
		_fail("supplies")
		return
	scene.rig._yaw_goal = 10.0
	scene.rig._pitch_goal = 25.0
	scene.rig._dist_goal = 5.4
	await create_timer(1.8).timeout
	var at: Vector2 = scene.rig.camera.unproject_position(Vector3(11, 0, 8))
	await _click(at)
	await _wait(func(): return panel.visible and panel.phase == "outgoing" and b.exchange.get("phase") == "incoming", "click Pip to invite")
	await _press("Cancel")
	await _wait(func(): return not panel.visible and b.exchange.is_empty(), "cancel")
	if not _logged("Nothing changed hands") or before != [a.inventory, b.inventory, a.xp, b.xp, a.quests, b.quests] or a.exchange_receipt != "":
		_fail("cancelled invitation")
		return
	pip.send_exchange_invite("Fern")
	await _wait(func(): return panel.visible and panel.phase == "incoming", "invitation")
	await create_timer(0.4).timeout
	await _capture("invite")
	await _press("Accept")
	await _wait(func(): return panel.phase == "editing" and b.exchange.get("phase") == "editing", "editor")
	var ticket: String = b.exchange.token
	await _press("AmountAll")
	await _press("offer_wood")
	await _wait(func(): return b.exchange.theirs.count == 2, "both logs offered")
	pip.send_exchange_offer(ticket, b.exchange.revision, "ore", 2)
	var confirm := panel.find_child("Confirm", true, false) as Button
	await _wait(func(): return a.exchange.theirs.count == 2 and not confirm.disabled, "review")
	await _press("Confirm")
	await _wait(func(): return b.exchange.theirs.confirmed, "first confirmation")
	pip.send_exchange_offer(ticket, b.exchange.revision, "ore", 1)
	await _wait(func(): return a.exchange.theirs.count == 1 and b.exchange.mine.count == 1, "revision")
	if a.exchange.mine.confirmed or b.exchange.theirs.confirmed or not confirm.disabled or panel.lock_left <= 0.0 or before != [a.inventory, b.inventory, a.xp, b.xp, a.quests, b.quests]:
		_fail("the offer changed without clearing consent")
		return
	await _point(Vector2(450, 250))
	await process_frame
	await _capture("revised")
	pip.send_exchange_confirm(ticket, b.exchange.revision)
	await _wait(func(): return a.exchange.theirs.confirmed and not confirm.disabled, "review again")
	if not confirm.tooltip_text.contains("2 Alder logs") or not confirm.tooltip_text.contains("1 Russet ore"):
		_fail("exact final quantities")
		return
	await create_timer(0.5).timeout
	await _capture("exchange")
	await _press("Confirm")
	await _wait(func(): return not panel.visible and a.exchange_receipt == ticket and b.exchange_receipt == ticket, "receipts")
	if a.inventory.wood != 0 or a.inventory.ore != 1 or b.inventory.wood != 2 or b.inventory.ore != 1 or before.slice(2) != [a.xp, b.xp, a.quests, b.quests] or not _logged("gave 2 Alder logs, received 1 Russet ore"):
		_fail("settlement totals, progress or log")
		return
	await create_timer(0.6).timeout
	await _capture("receipt")
	pip.shutdown()
	pip.queue_free()
	scene.queue_free()
	await create_timer(0.25).timeout
	print("PASS invite, cancel, changed offer, two confirmations and receipts")
	quit(0)
