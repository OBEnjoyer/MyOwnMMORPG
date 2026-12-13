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
	var args := OS.get_cmdline_user_args()
	var wardrobe := args.has("--wardrobe")
	args.erase("--wardrobe")
	var cfg := ClientConfig.from_args(args)
	if not cfg.url.begins_with("ws://127.0.0.1:") or cfg.url == ClientConfig.DEFAULT_URL:
		_fail("isolated world required")
		return
	prefix = cfg.screenshot_path.get_basename()
	cfg.screenshot_path = ""
	cfg.show_title = false
	until = Time.get_ticks_msec() + 40000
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
	if wardrobe:
		await _visit()
	scene.queue_free()
	await create_timer(0.25).timeout
	print("PASS side story, three skills and no second claim")
	quit(0)


func _button(id: String) -> Button:
	var row: Node = scene.hud.clothier.find_child("Colour_" + id, true, false)
	return row.find_child("Action", true, false) as Button if row != null else null


func _use(button: Button) -> void:
	await process_frame
	if button == null or button.disabled or not button.is_visible_in_tree() or not root.get_visible_rect().encloses(button.get_global_rect()):
		_fail("clothier action unreachable")
		return
	await _click(button.get_global_rect().get_center())


func _visit() -> void:
	var state: WorldState = scene.state
	var panel: ClothierPanel = scene.hud.clothier
	var gear: GearView = scene.characters.Fern.get_node("Gear")
	var natural: Color = gear.part_color("Coat")
	var earned := state.xp.duplicate()
	var blue := Color("2b78a6")
	var red := Color("9e3b2f")
	var rig: CameraRig = scene.rig
	scene.hud.toggle_journal()
	await _wait(func(): return scene.characters.has("Milo") and scene.clothier_view != null, "other player and window")
	rig._yaw_goal = 80.0
	rig._pitch_goal = 20.0
	rig._dist_goal = 4.2
	await create_timer(1.6).timeout
	var at := rig.camera.unproject_position(scene.clothier_view.aim_point())
	if not root.get_visible_rect().has_point(at) or scene.hud.is_over_ui(at):
		_fail("clothier window obscured")
		return
	await _point(at)
	await create_timer(0.3).timeout
	await _capture("iven")
	await _click(at)
	await _wait(func(): return state.at_clothier() and panel.visible, "click, walk and open clothier")
	await create_timer(0.6).timeout
	for building in scene.world.occlusion.faded():
		if building.name == "CottageEast":
			_fail("the cottage behind Fern faded")
			return
	if not root.get_visible_rect().encloses(panel.get_global_rect()) or not _button("saffron").disabled or not _button("home").disabled:
		_fail("window fit, price and original outfit")
		return
	await _capture("clothier")
	await _use(_button("kingfisher"))
	await _wait(func(): return gear.part_color("Coat") == blue and not panel.pending, "blue")
	await _use(_button("madder"))
	await _wait(func(): return state.inventory.marks == 1 and not panel.pending, "pay once")
	if gear.part_color("Coat") != blue:
		_fail("purchase should keep blue on")
		return
	await _use(_button("madder"))
	await _wait(func(): return gear.part_color("Coat") == red and not panel.pending, "red")
	await _use(panel.find_child("Close", true, false))
	await _point(Vector2(405, 180))
	rig._yaw_goal = 156.0
	await create_timer(1.2).timeout
	await _capture("madder")
	scene.open_clothier()
	await _use(_button("home"))
	await _wait(func(): return gear.part_color("Coat") == natural and not panel.pending, "natural")
	await create_timer(0.6).timeout
	await _use(_button("kingfisher"))
	await _wait(func(): return gear.part_color("Coat") == blue and not panel.pending, "reapply earned dye")
	await _use(panel.find_child("Close", true, false))
	scene.net.send_intent("equip", "badge")
	await _wait(func(): return gear.worn.get("trinket") == "badge", "badge")
	await _point(Vector2(405, 180))
	await create_timer(1.1).timeout
	if gear.part_color("Coat") != blue:
		_fail("badge reset coat to %s, actual dye is %s" % [gear.part_color("Coat"), state.local_player().get("dye")])
		return
	if state.inventory.marks != 1 or state.xp != earned or state.quest("colours").status != "complete":
		_fail("changed balance or XP")
		return
	await _capture("kingfisher")
	scene.net._ws.close(1000, "wardrobe reconnect")
	await _wait(func(): return not state.has_state, "disconnect")
	await _wait(func(): return state.has_state and scene.characters.has("Fern"), "return")
	await create_timer(0.8).timeout
	var restored: GearView = scene.characters.Fern.get_node("Gear")
	if restored.part_color("Coat") != blue or restored.worn.get("trinket") != "badge" or state.inventory.marks != 1 or state.xp != earned:
		_fail("lost appearance, equipment, payment or progress after reconnect")
		return
	print("PASS earned and purchased colours, one payment and badge")
