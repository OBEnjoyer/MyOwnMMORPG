extends SceneTree
## Finish the side story through the journal with the reed duel still open.
var scene
var prefix := ""
var until: int


func _fail(detail: String) -> void:
	printerr("FAIL colours ", detail)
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


func _initialize() -> void:
	var cfg := ClientConfig.from_args(OS.get_cmdline_user_args())
	if not cfg.url.begins_with("ws://127.0.0.1:") or cfg.url == ClientConfig.DEFAULT_URL:
		_fail("isolated world required")
		return
	prefix = cfg.screenshot_path.get_basename()
	cfg.screenshot_path = ""
	cfg.show_title = false
	until = Time.get_ticks_msec() + 20000
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = cfg
	root.add_child(scene)
	current_scene = scene
	var state: WorldState = scene.state
	await _wait(func(): return state.has_state, "join")
	await create_timer(1.3).timeout
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEY_J
		e.pressed = down
		root.push_input(e, true)
		await process_frame
	var book: QuestJournal = scene.hud.journal
	var claim := book.action_button()
	if book.selected != "colours" or state.quest("echo").status != "available" or claim == null or claim.disabled or claim.text != "Complete quest":
		_fail("journal choice, side story or missing claim")
		return
	var box := book.find_child("DetailScroll", true, false) as ScrollContainer
	box.ensure_control_visible(claim)
	await create_timer(0.5).timeout
	if not box.get_global_rect().encloses(claim.get_global_rect()) or not root.get_visible_rect().encloses(book.get_global_rect()):
		_fail("clipped journal")
		return
	await _capture("colours")
	await _click(claim.get_global_rect().get_center())
	await _wait(func(): return state.quest("colours").status == "complete", "award")
	await process_frame
	if book.action_button() != null or state.quest("echo").status != "available" or state.gate_open():
		_fail("claimed again or changed the main story")
		return
	if state.xp.foraging != 75 or state.xp.gardening != 50 or state.xp.weaving != 45 or state.inventory.marks != 6:
		_fail("skill totals or balance")
		return
	await create_timer(0.8).timeout
	await _capture("dyebook")
	scene.queue_free()
	await create_timer(0.25).timeout
	print("PASS side story, three skills and no second claim")
	quit(0)
