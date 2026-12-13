extends SceneTree
## Earn the full price with ordinary harvests, then exercise the actual
## merchant, satchel and equipment controls against a clean village.
var scene
var prefix := ""


func _fail(detail: String) -> void:
	printerr("FAIL market ", detail)
	quit(1)


func _wait_for(test: Callable, detail: String) -> void:
	var until := Time.get_ticks_msec() + 14000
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


func _click(at: Vector2, hold := 0.0) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	root.push_input(motion, true)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = at
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		root.push_input(e, true)
		if down and hold > 0:
			await create_timer(hold).timeout
		await process_frame


func _harvest(id: String, item: String) -> void:
	await _wait_for(func(): return scene.state.nodes[id].ready, "regrowth " + id)
	var old := int(scene.state.inventory.get(item, 0))
	scene._request_gather(scene.node_views[id])
	await _wait_for(func(): return scene.state.inventory.get(item, 0) == old + 1, "gather " + item)
	if scene.hud.event_card.visible:
		scene.hud.event_card.dismiss()
		await _wait_for(func(): return scene.state.event.is_empty(), "dismissed event")


func _trade(side: String, item: String, marks: int) -> void:
	var row: Control = scene.hud.trader.find_child(side + "_" + item, true, false)
	if row == null or row.get_node("Trade").disabled:
		_fail("offer unavailable " + item)
		return
	var scroll: ScrollContainer = scene.hud.trader.find_child("OfferScroll", true, false)
	scroll.ensure_control_visible(row)
	await process_frame
	var button: Button = row.get_node("Trade")
	if not scroll.get_global_rect().encloses(button.get_global_rect()):
		_fail("cannot scroll to " + item)
		return
	# Hold across a server snapshot to exercise in-place button updates.
	await _click(button.get_global_rect().get_center(), 0.35)
	await _wait_for(func(): return scene.state.inventory.marks == marks, "trade " + item)


func _initialize() -> void:
	var config := ClientConfig.from_args(OS.get_cmdline_user_args())
	if not config.url.begins_with("ws://127.0.0.1:") or config.url == ClientConfig.DEFAULT_URL:
		_fail("use a fresh isolated world")
		return
	prefix = config.screenshot_path.get_basename()
	config.screenshot_path = ""
	config.show_title = false
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = config
	root.add_child(scene)
	current_scene = scene
	await _wait_for(func(): return scene.state.has_state and scene.merchant_view != null, "merchant")
	if scene.state.inventory.get("marks", -1) != 0 or scene.state.xp.woodcutting != 0:
		_fail("expected a fresh character")
		return
	scene.hud._run_button.button_pressed = true
	await _wait_for(func(): return scene.state.local_player().running, "run")
	scene._send_quest("accept", "frame")
	await _wait_for(func(): return scene.state.quest("frame").status == "active", "quest")
	await _harvest("t1", "wood")
	await _harvest("r1", "ore")
	scene._send_quest("complete", "frame")
	await _wait_for(func(): return scene.state.quest("frame").status == "complete", "tier unlock")
	for i in 2:
		await _harvest("t4", "willow")
		await _harvest("r4", "tin")
	await _harvest("t4", "willow")
	var xp: Dictionary = scene.state.xp.duplicate()
	scene._request_move(Vector2i(8, 6))
	await _wait_for(func(): return scene.state.local_player().x == 8 and scene.state.local_player().y == 6, "approach trader")
	await create_timer(0.9).timeout
	var aim: Vector3 = scene.merchant_view.aim_point()
	var screen: Vector2 = scene.rig.camera.unproject_position(aim)
	if not root.get_visible_rect().has_point(screen):
		_fail("trader not on screen")
		return
	await _click(screen)
	await _wait_for(func(): return scene.hud.trader.visible, "click merchant")
	await create_timer(0.25).timeout
	await _trade("sell", "wood", 1)
	await _trade("sell", "ore", 2)
	await _trade("sell", "tin", 4)
	await _trade("sell", "tin", 6)
	for n in 3:
		await _trade("sell", "willow", 8 + 2 * n)
	# Let the last purse notification fade before recording the price list.
	await create_timer(2.5).timeout
	var counter: Rect2 = scene.hud.trader.get_global_rect()
	var bounds := root.get_visible_rect()
	await _shot("trader")
	await _trade("buy", "reed_staff", 0)
	await _click(scene.hud.trader.find_child("Close", true, false).get_global_rect().get_center())
	await _wait_for(func(): return not scene.hud.trader.visible, "close trader")
	await _click(scene.hud._items_box.get_node("Item_reed_staff").get_global_rect().get_center())
	await _wait_for(func(): return scene.state.local_player().gear.hand == "reed_staff", "staff equip")
	await _click(scene.hud._pack_tabs.Gear.get_global_rect().get_center())
	await create_timer(2.5).timeout
	await _shot("staff")
	await _click(scene.hud._gear_box.get_node("Weapon").get_global_rect().get_center())
	await _wait_for(func(): return scene.state.inventory.reed_staff == 1 and scene.state.local_player().gear.hand == "", "staff unequip")
	if scene.state.xp != xp or scene.state.inventory.marks != 0:
		_fail("incorrect balance or XP")
		return
	if not bounds.encloses(counter):
		_fail("sales, purchase and gear passed but counter %s outside %s" % [counter, bounds])
		return
	scene.queue_free()
	await create_timer(0.15).timeout
	print("PASS seven sales, twelve marks, staff purchase, wear and removal")
	quit(0)
