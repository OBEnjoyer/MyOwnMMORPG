extends SceneTree
## Pick each new Lowmere resource through the real camera. The starting
## character earned the pass and level four in all four skills by playing.
var scene
var prefix := ""


func _fail(reason: String) -> void:
	printerr("FAIL Lowmere gathering ", reason)
	quit(1)


func _wait(test: Callable, reason: String) -> void:
	var deadline := Time.get_ticks_msec() + 16000
	while not test.call():
		if Time.get_ticks_msec() > deadline:
			_fail(reason)
			return
		await process_frame


func _shot(tag: String) -> void:
	if prefix.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := prefix + "-" + tag + ".png"
	if FileAccess.file_exists(path) or root.get_texture().get_image().save_png(path) != OK:
		_fail("capture " + tag)


func _click(at: Vector2) -> void:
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


func _journal() -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_J
		event.pressed = down
		root.push_input(event, true)
	await create_timer(0.4).timeout


func _show_button(button: Button) -> void:
	var parent := button.get_parent()
	while parent is Control:
		if parent is ScrollContainer:
			parent.ensure_control_visible(button)
			await create_timer(0.25).timeout
			if not parent.get_global_rect().has_point(button.get_global_rect().get_center()):
				_fail("journal button unreachable")
			return
		parent = parent.get_parent()


func _at(tile: Vector2i) -> bool:
	var p: Dictionary = scene.state.local_player()
	return p.get("x") == tile.x and p.get("y") == tile.y and p.get("action") == "idle"


func _work(id: String, item: String, skill: String, ticks: int, start: Vector2i, yaw: float) -> void:
	var state: WorldState = scene.state
	var node := id in ["t6", "r6"]
	var data: Dictionary = state.nodes.get(id, {}) if node else state.activities.get(id, {})
	if data.get("item") != item or data.get("level") != 4 or data.get("xp") != 70 or data.get("steps") != ticks or data.get("skill") != skill:
		_fail("missing metadata " + id)
		return
	if state.inventory.get(item, -1) != 0:
		_fail("unexpected starting balance " + item)
		return
	var before: int = state.xp[skill]
	scene.rig._yaw_goal = yaw
	scene.rig._pitch_goal = 24.0
	scene.rig._dist_goal = 4.3 if item == "eel" or item == "myrtle" else 5.4
	scene._request_move(start)
	await _wait(func(): return _at(start), "walk to " + item)
	await create_timer(1.1).timeout
	var view: Node3D = scene.node_views[id] if node else scene.activity_views[id]
	var point: Vector3 = view.global_position + Vector3.UP * (0.55 if node else 0.15)
	var mouse: Vector2 = scene.rig.camera.unproject_position(point)
	if not root.get_visible_rect().has_point(mouse) or (scene._pick_node(mouse) if node else scene._pick_activity(mouse)) != view:
		_fail("unreachable pointer " + id)
		return
	_click(mouse)
	await _wait(func(): return state.local_player().get("gather", {}).get("id") == id, "select " + item)
	await _wait(func(): return state.local_player().get("gather", {}).get("elapsed", 0) >= 6, "progress " + item)
	if state.local_player().gather.steps != ticks or state.inventory[item] != 0 or state.xp[skill] != before:
		_fail("early payout or wrong duration " + id)
		return
	if item == "eel":
		# Wait for the live animation to crest while the line is still in.
		var eel: Node3D = view._fish
		await _wait(func(): return eel.visible and eel.position.y > 0.03 or state.inventory.eel > 0, "eel surfacing")
		if state.inventory.eel > 0:
			_fail("eel never surfaced during the cast")
			return
	await _shot(item)
	await _wait(func(): return state.inventory.get(item) == 1, "finish " + item)
	if state.xp[skill] != before + 70 or view.ready_state:
		_fail("wrong reward or cooldown " + id)
		return
	if scene.hud.event_card.visible:
		scene.hud.event_card.dismiss()
		await _wait(func(): return state.event.is_empty(), "dismiss event")


func _shop() -> void:
	var state: WorldState = scene.state
	var before := state.xp.duplicate()
	var panel: BankPanel = scene.hud.bank
	scene.open_strongbox()
	await _wait(func(): return state.at_bank() and panel.visible, "walk from Lowmere to the strongbox")
	await create_timer(0.5).timeout
	for id in ["yew", "eel", "myrtle", "shale"]:
		var slot: Button = panel.find_child("deposit_" + id, true, false)
		if slot == null or slot.disabled or not Hud.ITEM_NAMES.has(id) or Hud.ITEM_GLYPHS.get(id, "bell") == "bell":
			_fail("missing label or strongbox icon " + id)
			return
	var deposit: Button = panel.find_child("deposit_yew", true, false)
	if deposit == null or deposit.disabled:
		_fail("missing yew in the satchel")
		return
	await _show_button(deposit)
	_click(deposit.get_global_rect().get_center())
	await _wait(func(): return state.bank.items.get("yew") == 1 and state.inventory.yew == 0, "store yew")
	await create_timer(0.5).timeout
	await _shot("stored-yew")
	_click(panel.find_child("Close", true, false).get_global_rect().get_center())
	await _wait(func(): return not panel.visible, "close strongbox")
	scene.rig._yaw_goal = 0.0
	scene.rig._pitch_goal = 34.0
	scene.rig._dist_goal = 6.2
	scene._request_move(Vector2i(8, 6))
	await _wait(func(): return _at(Vector2i(8, 6)), "approach Nella")
	await create_timer(1.4).timeout
	_click(scene.rig.camera.unproject_position(scene.merchant_view.aim_point()))
	await _wait(func(): return scene.hud.trader.visible, "open Nella's counter")
	await create_timer(0.4).timeout
	var row: Control = scene.hud.trader.find_child("sell_shale", true, false)
	if row == null or row.get_node("Trade").disabled:
		_fail("missing shale listing")
		return
	var scroll: ScrollContainer = scene.hud.trader.find_child("OfferScroll", true, false)
	scroll.ensure_control_visible(scene.hud.trader.find_child("sell_myrtle", true, false))
	await create_timer(0.4).timeout
	for id in ["yew", "eel", "myrtle", "shale"]:
		var offer: Control = scene.hud.trader.find_child("sell_" + id, true, false)
		if offer == null or not scroll.get_global_rect().encloses(offer.get_node("Trade").get_global_rect()) or not "+8" in offer.get_node("Info").text:
			_fail("missing price or cropped offer " + id)
			return
		if offer.get_node("Trade").disabled != (id == "yew"):
			_fail("wrong sale eligibility " + id)
			return
	_click(row.get_node("Trade").get_global_rect().get_center())
	await _wait(func(): return state.inventory.marks == 8 and state.inventory.shale == 0, "sell shale")
	await create_timer(0.6).timeout
	await _shot("shale-sale")
	_click(scene.hud.trader.find_child("Close", true, false).get_global_rect().get_center())
	await _wait(func(): return not scene.hud.trader.visible, "close Nella's counter")
	if before != state.xp or state.quest("coldlight").status != "active":
		_fail("storage or trade changed XP or story status")
		return
	scene._request_move(Vector2i(25, 20))
	await _wait(func(): return _at(Vector2i(25, 20)), "back to the shale")
	await create_timer(0.6).timeout


func _entry_is_open(state: WorldState, expected: bool) -> bool:
	var gate: Dictionary = state.map.get("hollow_gate", {})
	if gate.get("open") != expected or gate.get("quest") != "coldlight" or gate.get("id") != "hollow":
		return false
	if state.monsters.get("weaver", {}).get("locked") != (not expected):
		return false
	var path := Grid.find_path(Vector2i(32, 23), Vector2i(37, 23), state.blocked_tiles())
	return path.has(Vector2i(33, 23)) and path.size() == 5 if expected else path.is_empty()


func _initialize() -> void:
	var cfg := ClientConfig.from_args(OS.get_cmdline_user_args())
	if not cfg.url.begins_with("ws://127.0.0.1:") or cfg.url == ClientConfig.DEFAULT_URL:
		_fail("isolated loopback required")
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
	if state.region() != "lowmere" or state.gate_open() or not state.south_gate_open() or not _entry_is_open(state, false):
		_fail("wrong starting region")
		return
	var book: QuestJournal = scene.hud.journal
	await create_timer(0.6).timeout
	await _journal()
	var row: Button = book.find_child("Quest_coldlight", true, false)
	if row == null or state.quest("coldlight").get("status") != "available":
		_fail("new story unavailable")
		return
	await _show_button(row)
	_click(row.get_global_rect().get_center())
	await create_timer(0.3).timeout
	var accept := book.action_button()
	if book.selected != "coldlight" or accept == null or accept.text != "Accept quest":
		_fail("eighth story selection")
		return
	await _show_button(accept)
	_click(accept.get_global_rect().get_center())
	await _wait(func(): return state.quest("coldlight").status == "active", "accept")
	await _journal()
	scene.hud._run_button.button_pressed = true
	await _wait(func(): return state.local_player().running, "run")
	await _work("t6", "yew", "woodcutting", 19, Vector2i(6, 20), 42.0)
	await _work("herbs4", "myrtle", "foraging", 17, Vector2i(7, 26), 154.0)
	await _work("pool4", "eel", "fishing", 21, Vector2i(14, 26), 335.0)
	await _work("r6", "shale", "mining", 21, Vector2i(25, 20), 320.0)
	scene._request_move(Vector2i(32, 23))
	await _wait(func(): return _at(Vector2i(32, 23)), "walk to the sealed Hollow")
	if not _entry_is_open(state, false):
		_fail("earned access without claiming the story")
		return
	scene.rig._yaw_goal = -85.0
	scene.rig._pitch_goal = 15.0
	scene.rig._dist_goal = 6.2
	await create_timer(1.6).timeout
	await _shot("hollow-sealed")
	await _shop()
	var bag: Dictionary = state.inventory.duplicate()
	var xp: Dictionary = state.xp.duplicate()
	await _journal()
	var claim := book.action_button()
	if book.selected != "coldlight" or claim == null or claim.text != "Complete quest" or not book.objectives_met(state.quest("coldlight")):
		_fail("eighth story completion")
		return
	var detail: ScrollContainer = book.find_child("DetailScroll", true, false)
	detail.scroll_vertical = 0
	await create_timer(0.4).timeout
	await _shot("coldlight")
	await _show_button(claim)
	_click(claim.get_global_rect().get_center())
	await _wait(func(): return state.quest("coldlight").status == "complete", "claim")
	for skill in ["woodcutting", "mining", "fishing", "foraging"]:
		xp[skill] += 70
	if xp != state.xp or bag != state.inventory or book.action_button() != null or not _entry_is_open(state, true):
		_fail("quest payout or replay")
		return
	detail.scroll_vertical = int(detail.get_v_scroll_bar().max_value)
	await create_timer(1.0).timeout
	await _shot("coldlight-done")
	await _journal()
	scene.net._ws.close(1000, "Return to Lowmere")
	await _wait(func(): return not state.has_state, "disconnect")
	await _wait(func(): return state.has_state and _at(Vector2i(25, 20)), "return")
	if bag != state.inventory or xp != state.xp or state.region() != "lowmere" or state.quest("coldlight").get("status") != "complete" or state.bank.items.get("yew") != 1 or not _entry_is_open(state, true):
		_fail("changed progress")
		return
	scene.queue_free()
	await create_timer(0.3).timeout
	print("PASS four Lowmere harvests, progress, rewards and reconnect")
	quit(0)
