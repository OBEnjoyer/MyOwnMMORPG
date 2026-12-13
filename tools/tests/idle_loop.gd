extends SceneTree
## Observe the gestures selected by the game. No injected animation state.
var prefix := ""


func _fail(detail: String) -> void:
	printerr("FAIL idle ", detail)
	quit(1)


func _shot(tag: String) -> void:
	if prefix.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := prefix + "-idle-" + tag + ".png"
	if FileAccess.file_exists(path) or root.get_texture().get_image().save_png(path) != OK:
		_fail("fresh capture path required")


func _initialize() -> void:
	var config := ClientConfig.from_args(OS.get_cmdline_user_args())
	if not config.url.begins_with("ws://127.0.0.1:") or config.url == ClientConfig.DEFAULT_URL:
		_fail("use a fresh isolated world")
		return
	config.player_name = "Orla"
	prefix = config.screenshot_path.get_basename()
	config.screenshot_path = ""
	config.show_title = false
	var scene = load("res://scenes/main.tscn").instantiate()
	scene.config = config
	root.add_child(scene)
	current_scene = scene
	var deadline := Time.get_ticks_msec() + 25000
	while not scene.characters.has("Orla") or scene.merchant_view == null or scene.clothier_view == null:
		if Time.get_ticks_msec() > deadline:
			_fail("village never appeared")
			return
		await process_frame
	var v: CharacterView = scene.characters.Orla
	var nella: CharacterView = scene.merchant_view.figure
	var iven: CharacterView = scene.clothier_view.figure
	scene.rig._yaw_goal = -22.0
	scene.rig._pitch_goal = 13.0
	scene.rig._dist_goal = 4.1
	var merchant := false
	var clothier := false
	var equipped := false
	var conflict := false
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if not merchant and nella.gesture_weight() > 0.9:
			merchant = true
			await _shot("trader")
		if iven.gesture_weight() > 0.9:
			clothier = true
		if not equipped and v.idle_gesture == "stretch" and v._gesture_time >= 1.35:
			await _shot("stretch")
			var item: Control = scene.hud._items_box.get_node("Item_reed_staff")
			for down in [true, false]:
				var click := InputEventMouseButton.new()
				click.position = item.get_global_rect().get_center()
				click.button_index = MOUSE_BUTTON_LEFT
				click.pressed = down
				root.push_input(click, true)
				await process_frame
			while v.carry != "reed_staff":
				if Time.get_ticks_msec() > deadline:
					_fail("staff did not equip")
					return
				await process_frame
			equipped = true
			await create_timer(0.2).timeout
			conflict = v.idle_gesture == "stretch"
			await _shot("carry")
		if equipped and merchant and clothier:
			break
	if not merchant or not clothier or not equipped:
		_fail("expected two traders and a stretch")
		return
	if conflict:
		_fail("still stretching while carrying a staff")
		return
	scene._request_move(Vector2i(13, 8))
	while not v.is_moving():
		if Time.get_ticks_msec() > deadline:
			_fail("could not walk")
			return
		await process_frame
	await create_timer(0.15).timeout
	if v.idle_gesture != "" or v.carry != "reed_staff" or scene.state.xp.woodcutting != 170:
		_fail("walking or progression")
		return
	scene.queue_free()
	await create_timer(0.2).timeout
	print("PASS idle gestures and carry transition")
	quit(0)
