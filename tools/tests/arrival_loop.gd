extends SceneTree
## Join through the local selector, then exercise real input and snapshots.
var scene
var capture := ""


func _fail(detail: String) -> void:
	printerr("FAIL arrival ", detail)
	quit(1)


func _shot(tag: String) -> void:
	if capture.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var dest := capture + "-" + tag + ".png"
	if FileAccess.file_exists(dest) or root.get_texture().get_image().save_png(dest) != OK:
		_fail("cannot save " + tag)


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	scene._unhandled_input(event)


func _wait_for(test: Callable, detail: String) -> void:
	var limit := Time.get_ticks_msec() + 12000
	while not test.call():
		if Time.get_ticks_msec() >= limit:
			_fail(detail)
			return
		await process_frame


func _initialize() -> void:
	var config := ClientConfig.from_args(OS.get_cmdline_user_args())
	if not config.url.begins_with("ws://127.0.0.1:") or config.url == ClientConfig.DEFAULT_URL:
		_fail("use an isolated village")
		return
	capture = config.screenshot_path.get_basename()
	config.screenshot_path = ""
	config.show_title = true
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = config
	root.add_child(scene)
	current_scene = scene
	await create_timer(1.5).timeout
	var title = scene.welcome
	if title == null or not title.music.playing or title.worlds.item_count != 1:
		_fail("local title or music missing")
		return
	await _shot("title")
	title.player.text = "Fern"
	title.guide.button_pressed = true
	title.launch.pressed.emit()
	await _wait_for(func(): return scene.state.has_state and scene.introduction.visible, "guide after join")
	if scene.state.you != "Fern":
		_fail("identity mismatch")
		return
	var scenery: Dictionary = scene.state.scenery
	var solids := Grid.permanent_solids()
	if scenery.size() != solids.size() + 3 or not scenery.has(Grid.GATE) or not scenery.has(Grid.SOUTH_GATE) or not scenery.has(Vector2i(33, 23)):
		_fail("new character needs three gates closed and %d solids, got %d entries" % [solids.size(), scenery.size()])
		return
	if not solids.all(func(tile: Vector2i) -> bool: return scenery.has(tile)):
		_fail("missing solid scenery")
		return
	await create_timer(0.6).timeout
	await _shot("guide")
	for i in 6:
		scene.introduction.next.pressed.emit()
		await process_frame
		await process_frame
		if not scene.introduction.visible or not root.get_visible_rect().encloses(scene.introduction.get_global_rect()):
			_fail("guide page " + str(i + 2))
			return
		if i == 4:
			await _shot("guide-trader")
		if i == 5:
			await _shot("guide-gear")
	scene.introduction.dismiss.pressed.emit()
	scene.hud._run_button.button_pressed = true
	await _wait_for(func(): return scene.hud.is_running() and scene.state.local_player().get("running", false), "server run")
	_key(KEY_D)
	await _wait_for(func(): return scene.state.local_player().x == 12, "running step")
	_key(KEY_RIGHT)
	await _wait_for(func(): return scene.state.local_player().x == 14, "arrow step")
	_key(KEY_D)
	await _wait_for(func(): return scene.state.local_player().x == 16, "bridge crossing")
	scene.hud._run_button.button_pressed = false
	await _wait_for(func(): return not scene.state.local_player().running, "walk toggle")
	_key(KEY_LEFT)
	await _wait_for(func(): return scene.state.local_player().x == 15, "one walking step")
	_key(KEY_UP)
	await create_timer(0.6).timeout
	if scene.state.local_player().y != 8 or scene.state.local_player().x != 15:
		_fail("walked off bridge")
		return
	scene.queue_free()
	await create_timer(0.15).timeout
	print("PASS local title, guide, shared scenery, run, keyboard and bridge")
	quit(0)
