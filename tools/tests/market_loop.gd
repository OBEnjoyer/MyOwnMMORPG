extends SceneTree
## Exercise the merchant, workshop, satchel and gear controls against a
## clean village. Outfit and ridge routes resume earned progress.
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


func _return_to_square() -> void:
	scene._request_move(Vector2i(10, 7))
	await _wait_for(func(): return scene.state.local_player().x == 10 and scene.state.local_player().y == 7, "square approach")
	scene._request_move(Vector2i(10, 8))
	await _wait_for(func(): return scene.state.local_player().x == 10 and scene.state.local_player().y == 8, "square")
	scene.rig._yaw_goal = -12.0
	scene.rig._pitch_goal = 17.0
	scene.rig._dist_goal = 4.3
	await create_timer(1.6).timeout


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		# The dummy display resets the root to 64x64 on the first frame.
		await process_frame
		root.size = Vector2i(1600, 900)
	var args := OS.get_cmdline_user_args()
	var receipt := args.has("--receipt")
	args.erase("--receipt")
	var tamsin := args.has("--tamsin")
	args.erase("--tamsin")
	var gear := args.has("--gear")
	var rare := args.has("--raregear")
	args.erase("--raregear")
	var mantle := args.has("--mantle")
	args.erase("--mantle")
	var rain := args.has("--rainstaff")
	args.erase("--rainstaff")
	var outfit := args.has("--outfit")
	var ridge := args.has("--ridge")
	args.erase("--ridge")
	args.erase("--outfit")
	args.erase("--gear")
	var config := ClientConfig.from_args(args)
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
	if receipt:
		await _receipt_route()
		return
	if tamsin:
		await _tamsin_route()
		return
	if rare:
		await _rare_route()
		return
	if rain:
		await _rain_route()
		return
	if mantle:
		await _mantle_route()
		return
	if ridge:
		await _ridge_route()
		return
	if outfit:
		await _inspect_outfit()
		return
	if scene.state.inventory.get("marks", -1) != 0 or scene.state.xp.woodcutting != 0:
		_fail("expected a fresh character")
		return
	scene.hud._run_button.button_pressed = true
	await _wait_for(func(): return scene.state.local_player().running, "run")
	if gear:
		await _gear_route()
		return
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
	# The initial 43 degree view puts the cottage between us and Nella.
	await create_timer(1.4).timeout
	var aim: Vector3 = scene.merchant_view.aim_point()
	var blocked: Vector2 = scene.rig.camera.unproject_position(aim)
	if not root.get_visible_rect().has_point(blocked) or scene._pick_merchant(blocked):
		_fail("merchant target behind cottage")
		return
	scene.rig._yaw_goal = 0.0
	scene.rig._pitch_goal = 34.0
	await create_timer(1.5).timeout
	var screen: Vector2 = scene.rig.camera.unproject_position(aim)
	if not root.get_visible_rect().has_point(screen) or not scene._pick_merchant(screen):
		_fail("missing clear view of trader")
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
	var scroll: ScrollContainer = scene.hud.trader.find_child("OfferScroll", true, false)
	scroll.ensure_control_visible(scene.hud.trader.find_child("buy_reed_staff", true, false))
	await process_frame
	await _shot("trader")
	await _trade("buy", "reed_staff", 0)
	await _click(scene.hud.trader.find_child("Close", true, false).get_global_rect().get_center())
	await _wait_for(func(): return not scene.hud.trader.visible, "close trader")
	await _click(scene.hud._items_box.get_node("Item_reed_staff").get_global_rect().get_center())
	await _wait_for(func(): return scene.state.local_player().gear.hand == "reed_staff", "staff equip")
	await _return_to_square()
	if not scene.characters.Fern.get_node("Gear").pieces().has("reed_staff"):
		_fail("missing carried staff")
		return
	await _click(scene.hud.side_panel.tab("gear").get_global_rect().get_center())
	await create_timer(2.5).timeout
	await _shot("staff")
	await _carry("reed_staff", "staff-walk")
	await _click(scene.hud._gear_box.get_node("Weapon").get_global_rect().get_center())
	await _wait_for(func(): return scene.state.inventory.reed_staff == 1 and scene.state.local_player().gear.hand == "", "staff unequip")
	if scene.state.xp != xp or scene.state.inventory.marks != 0:
		_fail("incorrect balance or XP")
		return
	if not scene.sfx.played.has("coin"):
		_fail("missing trade effect")
		return
	if not bounds.encloses(counter):
		_fail("sales, purchase and gear passed but counter %s outside %s" % [counter, bounds])
		return
	scene.queue_free()
	await create_timer(0.15).timeout
	print("PASS seven sales, twelve marks, staff purchase, wear and removal")
	quit(0)


func _workshop(item: String) -> void:
	var shop = scene.workshop
	var old := int(scene.state.inventory.get(item, 0))
	shop.toggle()
	await process_frame
	var button: Button = shop.choices[item]
	shop.scroll.ensure_control_visible(button)
	await process_frame
	if button.disabled or not button.is_visible_in_tree():
		_fail("unavailable recipe " + item)
		return
	await _click(button.get_global_rect().get_center())
	await _wait_for(func(): return scene.state.inventory.get(item, 0) == old + 1, item)
	shop.close()


## The gear button moves when the first inventory arrives. Give the tab
## and then the newly visible page time to lay out before clicking.
func _open_patterns(hud: Hud) -> void:
	await process_frame
	await process_frame
	await _click(hud.side_panel.tab("gear").get_global_rect().get_center())
	await _wait_for(func(): return hud._craft_gear_button.is_visible_in_tree(), "gear page")
	await process_frame
	await _click(hud._craft_gear_button.get_global_rect().get_center())
	await _wait_for(func(): return hud.gear_panel.visible, "open recipes")


func _gear_route() -> void:
	var hud = scene.hud
	await _wait_for(func(): return scene.characters.has("Milo"), "second player")
	var local_gear: GearView = scene.characters.Fern.get_node("Gear")
	var base: Variant = local_gear.part_color("Coat")
	if scene.state.gear_recipes.size() != 13:
		_fail("expected thirteen gear recipes")
		return
	await _open_patterns(hud)
	await create_timer(0.4).timeout
	var panel: Control = hud.gear_panel
	await _wait_for(func(): return panel.find_child("gear_reed_coat", true, false) != null, "coat row")
	var craft: Button = panel.find_child("gear_reed_coat", true, false).find_child("Craft", true, false)
	if not panel.visible or not craft.disabled:
		_fail("level gate")
		return
	await _click(panel.find_child("Close", true, false).get_global_rect().get_center())
	await _click(hud.side_panel.tab("bag").get_global_rect().get_center())
	for i in 2:
		await _wait_for(func(): return scene.state.activities.herbs.ready, "mint regrowth")
		scene._request_activity(scene.activity_views.herbs)
		await _wait_for(func(): return scene.state.inventory.herbs == 1, "gather mint")
		await _workshop("flax")
	await _workshop("cloth")
	if scene.state.xp.weaving != 20 or scene.state.inventory.flax != 1:
		_fail("weaving unlock")
		return
	await _open_patterns(hud)
	await _wait_for(func(): return panel.visible and not craft.disabled, "recipe available")
	await create_timer(2.5).timeout
	if not root.get_visible_rect().encloses(panel.get_global_rect()):
		_fail("gear panel outside viewport")
		return
	await _shot("patterns")
	await _click(craft.get_global_rect().get_center(), 0.35)
	await _wait_for(func(): return scene.state.inventory.reed_coat == 1, "coat")
	if not scene.sfx.played.has("craft"):
		_fail("missing workbench effect")
		return
	if not craft.disabled or scene.state.inventory.flax != 0 or scene.state.inventory.cloth != 0 or scene.state.xp.weaving != 45:
		_fail("cost, XP or ownership")
		return
	await _click(panel.find_child("Close", true, false).get_global_rect().get_center())
	await _click(hud.side_panel.tab("bag").get_global_rect().get_center())
	await _click(hud._items_box.get_node("Item_reed_coat").get_global_rect().get_center())
	await _wait_for(func(): return scene.state.local_player().gear.body == "reed_coat", "wear")
	await _return_to_square()
	if local_gear.part_color("Coat") != Color("7c8a4a") or local_gear.part_color("Coat") == base:
		_fail("coat not shown on avatar")
		return
	await _click(hud.side_panel.tab("gear").get_global_rect().get_center())
	await create_timer(2.5).timeout
	await _shot("coat")
	await _click(hud._gear_box.get_node("Body").get_global_rect().get_center())
	await _wait_for(func(): return scene.state.inventory.reed_coat == 1 and scene.state.local_player().gear.body == "", "remove")
	if scene.state.xp.weaving != 45 or local_gear.part_color("Coat") != base:
		_fail("unexpected XP or color from wearing")
		return
	await create_timer(0.65).timeout
	scene.queue_free()
	await create_timer(0.15).timeout
	print("PASS mint to flax, cloth, coat, wear and removal")
	quit(0)


func _receipt_route() -> void:
	await _harvest("t1", "wood")
	var state: WorldState = scene.state
	var figure: Node3D = scene.merchant_view.figure
	scene.hud.trader.open(state.merchant, state.inventory, scene._kept_gear())
	scene._trade("sell", "wood")
	# A new task interrupts the walk to Nella. This second log changes
	# the same stack as the abandoned order, without any payment.
	await _harvest("t2", "wood")
	if state.inventory.marks != 0 or state.inventory.wood != 2 or figure.has_node("SpeechBubble"):
		_fail("unrelated harvest thanked as a sale")
		return
	scene.hud.trader.open(state.merchant, state.inventory, scene._kept_gear())
	await create_timer(0.3).timeout
	await _trade("sell", "wood", 1)
	var bubble := figure.get_node_or_null("SpeechBubble") as SpeechBubble
	if state.inventory.wood != 1 or bubble == null or not bubble.text in NpcLines.THANKS.nella:
		_fail("no thanks for the confirmed sale")
		return
	await create_timer(0.65).timeout
	if not is_instance_valid(bubble) or figure.get_node_or_null("SpeechBubble") != bubble:
		_fail("thanks repeated on the following tick")
		return
	scene.queue_free()
	await create_timer(0.3).timeout
	print("PASS canceled sale, unrelated gather, one confirmed thank you")
	quit(0)


func _open_window() -> void:
	scene._request_move(Vector2i(47, 8))
	await _wait_for(func(): return scene.state.local_player().x == 47 and scene.state.local_player().y == 8, "Market Street")
	scene.rig._yaw_goal = 156.0
	scene.rig._pitch_goal = 13.0
	scene.rig._dist_goal = 4.4
	await create_timer(1.8).timeout
	var point := Grid.tile_to_world(Vector2i(47, 11)) + Vector3(0, 1.1, -0.45)
	await _click(scene.rig.camera.unproject_position(point))
	await _wait_for(func(): return scene.hud.trader.visible and scene.hud.trader.merchant_id == "tamsin", "shop window")


func _tamsin_route() -> void:
	var state: WorldState = scene.state
	var trader = scene.hud.trader
	if state.region() != "larkcross" or state.quest("measure").status != "active" or state.inventory.plate != 1:
		_fail("tower goods")
		return
	await _open_window()
	await create_timer(0.45).timeout
	if trader.find_child("sell_plate", true, false) != null or trader.find_child("buy_reed_staff", true, false) != null:
		_fail("locked or cross-shop offers")
		return
	await _shot("town-sales")
	await _trade("sell", "board", 3)
	if state.local_player().x != 47 or state.local_player().y != 10 or state.inventory.board != 0 or state.xp.carpentry != 15:
		_fail("service tile or debit")
		return
	await _click(trader.find_child("Close", true, false).get_global_rect().get_center())
	scene._send_quest("complete", "measure")
	await _wait_for(func(): return state.quest("measure").status == "complete", "tower reward")
	var xp: Dictionary = state.xp.duplicate()
	await _open_window()
	await create_timer(0.5).timeout
	if trader.find_child("sell_bellwork", true, false) == null:
		_fail("missing extra offers")
		return
	await _shot("tower-orders")
	await _trade("sell", "plate", 8)
	await _click(trader.find_child("Close", true, false).get_global_rect().get_center())
	await create_timer(0.5).timeout
	await _shot("tamsin")
	scene.net._ws.close(1000, "Check market sale")
	await _wait_for(func(): return not state.has_state, "drop")
	await _wait_for(func(): return state.has_state, "return")
	if state.inventory.marks != 8 or state.inventory.plate != 0 or state.inventory.rivets != 1 or state.xp != xp:
		_fail("sale persistence")
		return
	scene.hud._run_button.button_pressed = true
	await _wait_for(func(): return state.local_player().running, "run home")
	scene._request_move(Vector2i(8, 6))
	scene.rig._yaw_goal = 0.0
	scene.rig._pitch_goal = 34.0
	scene.rig._dist_goal = 6.2
	await _wait_for(func(): return state.local_player().x == 8 and state.local_player().y == 6, "village")
	await create_timer(1.5).timeout
	await _click(scene.rig.camera.unproject_position(scene.merchant_view.aim_point()))
	await _wait_for(func(): return trader.visible and trader.merchant_id == "nella", "back at Nella")
	if trader.find_child("sell_plate", true, false) != null or trader.find_child("buy_rain_staff", true, false) == null:
		_fail("stale town offers")
		return
	scene.queue_free()
	await create_timer(0.35).timeout
	print("PASS Tamsin, workshop sales and return to Nella")
	quit(0)


func _rain_route() -> void:
	var hud: Hud = scene.hud
	var state: WorldState = scene.state
	await _wait_for(func(): return scene.characters.has("Milo"), "second player")
	if state.inventory.marks != 54 or state.inventory.rain_staff != 0 or state.xp.magic != 0:
		_fail("expected earned 54 marks")
		return
	scene._request_move(Vector2i(8, 6))
	scene.rig._yaw_goal = 0.0
	scene.rig._pitch_goal = 34.0
	await _wait_for(func(): return state.local_player().x == 8 and state.local_player().y == 6, "counter")
	await create_timer(1.5).timeout
	await _click(scene.rig.camera.unproject_position(scene.merchant_view.aim_point()))
	await _wait_for(func(): return hud.trader.visible, "Nella")
	var scroll: ScrollContainer = hud.trader.find_child("OfferScroll", true, false)
	var staff: Control = hud.trader.find_child("buy_rain_staff", true, false)
	if staff == null or staff.get_node("Trade").disabled:
		_fail("Rainchord unavailable")
		return
	scroll.ensure_control_visible(staff)
	await create_timer(0.4).timeout
	await _shot("rain-shop")
	await _trade("buy", "rain_staff", 0)
	if state.inventory.rain_staff != 1 or not staff.get_node("Trade").disabled:
		_fail("purchase or second debit")
		return
	await _click(hud.trader.find_child("Close", true, false).get_global_rect().get_center())
	await _click(hud._items_box.get_node("Item_rain_staff").get_global_rect().get_center())
	await _wait_for(func(): return state.local_player().gear.hand == "rain_staff", "Rainchord equip")
	await _return_to_square()
	await _click(hud.side_panel.tab("gear").get_global_rect().get_center())
	scene.rig._yaw_goal = -60.0
	scene.rig._pitch_goal = 11.0
	scene.rig._dist_goal = 3.9
	await create_timer(2.0).timeout
	await _shot("rain-staff")
	await _carry("rain_staff", "rain-walk")
	var combat = scene.combat
	scene.rig._yaw_goal = 52.0
	scene.rig._pitch_goal = 24.0
	scene.rig._dist_goal = 5.8
	combat.toggle(state)
	await create_timer(0.35).timeout
	await _click(combat.hunts.mire.get_global_rect().get_center())
	await _wait_for(func(): return state.monsters.mire.phase == "duel", "Mireback")
	var motion := InputEventMouseMotion.new()
	motion.position = hud.side_panel.tab("gear").get_global_rect().get_center()
	root.push_input(motion, true)
	var notes: Image
	var health := [26, 22, 13, 9, 5]
	for i in 6:
		await _wait_for(func(): return not combat.buttons.spark.disabled, "next Spark")
		var ready: bool = combat.buttons.spark.bonus == "+6"
		if ready != (i % 3 == 2) or state.monsters.mire.get("rain_notes", 0) != i % 3:
			_fail("third cast cue " + str(i))
			return
		if i == 2 and not prefix.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			notes = root.get_texture().get_image()
		await _click(combat.buttons.spark.get_global_rect().get_center())
		if i < 5:
			await _wait_for(func(): return state.monsters.mire.hp == health[i], "Spark damage " + str(i))
	await _wait_for(func(): return state.monsters.mire.phase == "rest", "sixth Spark")
	if state.xp.magic != 25 or state.inventory.peat != 1 or state.monsters.mire.get("rain_notes", 0) != 0:
		_fail("one victory reward")
		return
	await create_timer(0.85).timeout
	await _shot("rain-win")
	if notes != null:
		var path := prefix + "-rain-notes.png"
		if FileAccess.file_exists(path) or notes.save_png(path) != OK:
			_fail("fresh Rainchord frame required")
			return
	await _click(hud._gear_box.get_node("Weapon").get_global_rect().get_center())
	await _wait_for(func(): return state.inventory.rain_staff == 1 and state.local_player().gear.hand == "", "staff removal")
	await create_timer(0.6).timeout
	scene.queue_free()
	await create_timer(0.2).timeout
	print("PASS Rainchord purchase and six Sparks")
	quit(0)


## Fixed materials in a disposable test village, real buttons and server costs.
func _rare_route() -> void:
	var hud: Hud = scene.hud
	var state: WorldState = scene.state
	await _wait_for(func(): return scene.characters.has("Milo"), "second client")
	if state.gear_recipes.size() != 13 or state.inventory.star_opal != 1 or state.inventory.cloth != 4:
		_fail("missing rare test supplies")
		return
	var slots := {"moon_pendant": "amulet", "briar_boots": "boots", "pearl_gloves": "gloves", "star_cape": "cape"}
	await _open_patterns(hud)
	var panel: GearPanel = hud.gear_panel
	await _wait_for(func(): return panel.visible and panel.find_child("gear_star_cape", true, false) != null, "last recipe")
	if not panel.visible or not panel.find_child("gear_star_cape", true, false):
		return
	var scroll: ScrollContainer = panel.find_child("RecipeScroll", true, false)
	var last: Control = panel.find_child("gear_star_cape", true, false)
	scroll.ensure_control_visible(last)
	await create_timer(0.6).timeout
	await _shot("rare-patterns")
	for id: String in slots:
		var row: Control = panel.find_child("gear_" + id, true, false)
		scroll.ensure_control_visible(row)
		await create_timer(0.3).timeout
		var craft: Button = row.find_child("Craft", true, false)
		if craft.disabled or not scroll.get_global_rect().encloses(craft.get_global_rect()):
			_fail("clipped craft " + id)
			return
		await _click(craft.get_global_rect().get_center())
		await _wait_for(func(): return state.inventory.get(id) == 1, "craft " + id)
		if not craft.disabled:
			_fail("repeat enabled " + id)
			return
	for id: String in ["moon_glass", "heartwood", "night_pearl", "star_opal", "cloth", "rivets", "plate", "chitin"]:
		if state.inventory.get(id) != 0:
			_fail("wrong cost " + id)
			return
	if state.xp.engraving != 55 or state.xp.carpentry != 60 or state.xp.crafting != 130 or state.xp.weaving != 245:
		_fail("wrong rare craft XP")
		return
	await _click(panel.find_child("Close", true, false).get_global_rect().get_center())
	await _click(hud.side_panel.tab("bag").get_global_rect().get_center())
	var gear: GearView = scene.characters.Fern.get_node("Gear")
	for id: String in slots:
		var item: Control = hud._items_box.get_node("Item_" + id)
		hud._satchel_scroll.ensure_control_visible(item)
		await process_frame
		await _click(item.get_global_rect().get_center())
		await _wait_for(func(): return state.local_player().gear.get(slots[id]) == id and gear.pieces().has(id), "wear " + id)
	await process_frame
	await process_frame
	await _click(hud.side_panel.tab("gear").get_global_rect().get_center())
	await _return_to_square()
	await _shot("rare-front")
	scene.rig._yaw_goal = 154.0
	scene.rig._pitch_goal = 14.0
	scene.rig._dist_goal = 3.7
	await create_timer(2.0).timeout
	await _shot("rare-cape")
	scene.rig._yaw_goal = 52.0
	scene.rig._pitch_goal = 24.0
	scene.rig._dist_goal = 5.8
	var combat = scene.combat
	combat.toggle(state)
	await create_timer(0.4).timeout
	await _click(combat.hunts.mire.get_global_rect().get_center())
	await _wait_for(func(): return state.monsters.mire.phase == "duel" and state.monsters.mire.player_hp == 16, "extra starting health")
	await _wait_for(func(): return state.monsters.mire.player_hp == 12, "reduced first pulse")
	await _shot("rare-pulse")
	scene.net.send_stop()
	await _wait_for(func(): return state.monsters.mire.phase == "ready", "retreat")
	await create_timer(0.6).timeout
	scene.queue_free()
	await create_timer(0.25).timeout
	print("PASS four rare crafts, visible outfit and first pulse")
	quit(0)


func _mantle_route() -> void:
	var hud: Hud = scene.hud
	var state: WorldState = scene.state
	await _wait_for(func(): return scene.characters.has("Milo"), "mantle observer")
	if state.xp.weaving != 180 or state.inventory.chitin != 1 or state.inventory.bellwork != 1 or state.inventory.cloth != 8:
		_fail("expected earned mantle supplies")
		return
	await _open_patterns(hud)
	var panel: GearPanel = hud.gear_panel
	await _wait_for(func(): return panel.visible and panel.find_child("gear_chime_mantle", true, false) != null, "mantle pattern")
	var scroll: ScrollContainer = panel.find_child("RecipeScroll", true, false)
	var row: Control = panel.find_child("gear_chime_mantle", true, false)
	if row == null:
		return
	scroll.ensure_control_visible(row)
	await create_timer(0.6).timeout
	var button: Button = row.find_child("Craft", true, false)
	if button.disabled or not scroll.get_global_rect().encloses(button.get_global_rect()):
		_fail("mantle pattern clipped")
		return
	await _shot("mantle-pattern")
	await _click(button.get_global_rect().get_center(), 0.35)
	await _wait_for(func(): return state.inventory.get("chime_mantle") == 1, "craft mantle")
	if not button.disabled or state.xp.weaving != 240 or state.inventory.chitin != 0 or state.inventory.bellwork != 0 or state.inventory.cloth != 6:
		_fail("mantle price or repeat")
		return
	var xp := state.xp.duplicate()
	await _click(panel.find_child("Close", true, false).get_global_rect().get_center())
	await _click(hud.side_panel.tab("bag").get_global_rect().get_center())
	var item: Control = hud._items_box.get_node_or_null("Item_chime_mantle")
	if item == null or not item.tooltip_text.contains("Chime mantle"):
		_fail("mantle satchel item")
		return
	hud._satchel_scroll.ensure_control_visible(item)
	await process_frame
	await _click(item.get_global_rect().get_center())
	await _wait_for(func(): return state.local_player().gear.get("cape") == "chime_mantle", "wear mantle")
	await _return_to_square()
	var gear: GearView = scene.characters.Fern.get_node("Gear")
	if not gear.pieces().has("chime_mantle"):
		_fail("missing mantle on model")
		return
	await _click(hud.side_panel.tab("gear").get_global_rect().get_center())
	scene.rig._yaw_goal = -24.0
	scene.rig._pitch_goal = 13.0
	scene.rig._dist_goal = 3.8
	await create_timer(2.0).timeout
	await _shot("mantle")
	if not prefix.is_empty() and DisplayServer.get_name() != "headless":
		scene._set_quality("low", false)
		await create_timer(1.5).timeout
		await _shot("mantle-low")
		scene._set_quality("high", false)
	scene.rig._yaw_goal = 52.0
	scene.rig._pitch_goal = 24.0
	scene.rig._dist_goal = 5.8
	var combat = scene.combat
	combat.toggle(state)
	await create_timer(0.4).timeout
	await _click(combat.hunts.mire.get_global_rect().get_center())
	await _wait_for(func(): return state.monsters.mire.phase == "duel" and state.monsters.mire.player_hp < 12, "first pulse")
	var motion := InputEventMouseMotion.new()
	motion.position = hud.side_panel.tab("gear").get_global_rect().get_center()
	root.push_input(motion, true)
	var hp: int = state.monsters.mire.player_hp
	await _wait_for(func(): return state.monsters.mire.pulse_in == 2 and not combat.buttons.ward.disabled, "late ward")
	if not combat._timing.text.contains("Late ward mends 2") or not root.get_visible_rect().encloses(combat.get_global_rect()):
		_fail("missing late Ward cue")
		return
	# Take the frame while timing is live, encode it after the block.
	var cue: Image
	if not prefix.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		cue = root.get_texture().get_image()
	await _click(combat.buttons.ward.get_global_rect().get_center())
	await _wait_for(func(): return state.monsters.mire.player_hp == hp + 2, "mantle heal")
	await _shot("mend")
	if cue != null:
		var path := prefix + "-late-ward.png"
		if FileAccess.file_exists(path) or cue.save_png(path) != OK:
			_fail("new Ward capture path required")
			return
	scene.net.send_stop()
	await _wait_for(func(): return state.monsters.mire.phase == "ready", "mantle retreat")
	await _click(hud._gear_box.get_node("Cape").get_global_rect().get_center())
	await _wait_for(func(): return state.inventory.chime_mantle == 1 and state.local_player().gear.cape == "", "remove mantle")
	await create_timer(0.6).timeout
	if gear.pieces().has("chime_mantle") or state.xp != xp:
		_fail("retreat XP or retained mantle")
		return
	scene.queue_free()
	await create_timer(0.25).timeout
	print("PASS mantle craft, late Ward and return")
	quit(0)


func _ridge_route() -> void:
	var hud: Hud = scene.hud
	var state: WorldState = scene.state
	await _wait_for(func(): return scene.characters.has("Milo"), "observer")
	if state.gear_recipes.size() != 13 or state.quest("thread").status != "complete" or state.inventory.veil_scale != 1:
		_fail("expected the fifth story and thirteen patterns")
		return
	var panel: GearPanel = hud.gear_panel
	await _open_patterns(hud)
	await _wait_for(func(): return panel.visible and panel.find_child("gear_bracken_guard", true, false) != null, "ridge patterns")
	if not panel.visible or not panel.find_child("gear_bracken_guard", true, false):
		return
	await create_timer(0.5).timeout
	var scroll: ScrollContainer = panel.find_child("RecipeScroll", true, false)
	scroll.ensure_control_visible(panel.find_child("gear_bracken_guard", true, false))
	await process_frame
	await _shot("ridge-patterns")
	for id: String in ["dusk_circlet", "bracken_guard"]:
		var row: Control = panel.find_child("gear_" + id, true, false)
		scroll.ensure_control_visible(row)
		await process_frame
		var button: Button = row.find_child("Craft", true, false)
		if button.disabled or not scroll.get_global_rect().encloses(button.get_global_rect()):
			_fail("cannot reach " + id)
			return
		await _click(button.get_global_rect().get_center(), 0.35)
		await _wait_for(func(): return state.inventory.get(id, 0) == 1, "craft " + id)
		if not button.disabled:
			_fail("duplicate available")
			return
	await _click(panel.find_child("Close", true, false).get_global_rect().get_center())
	await _click(hud.side_panel.tab("bag").get_global_rect().get_center())
	for id: String in ["dusk_circlet", "bracken_guard"]:
		var item: Control = hud._items_box.get_node("Item_" + id)
		hud._satchel_scroll.ensure_control_visible(item)
		await process_frame
		await _click(item.get_global_rect().get_center())
		await _wait_for(func(): return state.inventory.get(id, -1) == 0, "wear " + id)
	await _return_to_square()
	var view: GearView = scene.characters.Fern.get_node("Gear")
	if not view.pieces().has("dusk_circlet") or not view.pieces().has("bracken_guard"):
		_fail("missing model")
		return
	if state.xp.carpentry != 135 or state.xp.engraving != 125 or state.inventory.plate != 3 or state.inventory.veil_scale != 0 or state.inventory.rowan != 0:
		_fail("costs or XP")
		return
	await _click(hud.side_panel.tab("gear").get_global_rect().get_center())
	scene.rig._yaw_goal = -29.0
	scene.rig._pitch_goal = 12.0
	scene.rig._dist_goal = 3.9
	await create_timer(2.4).timeout
	await _shot("ridge-gear")
	await _check_bonuses()
	for slot: String in ["Head", "Shield"]:
		await _click(hud._gear_box.get_node(slot).get_global_rect().get_center())
		await _wait_for(func(): return state.local_player().gear.get(slot.to_lower(), "?") == "", "remove " + slot)
	await create_timer(0.7).timeout
	if view.pieces().has("dusk_circlet") or view.pieces().has("bracken_guard") or state.inventory.dusk_circlet != 1 or state.inventory.bracken_guard != 1:
		_fail("gear not restored")
		return
	scene.queue_free()
	await create_timer(0.2).timeout
	print("PASS earned circlet and guard")
	quit(0)


func _check_bonuses() -> void:
	var state: WorldState = scene.state
	var combat = scene.combat
	var before: Dictionary = state.xp.duplicate()
	scene.rig._yaw_goal = 52.0
	scene.rig._dist_goal = 5.8
	scene.rig._pitch_goal = 24.0
	combat.toggle(state)
	await create_timer(0.35).timeout
	await _click(combat.hunts.mire.get_global_rect().get_center())
	await _wait_for(func(): return state.monsters.mire.phase == "duel" and not combat.buttons.ward.disabled, "ward window")
	await _click(combat.buttons.ward.get_global_rect().get_center())
	await _wait_for(func(): return state.monsters.mire.get("charged", false) and not combat.buttons.spark.disabled, "charged")
	await process_frame
	if not combat._timing.text.contains("Spark charged") or not combat._timing.text.contains("Guard ready") or not root.get_visible_rect().encloses(combat.get_global_rect()):
		_fail("missing or clipped gear timing cues")
		return
	await _shot("charged")
	await _click(combat.buttons.spark.get_global_rect().get_center())
	await _wait_for(func(): return state.monsters.mire.hp < 30, "spark landed")
	if state.monsters.mire.hp != 24 or state.monsters.mire.charged:
		_fail("expected six damage and charge spent")
		return
	await _wait_for(func(): return not state.monsters.mire.guard_ready, "guard spent")
	if state.monsters.mire.player_hp != 11:
		_fail("first unguarded pulse")
		return
	await _wait_for(func(): return state.monsters.mire.player_hp < 11, "second pulse")
	if state.monsters.mire.player_hp != 8:
		_fail("guard reused")
		return
	scene.net.send_stop()
	await _wait_for(func(): return state.monsters.mire.phase == "ready", "retreat")
	if state.xp != before or state.monsters.mire.charged or state.monsters.mire.guard_ready:
		_fail("retreat kept XP or held bonuses")


func _carry(item: String, tag: String) -> void:
	var fern: CharacterView = scene.characters.Fern
	# Face the crossing from the road, clear of the alder at (12,12).
	scene.rig._yaw_goal = 64.0
	scene.rig._pitch_goal = 13.0
	scene.rig._dist_goal = 4.1
	await create_timer(1.2).timeout
	var motion := InputEventMouseMotion.new()
	motion.position = scene.hud.side_panel.tab("gear").get_global_rect().get_center()
	root.push_input(motion, true)
	scene._request_move(Vector2i(14, 8))
	await _wait_for(func(): return fern.is_moving() and fern.tile.x >= 12, "walk east")
	await create_timer(0.12).timeout
	if not fern.is_moving() or fern.carry != item or not fern.get_node("Gear").pieces().has(item):
		_fail("carry pose " + item)
		return
	await _shot(tag)
	await _wait_for(func(): return fern.tile == Vector2i(14, 8) and not fern.is_moving(), "end of walk")


func _inspect_outfit() -> void:
	await _return_to_square()
	var worn: GearView = scene.characters.Fern.get_node("Gear")
	if worn.worn.size() != 7 or scene.state.xp.strength != 45 or scene.state.xp.defence != 25:
		_fail("earned save incomplete")
		return
	for id in ["tidebrand", "toll_amulet", "kiln_gloves"]:
		if not worn.pieces().has(id):
			_fail("missing " + id)
			return
	if worn.part_color("Coat") != Color("7c8a4a") or worn.part_color("Cape") != Color("2a5873") or worn.part_color("Hide") != Color("5a5236"):
		_fail("wrong fabric on equipped character")
		return
	await _click(scene.hud.side_panel.tab("gear").get_global_rect().get_center())
	await create_timer(0.7).timeout
	await _shot("outfit")
	scene.rig._yaw_goal = -135.0
	scene.rig._dist_goal = 3.6
	await create_timer(1.4).timeout
	await _shot("cape")
	await _return_to_square()
	await _carry("tidebrand", "tidebrand-walk")
	scene.queue_free()
	await create_timer(0.15).timeout
	print("PASS complete earned outfit")
	quit(0)
