extends SceneTree
## Produce two real offers from a fresh character. Take part in the first
## and dismiss the second. No test-only reward, item or time commands.
var scene
var output := ""


func _fail(message: String) -> void:
	printerr("FAIL event ", message)
	quit(1)


func _wait_for(test: Callable, detail: String) -> void:
	var limit := Time.get_ticks_msec() + 15000
	while not test.call():
		if Time.get_ticks_msec() >= limit:
			_fail(detail)
			return
		await process_frame


func _items() -> int:
	var bag: Dictionary = scene.state.inventory
	return int(bag.wood + bag.ore + bag.fish + bag.herbs)


func _initialize() -> void:
	var config := ClientConfig.from_args(OS.get_cmdline_user_args())
	if not config.url.begins_with("ws://127.0.0.1:") or config.url == ClientConfig.DEFAULT_URL:
		_fail("use a fresh test village")
		return
	if not config.screenshot_path.is_empty() and DisplayServer.get_name() != "headless":
		output = config.screenshot_path.get_basename() + "-event.png"
	config.screenshot_path = ""
	config.show_title = false
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = config
	root.add_child(scene)
	current_scene = scene
	await _wait_for(func(): return scene.state.has_state, "join")
	if _items() != 0:
		_fail("requires a fresh village")
		return
	var attempts := 0
	var first := ""
	for choice: String in ["Accept", "Dismiss"]:
		for n in 7:
			var id: String = ["t1", "r1", "t2"][attempts % 3]
			var before := _items()
			await _wait_for(func(): return scene.state.nodes[id].ready, "regrowth")
			scene._request_gather(scene.node_views[id])
			await _wait_for(func(): return _items() == before + 1, "harvest " + id)
			attempts += 1
			if not scene.state.event.is_empty():
				break
		var card = scene.hud.event_card
		if not card.visible or card.event_id.is_empty() or card.event_id == first:
			_fail("missing or repeated offer")
			return
		await create_timer(2.4).timeout
		if not root.get_visible_rect().encloses(card.get_global_rect()):
			_fail("offer outside viewport")
			return
		var held := _items()
		var xp: Dictionary = scene.state.xp.duplicate()
		if choice == "Accept":
			first = card.event_id
			if not output.is_empty():
				await RenderingServer.frame_post_draw
				if FileAccess.file_exists(output) or root.get_texture().get_image().save_png(output) != OK:
					_fail("capture")
					return
		card.find_child(choice, true, false).pressed.emit()
		await _wait_for(func(): return scene.state.event.is_empty(), choice)
		var expected := held + (1 if choice == "Accept" else 0)
		if _items() != expected or card.visible or xp != scene.state.xp:
			_fail("incorrect reward or experience")
			return
	scene.queue_free()
	await create_timer(0.15).timeout
	print("PASS two village events, one gift, no XP and clean dismissal")
	quit(0)
