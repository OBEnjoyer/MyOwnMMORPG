extends RefCounted
## Boots the real main scene against the local test fixture and checks that
## authoritative state becomes world objects, HUD values and click intents.

const MockServer := preload("res://tests/mock_ws_server.gd")
const VEIL := '{"id":"veil","name":"Veilfin","x":31,"y":4,"phase":"ready","hp":48,"max_hp":48,"player_hp":0,"player_max_hp":0,"pulse_in":0,"pulse_steps":10,"guard_steps":4,"rest_ms":0,"xp":45,"damage":7,"recovery":0,"common":"veil_scale","rare":"night_pearl","rare_one_in":1250,"requires":"lantern","locked":true,"rhythm":"swell"}'

var t


func _pump(server, frames: int, until: Callable = Callable()) -> bool:
	for i in frames:
		server.poll()
		await t.process_frame
		if until.is_valid() and until.call():
			return true
	return false


func test_main_scene_renders_state_and_sends_intents() -> void:
	var server = MockServer.new()
	t.eq(server.start(), OK, "fixture listens")
	t.root.size = Vector2i(1600, 900)   # the 900p layout under test
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	main.config = ClientConfig.from_args(PackedStringArray(["--name=Fern", "--url=ws://127.0.0.1:%d/ws" % server.port]))
	t.root.add_child(main)
	t.check(main.world.get_node_or_null("Terrain") != null, "terrain built")
	t.check(main.world.get_node_or_null("River") != null, "river built")
	t.check(await _pump(server, 400, func() -> bool: return server.received.size() >= 1), "hello sent by scene")

	var s := MockServer.state(3, "Fern", 10, 8)
	s.players.append({"name": "Oak", "x": 12, "y": 9, "action": "gather"})
	s.nodes = [
		{"id": "t1", "kind": "tree", "x": 7, "y": 7, "ready": true},
		{"id": "r1", "kind": "rock", "x": 12, "y": 6, "ready": false},
	]
	server.send_all(s)
	t.check(await _pump(server, 200, func() -> bool: return main.state.has_state), "state applied")
	await _pump(server, 5)
	t.eq(main.characters.size(), 2, "two villagers shown")
	t.check(main.characters["Fern"].is_local, "local player flagged")
	t.eq(main.node_views.size(), 2, "two nodes shown")
	t.check(not main.node_views["r1"].ready_state, "depleted rock shown as rubble")
	t.check(main.rig.target == main.characters["Fern"], "camera follows local player")

	# Clicking a tile, a ready tree and a regrowing rock.
	main._request_move(Vector2i(9, 9))
	main._request_gather(main.node_views["t1"])
	main._request_gather(main.node_views["r1"])
	main._request_move(Vector2i(15, 3))
	await _pump(server, 200, func() -> bool: return server.raw.size() >= 3)
	await _pump(server, 10)
	t.eq(Array(server.raw.slice(1)), ['{"type":"move","x":9,"y":9}','{"type":"gather","id":"t1"}'], "only valid intents reach the server")

	# A harvest arrives: wood +1 and xp +10 update the HUD counters.
	var s2 := MockServer.state(4, "Fern", 8, 7, 1)
	s2.nodes = [{"id": "t1", "kind": "tree", "x": 7, "y": 7, "ready": false}]
	server.send_all(s2)
	await _pump(server, 200, func() -> bool: return main.state.tick == 4)
	t.eq(main.state.inventory.get("wood"), 1, "inventory updated")
	t.eq((main.hud._counts["wood"] as Label).text, "1", "HUD wood count")
	t.eq(main.hud.skills_panel.row_text("woodcutting"), "|10 xp", "HUD xp from flat map when no skill details")
	t.check(not main.characters.has("Oak"), "departed peer removed")
	t.check(not main.node_views.has("r1"), "missing node removed")

	# Journal: Accept on an available quest sends exactly one accept intent;
	# a completed quest offers no button at all.
	var s3 := MockServer.state(5, "Fern", 8, 7, 1)
	s3["quests"] = [
		{"id": "frame", "title": "A Frame for the Bell", "description": "d", "status": "available", "objectives": [], "rewards": {"crafting": 20}, "requires": ""},
		{"id": "old", "title": "Old", "description": "", "status": "complete", "objectives": [], "rewards": {}, "requires": ""},
	]
	s3["skills"] = [{"id": "crafting", "name": "Crafting", "xp": 0, "level": 1, "floor": 0, "next": 20, "perk": ""}]
	s3["activities"] = [{"id": "pool", "name": "Silverfin pool", "x": 15, "y": 10, "skill": "fishing", "ready": true}]
	server.send_all(s3)
	await _pump(server, 200, func() -> bool: return main.state.tick == 5)
	await _pump(server, 3)
	t.eq(main.activity_views.size(), 1, "activity spot shown")
	t.eq(main.hud.skills_panel.row_text("crafting"), "Lv 1|0 xp", "skills panel row")
	main.hud.toggle_journal()
	main.hud.journal.select("frame")
	main.hud.set_quests(main.state.quests, main.state.skills)
	await _pump(server, 2)
	var btn: Button = main.hud.journal.action_button()
	t.check(btn != null and not btn.disabled, "accept button enabled")
	# Hold a real mouse press on the button across two unchanged server ticks:
	# the button must survive (no rebuild) and the release must still click it.
	var renders: int = main.hud.journal.render_count
	var centre: Vector2 = btn.get_global_rect().get_center()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = centre
	press.global_position = centre
	main.get_viewport().push_input(press)
	for tick in [6, 7]:
		var same: Dictionary = s3.duplicate(true)
		same.tick = tick
		server.send_all(same)
		await _pump(server, 100, func() -> bool: return main.state.tick == tick)
	t.check(is_instance_valid(btn) and main.hud.journal.action_button() == btn, "button instance kept across ticks")
	t.eq(main.hud.journal.render_count, renders, "no journal rebuild for unchanged data")
	var release := press.duplicate()
	release.pressed = false
	var sent_before: int = server.raw.size()
	main.get_viewport().push_input(release)
	await _pump(server, 100, func() -> bool: return server.raw.size() > sent_before)
	t.eq(server.raw[-1] if server.raw.size() > sent_before else "", '{"type":"accept","id":"frame"}', "held press + release sends accept")
	await _pump(server, 3)
	var again: Button = main.hud.journal.action_button()
	t.check(again != null and again.disabled, "button disabled while waiting for the server")
	var sent_after: int = server.raw.size()
	if again != null:
		again.pressed.emit()
	await _pump(server, 5)
	t.eq(server.raw.size(), sent_after, "no duplicate accept while pending")
	# Satchel and skills stay inside a 900px window with more than six skills.
	var many: Dictionary = s3.duplicate(true)
	many.tick = 8
	many.skills = []
	var combat := ["attack", "strength", "defence", "magic"]
	for i in 19:
		var sid: String = combat[i] if i < combat.size() else "skill%d" % i
		many.skills.append({"id": sid, "name": sid.capitalize(), "xp": i, "level": 1, "floor": 0, "next": 20, "perk": ""})
	many.inventory = {"wood": 1, "ore": 1, "fish": 1, "herbs": 1, "inlay": 1, "badge": 1}
	server.send_all(many)
	await _pump(server, 100, func() -> bool: return main.state.tick == 8)
	await _pump(server, 3)
	main.hud._show_pack_tab("Skills")   # one side panel page at a time
	main.hud._fit_satchel()
	await _pump(server, 2)
	var col: Control = main.hud._root.get_node("RightColumn")
	t.check(col.get_combined_minimum_size().y <= 900.0, "right column fits 900px (%.0f)" % col.get_combined_minimum_size().y)
	var skills_box: Control = main.hud._root.find_child("SkillsScroll", true, false)
	var first_skill: Control = main.hud.skills_panel.get_child(0)
	t.check(skills_box.get_global_rect().end.y <= 900.0, "skills area ends on screen")
	t.check(first_skill.get_global_rect().position.y < 900.0 - 30.0, "first skill row visible at 900p")
	t.eq(main.hud._items_box.get_child_count(), 6, "satchel shows held items only")
	t.eq(main.hud.skills_panel.get_child_count(), 19, "19 skill cells")
	t.eq(SkillsPanel.glyph_for("defence"), "defence", "combat skills have their own icons")
	var last_skill: Control = main.hud.skills_panel.get_child(18)
	main.hud._skills_scroll.ensure_control_visible(last_skill)
	await _pump(server, 2)
	t.check(last_skill.get_global_rect().end.y <= skills_box.get_global_rect().end.y + 1.0, "last skill reachable by scrolling")
	main.hud.journal.select("old")
	main.hud.set_quests(main.state.quests, main.state.skills)
	await _pump(server, 2)
	t.check(main.hud.journal.action_button() == null, "completed quest has no action button")
	main._request_activity(main.activity_views["pool"])
	await _pump(server, 100, func() -> bool: return server.raw[-1].contains("fish"))
	t.eq(server.raw[-1], '{"type":"fish","id":"pool"}', "fish intent sent")

	# Timed activity progress and stale count rows.
	var hud: Hud = main.hud
	hud.set_gather_progress({"id": "t1", "skill": "woodcutting", "elapsed": 3, "steps": 8})
	var bar_row: Control = hud._root.find_child("GatherProgress", true, false)
	t.check(bar_row.visible, "gather progress shown")
	t.eq(hud._gather_bar.max_value, 8.0, "progress uses personal steps")
	t.check(hud.gather_progress() >= 3.0 / 8.0 and hud.gather_progress() <= 4.0 / 8.0, "progress between ticks")
	hud.set_gather_progress({})
	t.check(not bar_row.visible, "gather progress cleared")
	var old_wood: Label = hud._counts["wood"]
	hud.set_counts({"wood": 2, "willow": 1}, {})
	t.check(hud._counts["wood"] != old_wood and not hud._counts.values().has(old_wood), "rebuilt rows drop stale labels")
	t.eq((hud._counts["willow"] as Label).text, "1", "willow row")

	# Gear slots and the run toggle.
	hud.set_equipment({"trinket": "badge"})
	var trinket: Control = hud._gear_box.get_node("Trinket")
	t.check((trinket.find_child("Icon", true, false) as Glyph).visible, "equipped badge shows an icon")
	t.eq((trinket.find_child("Caption", true, false) as Label).text, "Bellmaker badge", "equipped badge caption")
	hud.set_equipment({})
	t.check(not (trinket.find_child("Icon", true, false) as Glyph).visible, "cleared slot hides the icon")
	t.eq((trinket.find_child("Caption", true, false) as Label).text, "Trinket", "cleared slot caption")
	var toggles: Array = []
	hud.run_toggled.connect(func(on: bool) -> void: toggles.append(on))
	hud._run_button.button_pressed = true
	t.eq(toggles, [true], "run toggle emits once")
	hud.set_running(false)
	t.check(not hud.is_running() and toggles.size() == 1, "set_running reflects state silently")
	t.eq(hud.world_clock(), "", "no clock before server time")
	hud.set_world({"name": "Bellwater 1", "minute": 1265.5, "weather": "clear"})
	t.eq(hud.world_clock(), "21:05", "clock follows server minute")
	var sky_glyph: Glyph = hud.find_child("SkyInfo", true, false).get_child(0)
	t.eq(sky_glyph.kind, "moon", "clear night shows the moon")
	t.eq((hud.find_child("WorldName", true, false) as Label).text, "Bellwater 1", "world name from server")
	hud.set_world({"minute": 600, "weather": "rain"})
	t.eq(sky_glyph.kind, "rain", "rain glyph in rain")
	hud.set_world({})
	t.eq(hud.world_clock(), "", "empty world hides the clock")
	t.check(WorldBuilder.map_texture != null and WorldBuilder.map_bounds.size.x > 0.0, "minimap terrain painted")

	# Shared sky, friends and chat (DEV-021) bound through main.
	var sw := MockServer.state(50, "Fern", 10, 8)
	sw.players.append({"name": "Wren", "x": 11, "y": 8, "action": "idle"})
	sw.world = {"id": "bellwater_1", "name": "Bellwater 1", "day": 2, "minute": 1290.0, "day_seconds": 1440, "weather": "mist", "weather_until_tick": 400}
	sw.friends = ["Wren"]
	server.send_all(sw)
	await _pump(server, 200, func() -> bool: return main.state.tick == 50)
	await _pump(server, 3)
	var atmo: Atmosphere = main.world.atmosphere
	t.check(atmo.has_server_time and atmo.weather == "mist" and atmo.minute >= 1290.0 and atmo.minute < 1292.0, "server clock and weather drive the sky")
	t.eq(main.hud.world_clock(), "21:30", "HUD clock from state.world")
	t.check(main.hud.chat.friends.has("Wren") and main.hud.chat.online.has("Wren"), "friends list and online state reach the HUD")
	var tag: Label3D = main._name_label(main.characters["Wren"])
	t.eq(tag.modulate, Minimap.FRIEND, "friend name is green in the scene")
	var before: int = server.raw.size()
	main.hud.chat._input.text = "Evening, Wren"
	main.hud.chat.send()
	main.hud.friend_remove_requested.emit("Wren")
	await _pump(server, 200, func() -> bool: return server.raw.size() >= before + 2)
	t.eq(Array(server.raw.slice(before)), ['{"type":"chat","channel":"local","text":"Evening, Wren"}', '{"type":"friend_remove","name":"Wren"}'], "chat and friend intents sent")
	server.send_all({"type": "chat", "channel": "local", "from": "Wren", "text": "Good evening!", "tick": 51})
	await _pump(server, 100, func() -> bool: return main.characters["Wren"].get_node_or_null("SpeechBubble") != null)
	t.check(main.characters["Wren"].get_node_or_null("SpeechBubble") != null, "local chat shows a speech bubble")
	t.eq(main.hud.chat._lines["local"].size(), 1, "received line in local chat")
	# DEV-022 event offer: shown once, dismissed once, cleared when withdrawn.
	var se := MockServer.state(52, "Fern", 10, 8)
	se.players.append({"name": "Wren", "x": 11, "y": 8, "action": "idle"})
	se.friends = []
	se.event = {"id": "fair1", "title": "Harvest fair", "text": "Raise the stalls.", "reward": "Random prize"}
	server.send_all(se)
	await _pump(server, 200, func() -> bool: return main.state.tick == 52)
	await _pump(server, 3)
	t.check(main.hud.event_card.visible and main.hud.event_card.event_id == "fair1", "event offer shown")
	var event_mark: int = server.raw.size()
	main.hud.event_card.dismiss()
	await _pump(server, 200, func() -> bool: return server.raw.size() > event_mark)
	t.eq(server.raw[-1], '{"type":"event_dismiss","id":"fair1"}', "dismiss sent with the offer id")
	se.tick = 53
	server.send_all(se)
	await _pump(server, 200, func() -> bool: return main.state.tick == 53)
	await _pump(server, 3)
	t.check(not main.hud.event_card.visible, "a dismissed offer does not pop up again")
	se.tick = 54
	se.erase("event")
	server.send_all(se)
	await _pump(server, 200, func() -> bool: return main.state.tick == 54)
	t.check(main.state.event.is_empty() and not main.hud.event_card.visible, "withdrawn offer cleared")
	# Trader and gear (DEV-022/015 proposal).
	se.tick = 55
	se.merchant = {"id": "nella", "name": "Nella Vey", "x": 8, "y": 4, "offers": [{"id": "reed_staff", "name": "Reedglass staff", "side": "buy", "price": 12}]}
	se.inventory = {"marks": 20}
	se.players[0]["gear"] = {"hand": "reed_staff", "trinket": ""}
	server.send_all(se)
	await _pump(server, 200, func() -> bool: return main.state.tick == 55)
	await _pump(server, 3)
	t.check(main.merchant_view != null and main.merchant_view.tile == Vector2i(8, 4), "trader stands on the server tile")
	t.check(main.state.blocked_tiles().has(Vector2i(8, 4)), "trader tile is solid for previews")
	t.eq((main.hud._gear_box.get_node("Weapon").find_child("Caption", true, false) as Label).text, "Reedglass staff", "worn staff from players[].gear")
	main.hud.trader.open(main.state.merchant, main.state.inventory)
	var trade_mark: int = server.raw.size()
	(main.hud.trader.find_child("buy_reed_staff", true, false).get_node("Trade") as Button).pressed.emit()
	await _pump(server, 200, func() -> bool: return server.raw.size() > trade_mark)
	t.eq(server.raw[-1], '{"type":"buy","id":"reed_staff"}', "buy intent sent")
	t.check(main.sfx.played.has("coin") or not main.sfx.enabled, "earning marks rings a coin")
	var sound_button: Button = main.hud._root.find_child("Sound", true, false)
	t.eq(sound_button.text, "Sound: On" if main.sfx.enabled else "Sound: Off", "HUD shows the sound setting")
	main.hud.trader.hide()
	# A rejected event answer (full stack) re-offers the card while it stands.
	se.tick = 56
	se.event = {"id": "gift2", "title": "A gift", "text": "Take it.", "reward": "Heartwood"}
	server.send_all(se)
	await _pump(server, 200, func() -> bool: return main.state.tick == 56)
	await _pump(server, 3)
	t.check(main.hud.event_card.visible and main.hud.event_card.event_id == "gift2", "second offer shown")
	var accept_mark: int = server.raw.size()
	main.hud.event_card.accept()
	await _pump(server, 200, func() -> bool: return server.raw.size() > accept_mark)
	t.eq(server.raw[-1], '{"type":"event_accept","id":"gift2"}', "accept sent with the offer id")
	t.check(not main.hud.event_card.visible, "card hides while the answer is pending")
	server.send_all({"type": "error", "code": "invalid", "message": "Make room for the gift or dismiss the event."})
	await _pump(server, 200, func() -> bool: return main._event_pending == "")
	se.tick = 57
	server.send_all(se)
	await _pump(server, 200, func() -> bool: return main.state.tick == 57)
	await _pump(server, 3)
	t.check(main.hud.event_card.visible and main.hud.event_card.event_id == "gift2", "rejected answer re-offers the standing card")
	main.hud.event_card.dismiss()
	# The workshop panel folds the chat away and gives it back on close.
	main.hud.chat.set_collapsed(false)
	main.workshop.show()
	main.workshop.toggle()
	await _pump(server, 3)
	t.check(main.workshop.panel.visible and main.hud.chat.is_collapsed(), "opening the workshop folds the chat")
	t.check(not main.workshop.panel.get_global_rect().intersects(main.hud.chat.get_global_rect()), "workshop and chat do not overlap")
	main.hud.chat.set_collapsed(false)
	await _pump(server, 3)
	t.check(not main.workshop.panel.visible, "opening the chat closes the workshop")
	main.workshop.toggle()
	await _pump(server, 3)
	main.workshop.close()
	await _pump(server, 3)
	t.check(not main.hud.chat.is_collapsed(), "closing the workshop restores the chat")
	# DEV-015 gear v1: recipes, the crafting bench, worn slots.
	se.tick = 58
	se.erase("event")
	se.gear_recipes = GEAR_RECIPES
	se.inventory = {"marks": 20, "inlay": 1}
	se.players[0]["gear"] = {"hand": "tidebrand", "trinket": "", "body": "reed_coat", "amulet": "", "boots": "", "gloves": "", "cape": "wake_cape"}
	server.send_all(se)
	await _pump(server, 200, func() -> bool: return main.state.tick == 58)
	await _pump(server, 3)
	t.eq(main.state.gear_recipes.size(), 6, "gear recipes reach the client")
	t.eq((main.hud._gear_box.get_node("Body").find_child("Caption", true, false) as Label).text, "Reed coat", "worn coat in the body slot")
	t.check(main.hud._gear_box.get_node("Cape").tooltip_text.contains("+1 ward tick"), "cape slot explains its effect")
	var fern_gear: GearView = main.characters["Fern"].get_node("Gear")
	t.check(fern_gear.pieces().has("tidebrand") and fern_gear.part_color("Cape") == Color("2a5873"), "worn gear shows on the avatar")
	t.check((main.characters["Wren"].get_node("Gear") as GearView).pieces().is_empty(), "other villagers wear only their own gear")
	var own_tag: Label3D = main._name_label(main.characters["Fern"])
	var keep_pitch: float = main.rig.pitch
	main.rig.pitch = -20.0
	main._sky_view_tag()
	t.check(not own_tag.visible, "own name hidden while looking up at the sky")
	main.rig.pitch = 40.0
	main._sky_view_tag()
	t.check(own_tag.visible and main._name_label(main.characters["Wren"]).visible, "names return when the view tilts down")
	main.rig.pitch = keep_pitch
	var key := InputEventKey.new()
	key.keycode = KEY_G
	key.pressed = true
	main._unhandled_input(key)
	t.check(main.hud.gear_panel.visible, "G opens gear crafting")
	var amulet_row: Node = main.hud.gear_panel.find_child("gear_toll_amulet", true, false)
	var craft_mark: int = server.raw.size()
	(amulet_row.find_child("Craft", true, false) as Button).pressed.emit()
	await _pump(server, 200, func() -> bool: return server.raw.size() > craft_mark)
	t.eq(server.raw[-1], '{"type":"craft","id":"toll_amulet"}', "craft intent sent for the gear recipe")
	t.check((main.hud.gear_panel.find_child("gear_wake_cape", true, false).find_child("Craft", true, false) as Button).disabled, "a worn cape cannot be crafted twice")
	main.hud.gear_panel.hide()

	main.queue_free()
	await t.process_frame
	server.stop()


func test_social_ui() -> void:
	var hud := Hud.new()
	t.root.add_child(hud)
	await t.process_frame
	await t.process_frame
	var chat := hud.chat
	var sent: Array = []
	hud.chat_sent.connect(func(ch: String, text: String) -> void: sent.append([ch, text]))
	chat._input.text = "  hello [b]there[/b]\u0007  "
	t.check(chat.send(), "send accepted")
	t.eq(sent, [["local", "hello [b]there[/b]"]], "local message sent trimmed, control chars stripped, markup kept as text")
	chat._input.text = "again"
	t.check(not chat.send() and sent.size() == 1, "send cooldown blocks spam")
	chat._cooldown = 0.0
	chat._input.text = "x".repeat(300)
	chat.send()
	t.eq((sent[-1][1] as String).length(), ChatPanel.MAX_LEN, "long message clipped")
	hud.add_chat("local", "Wren", "Morning!")
	hud.add_chat("global", "Ash", "Fair at the square")
	t.eq(chat._list.get_child_count(), 1, "local tab shows local lines only")
	t.eq(chat.unread("global"), 1, "world message counted unread")
	t.check((chat._tabs["global"] as Button).text.contains("(1)"), "world tab shows the unread badge")
	chat.show_tab("global")
	t.eq(chat.unread("global"), 0, "opening the tab clears unread")
	t.eq(chat._list.get_child_count(), 1, "world tab shows the world line")
	hud.set_friends(["Wren"], ["Wren"])
	chat.show_tab("local")
	var who: Label = chat._list.get_child(0).get_child(0)
	t.eq(who.get_theme_color("font_color"), ChatPanel.FRIEND, "friend name is green in chat")
	t.check(hud.minimap.friends.has("Wren"), "friend list also feeds the minimap")
	var chat_h := chat.get_combined_minimum_size().y
	chat.set_collapsed(true)
	await t.process_frame
	t.check(chat.is_collapsed() and chat.get_combined_minimum_size().y < chat_h * 0.5, "chat collapses to its header")
	hud.add_chat("local", "Wren", "Still there?")
	t.eq(chat.unread("local"), 1, "collapsed chat counts unread")
	chat.set_collapsed(false)
	t.eq(chat.unread("local"), 0, "reopening shows the backlog")
	var adds: Array = []
	var removes: Array = []
	hud.friend_add_requested.connect(func(n: String) -> void: adds.append(n))
	hud.friend_remove_requested.connect(func(n: String) -> void: removes.append(n))
	chat._friend_input.text = "9bad"
	t.check(not chat.request_add() and adds.is_empty(), "invalid friend name refused")
	chat._friend_input.text = "Wren"
	t.check(not chat.request_add(), "existing friend not re-added")
	chat._friend_input.text = "Ash"
	t.check(chat.request_add() and adds == ["Ash"], "add request emitted")
	var row := chat._friend_list.get_node("Friend_Wren")
	(row.get_node("Remove") as Button).pressed.emit()
	t.eq(removes, ["Wren"], "remove request emitted")
	t.check(not hud.is_typing(), "not typing by default")
	chat.focus_input()
	t.check(hud.is_typing(), "focused chat reports typing so movement keys pause")
	t.root.get_viewport().gui_release_focus()
	var accepted: Array = []
	var dismissed: Array = []
	hud.event_accepted.connect(func(id: String) -> void: accepted.append(id))
	hud.event_dismissed.connect(func(id: String) -> void: dismissed.append(id))
	hud.show_event({"id": "fair1", "title": "Harvest fair", "text": "Help raise the stalls.", "reward": "Random server prize"})
	t.check(hud.event_card.visible, "event card shown")
	hud.event_card.dismiss()
	t.check(not hud.event_card.visible and dismissed == ["fair1"] and accepted.is_empty(), "dismiss hides the card and declines")
	hud.show_event({"id": "fair2", "title": "Ferry race"})
	hud.event_card.accept()
	t.eq(accepted, ["fair2"], "take part emits accept")
	hud.show_event({})
	t.check(not hud.event_card.visible, "empty event hides the card")
	var speaker := Node3D.new()
	t.root.add_child(speaker)
	SpeechBubble.say(speaker, "First")
	var b := SpeechBubble.say(speaker, "Hello\nthere " + "y".repeat(200))
	t.eq(speaker.get_child_count(), 1, "a new line replaces the speaker's bubble")
	t.check(b.text.length() <= SpeechBubble.MAX_SHOWN and not b.text.contains("\n"), "bubble text cleaned and clipped")
	t.check(SpeechBubble.hold_for(5) < SpeechBubble.hold_for(60), "longer lines stay longer")
	speaker.free()
	hud.free()


func test_hud_panels_do_not_overlap() -> void:
	for res: Vector2i in [Vector2i(1280, 720), Vector2i(1280, 1024), Vector2i(1600, 900), Vector2i(2560, 1080)]:
		t.root.size = res
		var hud := Hud.new()
		t.root.add_child(hud)
		for i in 4:
			await t.process_frame
		hud.log_event("A line in the log")
		await t.process_frame
		var panels := {"identity": hud._root.get_node("Identity"), "right": hud._root.get_node("RightColumn"),
			"action": hud._root.get_node("ActionBar"), "chat": hud.chat}
		var names := panels.keys()
		for i in names.size():
			for j in range(i + 1, names.size()):
				var a: Rect2 = (panels[names[i]] as Control).get_global_rect()
				var b: Rect2 = (panels[names[j]] as Control).get_global_rect()
				t.check(not a.intersects(b), "%s and %s apart at %s (%s / %s)" % [names[i], names[j], res, a, b])
		var screen := Rect2(Vector2.ZERO, hud._root.size)   # canvas_items stretch: UI units, not pixels
		t.check(screen.encloses(hud.chat.get_global_rect()), "chat on screen at %s (%s)" % [res, hud.chat.get_global_rect()])
		hud.free()
	t.root.size = Vector2i(1600, 900)


func test_guide_pages_fit_and_title_music_stops() -> void:
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	t.root.add_child(host)
	var intro: PanelContainer = load("res://scripts/ui/introduction.gd").new()
	host.add_child(intro)
	await t.process_frame
	intro.replay()
	var tallest := 0.0
	var pages: int = intro.PAGES.size()
	t.check(pages >= 7, "the guide covers the trader and gear")
	for p in pages:
		await t.process_frame
		await t.process_frame
		t.check(intro.size.y <= intro.get_combined_minimum_size().y + 1.0, "guide page %d sized to its text (%.0f)" % [p + 1, intro.size.y])
		tallest = maxf(tallest, intro.size.y)
		intro._advance()
	t.check(tallest < 260.0, "guide never grows tall (%.0f)" % tallest)
	var title: Control = load("res://scripts/ui/welcome.gd").new()
	host.add_child(title)
	await t.process_frame
	var music: AudioStreamPlayer = title.music
	host.remove_child(title)
	t.check(music.stream == null and not music.playing, "leaving the title stops and releases its music")
	title.free()
	host.free()


const GEAR_RECIPES := [
	{"id": "reed_coat", "name": "Reed coat", "slot": "body", "inputs": {"cloth": 1, "flax": 1}, "skill": "weaving", "level": 2, "xp": 18, "effect": "-1 pulse damage", "x": 10, "y": 6, "steps": 12},
	{"id": "tidebrand", "name": "Tidebrand", "slot": "hand", "inputs": {"ore": 2}, "skill": "smithing", "level": 3, "xp": 30, "effect": "+2 Power", "x": 10, "y": 6, "steps": 16},
	{"id": "toll_amulet", "name": "Toll amulet", "slot": "amulet", "inputs": {"inlay": 1}, "skill": "engraving", "level": 1, "xp": 12, "effect": "+1 Spark", "x": 10, "y": 6, "steps": 10},
	{"id": "fen_boots", "name": "Fen boots", "slot": "boots", "inputs": {"cloth": 2}, "skill": "weaving", "level": 3, "xp": 20, "effect": "+2 max HP", "x": 10, "y": 6, "steps": 12},
	{"id": "kiln_gloves", "name": "Kiln gloves", "slot": "gloves", "inputs": {"cloth": 1, "ore": 1}, "skill": "smithing", "level": 2, "xp": 16, "effect": "+1 Quick", "x": 10, "y": 6, "steps": 12},
	{"id": "wake_cape", "name": "Wake cape", "slot": "cape", "inputs": {"cloth": 3}, "skill": "weaving", "level": 4, "xp": 26, "effect": "+1 ward tick", "x": 10, "y": 6, "steps": 14}]


func test_gear_crafting_panel_and_slots() -> void:
	var hud := Hud.new()
	t.root.add_child(hud)
	await t.process_frame
	var crafts: Array = []
	var wears: Array = []
	hud.gear_craft_requested.connect(func(id: String) -> void: crafts.append(id))
	hud.equip_requested.connect(func(id: String) -> void: wears.append(["equip", id]))
	hud.unequip_requested.connect(func(id: String) -> void: wears.append(["unequip", id]))
	var panel := hud.gear_panel
	hud._show_pack_tab("Gear")
	var opener: Button = hud._root.find_child("CraftGearButton", true, false)
	t.check(opener.visible, "the Gear tab offers gear crafting")
	opener.pressed.emit()
	t.check(panel.visible, "gear crafting opens from the Gear tab")
	panel.refresh(GEAR_RECIPES, {"cloth": 1}, {"weaving": 1}, [])
	await t.process_frame
	var rows: Node = panel.find_child("Recipes", true, false)
	t.eq(rows.get_child_count(), 6, "one row per recipe")
	var coat: Node = rows.get_node("gear_reed_coat")
	var craft: Button = coat.find_child("Craft", true, false)
	t.check(craft.disabled and (coat.find_child("Status", true, false) as Label).text == "Needs Weaving level 2 (you have 1)", "tier requirement explained before starting")
	t.check((coat.find_child("Materials", true, false) as Label).text.contains("1 Flax (have 0)"), "materials list what you hold")
	t.check((coat.find_child("Needs", true, false) as Label).text.contains("3.00 s") and (coat.find_child("Effect", true, false) as Label).text == "-1 pulse damage", "time, XP and effect shown")
	var built: int = panel.builds
	panel.refresh(GEAR_RECIPES, {"cloth": 1}, {"weaving": 2}, [])
	t.check(coat.find_child("Craft", true, false) == craft and panel.builds == built, "snapshots update rows in place")
	t.eq((coat.find_child("Status", true, false) as Label).text, "Missing 1 Flax", "missing materials named")
	panel.refresh(GEAR_RECIPES, {"cloth": 1, "flax": 1}, {"weaving": 2}, [])
	t.check(not craft.disabled, "level and materials enable the craft")
	craft.pressed.emit()
	t.eq(crafts, ["reed_coat"], "craft request carries the recipe id")
	panel.refresh(GEAR_RECIPES, {"cloth": 1, "flax": 1}, {"weaving": 2}, ["reed_coat"])
	t.check(craft.disabled and (coat.find_child("Status", true, false) as Label).text.contains("already have"), "one copy of each piece")
	var screen := Rect2(Vector2.ZERO, hud._root.size)
	t.check(screen.encloses(panel.get_global_rect()), "six recipes fit on screen (%s)" % panel.get_global_rect())
	hud.trader.open({"id": "nella", "name": "Nella", "x": 8, "y": 4, "offers": []}, {})
	t.check(not panel.visible, "opening the trader closes the gear bench")
	hud.trader.hide()
	# Slots, icons and hover descriptions.
	hud.set_gear_catalog(GEAR_RECIPES)
	hud.set_counts({"reed_coat": 1, "wake_cape": 1}, {})
	var sat: Control = hud._items_box.get_node("Item_reed_coat")
	t.check(sat.tooltip_text.contains("-1 pulse damage") and sat.tooltip_text.contains("Click to equip"), "satchel tooltip describes the effect")
	_click(sat)
	hud.set_equipment({"weapon": "tidebrand", "body": "reed_coat", "boots": "fen_boots", "cape": "wake_cape", "gloves": "kiln_gloves", "amulet": "toll_amulet"})
	for pair: Array in [["Weapon", "blade"], ["Body", "coat"], ["Boots", "boots"], ["Cape", "cape"], ["Gloves", "gloves"], ["Amulet", "amulet"]]:
		var cell: Control = hud._gear_box.get_node(pair[0])
		var icon: Glyph = cell.find_child("Icon", true, false)
		t.check(icon.visible and icon.kind == pair[1], "%s slot shows the %s icon" % [pair[0], pair[1]])
	var body: Control = hud._gear_box.get_node("Body")
	t.check(body.tooltip_text.contains("Reed coat") and body.tooltip_text.contains("-1 pulse damage"), "worn slot tooltip describes the effect")
	_click(body)
	t.eq(wears, [["equip", "reed_coat"], ["unequip", "reed_coat"]], "satchel click equips, slot click removes")
	hud.free()


func test_chime_mantle_on_the_bench() -> void:
	var hud := Hud.new()
	t.root.add_child(hud)
	await t.process_frame
	var mantle := {"id": "chime_mantle", "name": "Chime mantle", "slot": "cape", "inputs": {"chitin": 1, "bellwork": 1, "cloth": 2}, "skill": "weaving", "level": 4, "xp": 60, "effect": "Ward in the final 2 ticks to recover 2 health.", "x": 10, "y": 6, "steps": 14}
	var recipes: Array = GEAR_RECIPES + [mantle]
	var panel := hud.gear_panel
	hud._show_pack_tab("Gear")
	(hud._root.find_child("CraftGearButton", true, false) as Button).pressed.emit()
	panel.refresh(recipes, {"chitin": 1, "bellwork": 1, "cloth": 2}, {"weaving": 3}, ["wake_cape"])
	await t.process_frame
	var row: Node = panel.find_child("Recipes", true, false).get_node("gear_chime_mantle")
	var craft: Button = row.find_child("Craft", true, false)
	t.check(craft.disabled and (row.find_child("Status", true, false) as Label).text == "Needs Weaving level 4 (you have 3)", "the tier is explained before starting")
	var mats := (row.find_child("Materials", true, false) as Label).text
	t.check(mats.contains("Bellglass chitin") and mats.contains("Restored bell fitting") and mats.contains("Sailcloth"), "materials are named (%s)" % mats)
	var mats_label: Label = row.find_child("Materials", true, false)
	t.check(mats_label.autowrap_mode != TextServer.AUTOWRAP_OFF and mats_label.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING, "the ingredient line wraps instead of trimming")
	t.check(mats_label.get_line_count() >= 2 and mats_label.get_visible_line_count() == mats_label.get_line_count(), "all three ingredients show (%d lines)" % mats_label.get_line_count())
	t.check(mats_label.tooltip_text.contains("2 Sailcloth (have 2)"), "and the full list is a tooltip")
	panel.refresh(recipes, {"chitin": 1, "bellwork": 1, "cloth": 2}, {"weaving": 4}, ["wake_cape"])
	t.check(not craft.disabled, "owning a wake cape does not stop a mantle")
	hud.set_gear_catalog(recipes)
	hud.set_counts({"chime_mantle": 1}, {})
	var sat: Control = hud._items_box.get_node("Item_chime_mantle")
	t.check(sat.tooltip_text.contains("Chime mantle") and sat.tooltip_text.contains("recover 2 health") and sat.tooltip_text.contains("Click to equip"), "the satchel names it and its effect")
	hud.set_equipment({"cape": "chime_mantle"})
	var icon: Glyph = hud._gear_box.get_node("Cape").find_child("Icon", true, false)
	t.check(icon.visible and icon.kind == "mantle", "the cape slot shows the mantle icon")
	# DEV-034: the counter says what a staff does before you buy it.
	hud.gear_panel.hide()
	hud.trader.open({"id": "nella", "name": "Nella", "x": 8, "y": 4, "offers": [{"id": "rain_staff", "name": "Rainchord staff", "side": "buy", "price": 54},
		{"id": "reed_staff", "name": "Reedglass staff", "side": "buy", "price": 12}, {"id": "chitin", "name": "Bellglass chitin", "side": "sell", "price": 18}]}, {"marks": 60})
	await t.process_frame
	var rain_row: Node = hud.trader.find_child("buy_rain_staff", true, false)
	var effect: Label = rain_row.find_child("Effect", true, false)
	t.check(effect != null and effect.text == Hud.SHOP_EFFECTS.rain_staff, "the Rainchord staff row shows its effect")
	t.check(hud.trader.find_child("buy_reed_staff", true, false).find_child("Effect", true, false) != null, "and so does the reed staff")
	t.check(hud.trader.find_child("sell_chitin", true, false).find_child("Effect", true, false) == null, "loot rows stay one line")
	for id: String in ["rain_staff", "reed_staff"]:
		var line: Label = hud.trader.find_child("buy_" + id, true, false).find_child("Effect", true, false)
		var need := line.get_theme_font("font").get_string_size(line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, line.get_theme_font_size("font_size")).x
		t.check(need <= line.size.x + 0.5, "the %s effect is not cut off (%.0f of %.0f)" % [id, need, line.size.x])
	t.check(Rect2(Vector2.ZERO, hud._root.size).encloses(hud.trader.get_global_rect()), "the counter still fits on screen")
	hud.trader.hide()
	hud.set_counts({"rain_staff": 1}, {})
	t.check(hud._items_box.get_node("Item_rain_staff").tooltip_text.contains("+1, +1, +6"), "the satchel names its effect")
	hud.free()


func test_centre_panels_clear_the_action_bar() -> void:
	var offers: Array = []
	for i in 14:
		offers.append({"id": "item%d" % i, "name": "Offer %d" % i, "side": "sell" if i < 7 else "buy", "price": i + 1})
	for res: Vector2i in [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1024, 600), Vector2i(2560, 1080)]:
		t.root.size = res
		var hud := Hud.new()
		t.root.add_child(hud)
		for i in 3:
			await t.process_frame
		var bar: Rect2 = hud._root.get_node("ActionBar").get_global_rect()
		hud.gear_panel.visible = true
		hud.gear_panel.refresh(GEAR_RECIPES, {}, {}, [])
		for i in 3:
			await t.process_frame
		t.check(not hud.gear_panel.get_global_rect().intersects(bar), "gear bench clears the action bar at %s (%s / %s)" % [res, hud.gear_panel.get_global_rect(), bar])
		hud.trader.open({"id": "nella", "name": "Nella", "x": 8, "y": 4, "offers": offers}, {})
		for i in 3:
			await t.process_frame
		t.check(not hud.trader.get_global_rect().intersects(bar), "trader clears the action bar at %s (%s / %s)" % [res, hud.trader.get_global_rect(), bar])
		hud.free()
	t.root.size = Vector2i(1600, 900)


## A real left click at the centre of a control, through the viewport.
func _real_click(control: Control) -> void:
	var at := control.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = at
	t.root.push_input(motion, true)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = at
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		t.root.push_input(e, true)
	await t.process_frame


func test_activities_clear_the_identity_card_in_the_scene() -> void:
	var server = MockServer.new()
	t.eq(server.start(), OK, "fixture listens")
	for res: Vector2i in [Vector2i(1600, 900), Vector2i(1280, 720), Vector2i(1024, 600), Vector2i(1280, 1024), Vector2i(2560, 1080)]:
		t.root.size = res
		var main: Node3D = load("res://scenes/main.tscn").instantiate()
		main.config = ClientConfig.from_args(PackedStringArray(["--name=Fern", "--url=ws://127.0.0.1:%d/ws" % server.port]))
		t.root.add_child(main)
		var hellos: int = server.received.size()
		await _pump(server, 400, func() -> bool: return server.received.size() > hellos)
		server.send_all(MockServer.state(3, "Fern", 10, 8))
		await _pump(server, 300, func() -> bool: return main.state.has_state)
		main.workshop.show()
		await _pump(server, 4)
		var hud: Hud = main.hud
		var card: Control = hud._root.get_node("Identity")
		var sound: Button = card.find_child("Sound", true, false)
		var quality: Button = card.find_child("Quality", true, false)
		var screen := Rect2(Vector2.ZERO, hud._root.size)
		t.check(not main.workshop.opener.get_global_rect().intersects(card.get_global_rect()), "activities opener clears the identity card at %s (%s / %s)" % [res, main.workshop.opener.get_global_rect(), card.get_global_rect()])
		t.check(screen.encloses(main.workshop.opener.get_global_rect()), "opener on screen at %s" % res)
		for row: Button in [sound, quality]:
			t.check(not row.get_global_rect().intersects(main.workshop.get_global_rect()), "%s row uncovered at %s" % [row.name, res])
		# A real pointer click on the Sound row switches the setting.
		var was: bool = main.sfx.enabled
		await _real_click(sound)
		t.check(main.sfx.enabled != was and sound.button_pressed == main.sfx.enabled, "clicking Sound switches it at %s" % res)
		await _real_click(sound)
		t.check(main.sfx.enabled == was, "and back at %s" % res)
		# A real click on the opener shows the panel, clear of the card, log, chat and bar.
		await _real_click(main.workshop.opener)
		await _pump(server, 3)
		t.check(main.workshop.panel.visible, "clicking the opener opens the activities at %s" % res)
		var panel: Rect2 = main.workshop.panel.get_global_rect()
		for other: Control in [card, hud._log, hud.chat, hud._root.get_node("ActionBar"), hud._root.get_node("RightColumn")]:
			if other.is_visible_in_tree():
				t.check(not panel.intersects(other.get_global_rect()), "activities panel clears %s at %s (%s / %s)" % [other.name, res, panel, other.get_global_rect()])
		t.check(screen.encloses(panel), "activities panel on screen at %s (%s)" % [res, panel])
		main.free()
		await t.process_frame
	server.stop()
	t.root.size = Vector2i(1600, 900)


func test_lowmere_resources_in_the_scene() -> void:
	var server = MockServer.new()
	t.eq(server.start(), OK, "fixture listens")
	t.root.size = Vector2i(1600, 900)
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	main.config = ClientConfig.from_args(PackedStringArray(["--name=Fern", "--url=ws://127.0.0.1:%d/ws" % server.port]))
	t.root.add_child(main)
	t.check(await _pump(server, 400, func() -> bool: return server.received.size() >= 1), "hello sent")
	var s := MockServer.state(5, "Fern", 10, 22)
	s.map = {"width": 33, "height": 29, "region": "lowmere",
		"gate": {"x": 29, "y": 6, "id": "starwell", "quest": "lantern", "open": false},
		"south_gate": {"x": 10, "y": 17, "id": "lowmere", "quest": "soundings", "open": true}}
	var blocked: Array = []
	for p: Vector2i in Grid.permanent_solids():
		blocked.append({"x": p.x, "y": p.y})
	s.blocked = blocked + [{"x": 29, "y": 6}]
	s.nodes = [{"id": "t6", "kind": "tree", "x": 5, "y": 20, "ready": true, "name": "Bog yew", "skill": "woodcutting", "item": "yew", "level": 4, "xp": 70, "steps": 20},
		{"id": "r6", "kind": "rock", "x": 26, "y": 20, "ready": true, "name": "Blue shale", "skill": "mining", "item": "shale", "level": 4, "xp": 70, "steps": 22}]
	s.activities = [{"id": "pool4", "name": "Lantern eel", "skill": "fishing", "item": "eel", "x": 15, "y": 26, "ready": true, "level": 4, "xp": 70, "steps": 22},
		{"id": "herbs4", "name": "Bog myrtle", "skill": "foraging", "item": "myrtle", "x": 6, "y": 26, "ready": true, "level": 4, "xp": 70, "steps": 18}]
	s.skills = [{"id": "woodcutting", "name": "Woodcutting", "xp": 90, "level": 2, "floor": 83, "next": 174, "perk": ""}]
	s.inventory = {"wood": 0, "ore": 0, "yew": 2, "shale": 1, "eel": 3, "myrtle": 1}
	s.monsters = [JSON.parse_string(VEIL)]
	s.merchant = {"id": "nella", "name": "Nella Vey", "x": 8, "y": 4, "offers": []}
	server.send_all(s)
	await _pump(server, 300, func() -> bool: return main.state.has_state)
	await _pump(server, 3)
	t.eq(main.hud.region_name(), "Lowmere", "HUD names Lowmere")
	t.check(main.state.south_gate_open() and not main.state.blocked_tiles().has(Grid.SOUTH_GATE), "the earned south gate is open")
	t.eq(main.node_views["t6"].model, "yew", "the bog yew stands at (5, 20)")
	t.eq(main.node_views["r6"].model, "shale", "blue shale on the eastern bank")
	t.eq(main.activity_views["pool4"].item, "eel", "lantern eels below the bridge")
	t.check(not main.activity_views["pool4"].has_own_pond(), "they live in the river itself")
	t.eq(main.activity_views["herbs4"].item, "myrtle", "bog myrtle south of the road")
	t.eq(main._node_title(main.node_views["t6"]), "Bog yew", "the hover title comes from the server")
	t.check(main._resource_hint(main.state.nodes["t6"]).contains("Woodcutting level 4   +70 XP   5.00 s"), "the tier, XP and time are explained before starting")
	t.check(not main._can_gather(main.state.nodes["t6"], Vector2i(5, 20)), "level 2 cannot start a level 4 harvest")
	for id: String in ["yew", "shale", "eel", "myrtle"]:
		t.eq(int(main.state.inventory.get(id, 0)), int(s.inventory[id]), "%s counts reach the satchel" % id)
	# From low in the marsh the escarpment hides the Veilfin and Nella, and
	# from Codex's glow-02-shore view the Starwell wall hides the Veilfin: no
	# tooltip or click may reach either through the scenery.
	var cam: Camera3D = main.rig.camera
	var views := {"veil": main.monster_views["veil"].aim_point(), "nella": main.merchant_view.aim_point()}
	var picks := func(who: String, at: Vector2) -> bool:
		return main._pick_monster(at) == "veil" if who == "veil" else main._pick_merchant(at)
	for who: String in views:
		var aim: Vector3 = views[who]
		cam.global_position = Vector3(aim.x, 0.9, 20.0)
		cam.look_at(aim, Vector3.UP)
		t.check(not picks.call(who, cam.unproject_position(aim)), "%s behind the escarpment is not picked" % who)
		cam.global_position = aim + (Vector3(3.0, 3.5, 4.0) if who == "veil" else Vector3(-3.0, 2.5, 3.0))   # from Larkcross, over the corner of its wall; Nella's cart stands just west of a cottage
		cam.look_at(aim, Vector3.UP)
		t.check(picks.call(who, cam.unproject_position(aim)), "%s in plain view is still picked" % who)
	var rig: CameraRig = main.rig
	rig.focus = Grid.tile_to_world(Vector2i(14, 26)) + Vector3(0, rig.focus_height(), 0)
	rig._yaw_goal = 335.0
	rig._pitch_goal = 18.0
	rig._dist_goal = 6.8
	rig._apply(1.0)
	var veil_at := cam.unproject_position(views.veil)
	t.check(Rect2(Vector2.ZERO, Vector2(t.root.size)).has_point(veil_at) and not cam.is_position_behind(views.veil), "the Veilfin is on screen in that view (%s)" % veil_at)
	t.eq(main._pick_monster(veil_at), "", "but hidden behind the Starwell wall, it is not picked")
	t.check(main.world.ray_ground(cam.global_position, cam.project_ray_normal(veil_at)) > cam.global_position.distance_to(views.veil), "terrain alone does not hide it there: the wall does")
	# Codex's marsh_loop view of Nella from (8, 6): past the east cottage's
	# eaves, not through its walls.
	rig.focus = Grid.tile_to_world(Vector2i(8, 6)) + Vector3(0, rig.focus_height(), 0)
	rig._yaw_goal = 25.0
	rig._pitch_goal = 25.0
	rig._dist_goal = 6.2
	rig._apply(1.0)
	t.check(main._pick_merchant(cam.unproject_position(views.nella)), "Nella is picked beside the cottage, under its eaves")
	main.free()
	await t.process_frame
	server.stop()


func test_nothing_out_of_sight_by_the_ground() -> void:
	# Codex's orbit_loop _hidden_alder: from behind the north-west cottage an
	# alder at (4, 10) lies on the ground under the pointer, but the cottage
	# hides it. Neither hover, click, gather nor a walk may reach it.
	var server = MockServer.new()
	t.eq(server.start(), OK, "fixture listens")
	t.root.size = Vector2i(1600, 900)
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	main.config = ClientConfig.from_args(PackedStringArray(["--name=Fern", "--url=ws://127.0.0.1:%d/ws" % server.port]))
	t.root.add_child(main)
	t.check(await _pump(server, 400, func() -> bool: return server.received.size() >= 1), "hello sent")
	var s := MockServer.state(3, "Fern", 29, 4)
	s.nodes.append({"id": "t2", "kind": "tree", "x": 4, "y": 10, "ready": true})
	s.activities = [{"id": "herbs9", "name": "Wild sage", "skill": "foraging", "x": 6, "y": 10, "ready": true}]
	server.send_all(s)
	await _pump(server, 300, func() -> bool: return main.state.has_state)
	await _pump(server, 3)
	var cam: Camera3D = main.rig.camera
	main.rig.set_process(false)
	var sent: int = server.raw.size()
	for target: Vector3 in [Vector3(4, 0, 10), Vector3(6, 0, 10), Vector3(5, 0, 8)]:
		cam.global_position = Vector3(4, 2.6, 1)
		cam.look_at(target, Vector3.UP)
		var pos := cam.unproject_position(target)
		var origin := cam.project_ray_origin(pos)
		var dir := cam.project_ray_normal(pos)
		t.check(main.world.ray_sight(origin, dir) + 1.0 < origin.distance_to(target), "the cottage stands in front of %s" % target)
		t.check(main._pick_node(pos) == null and main._pick_activity(pos) == null and main._visible_ground(pos) == null, "nothing behind it is hovered (%s)" % target)
		main._click(pos)
		main._step_tick = -1   # let each click through the one-intent-per-tick guard
	await _pump(server, 20)
	t.eq(server.raw.size(), sent, "no gather, forage or walk is sent through the cottage")
	t.eq(main._gather_target, "", "no gather target")
	cam.global_position = Vector3(4, 2.6, 15)
	cam.look_at(Vector3(4, 0, 10), Vector3.UP)
	t.eq(main._pick_node(cam.unproject_position(Vector3(4, 0, 10))), main.node_views["t2"], "in plain view the alder is picked by its tile")
	t.check(main._visible_ground(cam.unproject_position(Vector3(5, 0, 12))) != null, "and the open ground answers")
	main.rig.set_process(true)
	main.free()
	await t.process_frame
	server.stop()


func test_bellglass_hollow_in_the_scene() -> void:
	var server = MockServer.new()
	t.eq(server.start(), OK, "fixture listens")
	t.root.size = Vector2i(1600, 900)
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	main.config = ClientConfig.from_args(PackedStringArray(["--name=Fern", "--url=ws://127.0.0.1:%d/ws" % server.port]))
	t.root.add_child(main)
	t.check(await _pump(server, 400, func() -> bool: return server.received.size() >= 1), "hello sent")
	var s := MockServer.state(5, "Fern", 32, 23)
	var gates := {"gate": {"x": 29, "y": 6, "id": "starwell", "quest": "lantern", "open": false},
		"south_gate": {"x": 10, "y": 17, "id": "lowmere", "quest": "soundings", "open": true}}
	s.map = {"width": 43, "height": 29, "region": "lowmere", "hollow_gate": {"x": 33, "y": 23, "id": "hollow", "quest": "coldlight", "open": false}}
	s.map.merge(gates)
	var blocked: Array = []
	for p: Vector2i in Grid.permanent_solids():
		blocked.append({"x": p.x, "y": p.y})
	s.blocked = blocked + [{"x": 29, "y": 6}, {"x": 33, "y": 23}]
	server.send_all(s)
	await _pump(server, 300, func() -> bool: return main.state.has_state)
	await _pump(server, 3)
	t.check(not main.state.hollow_gate_open() and main.world.hollow.gate_swing() == 0.0, "a sealed mouth keeps its bellglass curtain down")
	var sent: int = server.raw.size()
	main._request_move(Vector2i(37, 23))
	t.eq(server.raw.size(), sent, "no move is sent into a sealed hollow")
	s.tick = 6
	s.map.hollow_gate.open = true
	s.blocked = blocked + [{"x": 29, "y": 6}]
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.tick == 6)
	await _pump(server, 3)
	t.check(main.state.hollow_gate_open() and main.world.hollow._open, "the server opened it for this character")
	t.check(main.world.hollow.roof_shown(), "from the mouth, the roof still closes the cave")
	main._request_move(Vector2i(37, 23))
	t.eq(server.raw[-1], '{"type":"move","x":37,"y":23}', "a click inside walks in")
	s.tick = 7
	s.map.region = "hollow"
	s.players[0].x = 37
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.tick == 7)
	await _pump(server, 120, func() -> bool: return not main.world.hollow.roof_shown())
	t.eq(main.hud.region_name(), "Bellglass Hollow", "HUD names the hollow")
	t.check(not main.world.hollow.roof_shown() and main.world.hollow.roof_shadow.visible, "inside, the roof is cut away for the camera")
	for p: Vector2i in Grid.HOLLOW_PILLARS:
		t.check(main.state.blocked_tiles().has(p), "pillar %s blocks the preview" % p)
	# Your two obstructed views from (37, 23): behind the wall, and a pillar across Fern.
	var rig: CameraRig = main.rig
	var me: Node3D = main.world.occlusion.villager
	await _pump(server, 400, func() -> bool: return Vector2(rig.focus.x, rig.focus.z).distance_to(Vector2(37, 23)) < 0.1)
	for view: Array in [[-65.0, 24.0, 5.9], [-44.0, 26.0, 5.8]]:
		rig._yaw_goal = view[0]
		rig._pitch_goal = view[1]
		rig._dist_goal = view[2]
		rig._apply(1.0)
		var eye := rig.camera.global_position
		var chest := me.global_position + Vector3(0, Occlusion.FOCUS_Y, 0)
		t.check(eye.x > 33.65 and eye.y > main.world.height_at(eye.x, eye.z) + 0.3, "yaw %d: the camera stays in the hollow, in front of the wall (%s)" % [view[0], eye])
		t.check(eye.distance_to(rig.focus) > 2.5, "yaw %d: still an over-the-shoulder view (%.1f m)" % [view[0], eye.distance_to(rig.focus)])
		main.world.occlusion.update(eye, chest)
		var dir := (chest - eye).normalized()
		t.check(main.world.ray_sight(eye, dir) > eye.distance_to(chest) - 0.3, "yaw %d: nothing solid hides Fern" % view[0])
		if view[0] == -44.0:
			var faded: Array = main.world.occlusion.faded()
			t.check(faded.has(main.world.hollow.pillars[Grid.HOLLOW_PILLARS.find(Vector2i(36, 24))]), "yaw -44: the pillar across the view fades (%s)" % [faded.map(func(n: Node) -> String: return n.name)])
	main.free()
	await t.process_frame
	server.stop()


func test_bracken_rise_in_the_scene() -> void:
	var server = MockServer.new()
	t.eq(server.start(), OK, "fixture listens")
	t.root.size = Vector2i(1600, 900)
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	main.config = ClientConfig.from_args(PackedStringArray(["--name=Fern", "--url=ws://127.0.0.1:%d/ws" % server.port]))
	t.root.add_child(main)
	t.check(await _pump(server, 400, func() -> bool: return server.received.size() >= 1), "hello sent")
	var s := MockServer.state(3, "Fern", 26, 8)
	s.map = {"width": 33, "height": 17, "region": "bracken", "gate": {"x": 29, "y": 6, "id": "starwell", "quest": "lantern", "open": false}}
	var blocked: Array = []
	for p: Vector2i in Grid.permanent_solids():
		blocked.append({"x": p.x, "y": p.y})
	s.blocked = blocked + [{"x": 29, "y": 6}]
	s.nodes = [{"id": "t5", "kind": "tree", "x": 24, "y": 4, "ready": true}, {"id": "r5", "kind": "rock", "x": 30, "y": 2, "ready": true}]
	s.activities = [{"id": "herbs3", "name": "Ridge heather", "skill": "foraging", "x": 23, "y": 12, "ready": true},
		{"id": "pool3", "name": "Dace pool", "skill": "fishing", "x": 30, "y": 13, "ready": true}]
	server.send_all(s)
	await _pump(server, 300, func() -> bool: return main.state.has_state)
	await _pump(server, 3)
	t.eq(main.hud.region_name(), "Bracken Rise", "HUD shows the region")
	t.check(not main.world._gate_open and main.state.blocked_tiles().has(Grid.GATE), "locked gate drawn closed and blocks the preview")
	t.eq(main.node_views["t5"].position, Grid.tile_to_world(Vector2i(24, 4)), "rowan tree stands on its tile")
	t.check(main.activity_views["pool3"].has_own_pond() and main.activity_views["pool3"].get_node_or_null("PondWater") != null, "the dace pool has its own pond")
	var parts: Array = main.activity_views["pool3"].get_children().filter(func(c: Node) -> bool: return c is MeshInstance3D and c.name.begins_with("PondBank"))
	t.check(parts.size() >= 6, "a bank of fieldstones, pebbles, reeds, bulrushes and pads (%d materials)" % parts.size())
	if not parts.is_empty():
		var box: AABB = parts[0].get_aabb()
		for p: MeshInstance3D in parts:
			box = box.merge(p.get_aabb())
		t.check(maxf(absf(box.position.x), absf(box.end.x)) < 0.56 and maxf(absf(box.position.z), absf(box.end.z)) < 0.56, "the bank stays on its tile (%s)" % box)
		t.check(box.end.y > 0.35 and box.end.y < 0.8, "reeds stand knee high (%.2f m)" % box.end.y)
	t.check(not main.activity_views["herbs3"].has_own_pond(), "heather is a meadow patch")
	t.eq(main.state.scenery.size(), 208, "207 permanent solids plus the locked gate")
	s.tick = 4
	s.map = {"width": 33, "height": 17, "region": "starwell", "gate": {"x": 29, "y": 6, "id": "starwell", "quest": "lantern", "open": true}}
	s.blocked = blocked
	s.players[0].x = 29
	s.players[0].y = 4
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.tick == 4)
	await _pump(server, 3)
	t.check(main.world._gate_open and not main.state.blocked_tiles().has(Grid.GATE), "opened for this character")
	t.eq(main.hud.region_name(), "The Starwell", "region follows the server")
	main.free()
	await t.process_frame
	server.stop()


func _quest(id: String, status: String) -> Dictionary:
	return {"id": id, "title": id.capitalize(), "description": "", "status": status, "objectives": [], "rewards": {}, "requires": ""}


func test_journal_scrolls_seven_stories_and_more() -> void:
	var titles := ["A Frame for the Bell", "Where the Water Turns", "An Answer in the Reeds", "A Lantern for the Ridge", "A Thread of Night",
		"A Colour for the Crossing", "Beneath the Ferry Wake", "Soundings Past the Old Weir and the Drowned Lane", "The Ninth Story", "The Long Measure"]   # DEV-036: a tenth story
	var qs: Array = []
	for i in titles.size():
		var q := _quest("q%d" % i, "complete" if i < 7 else ("active" if i == 7 else "locked"))
		q.title = titles[i]
		qs.append(q)
	var j := QuestJournal.new()
	t.root.add_child(j)
	j.update_quests(qs, {})
	j.toggle()
	for k in 4:
		await t.process_frame
	var scroll: ScrollContainer = j.find_child("ListScroll", true, false)
	var rows: Array = j._list.get_children()
	t.check(j._list.get_combined_minimum_size().y > scroll.size.y, "ten stories overflow the list, so it scrolls")
	t.eq(j.get_combined_minimum_size().x, 660.0, "long titles never widen the journal")
	var fits := true
	for b: Button in rows:
		fits = fits and b.size.x <= j._list.size.x + 0.5 and b.get_combined_minimum_size().x <= scroll.size.x
	t.check(fits, "every row, the long title included, wraps inside the list beside its scrollbar")
	var active: Button = j._list.get_node("Quest_q7")
	var top := float(scroll.scroll_vertical)
	t.check(active.position.y >= top - 0.5 and active.position.y + active.size.y <= top + scroll.size.y + 0.5, "opening the journal shows the active story low in the list (%d)" % top)
	scroll.scroll_vertical = 0
	await t.process_frame
	(j._list.get_node("Quest_q1") as Button).pressed.emit()
	for k in 3:
		await t.process_frame
	t.eq([j.selected, scroll.scroll_vertical], ["q1", 0], "picking a story at the top keeps the list where it was")
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
	await t.process_frame
	var bottom := scroll.scroll_vertical
	t.check(bottom > 0, "the list scrolls down")
	var last: Button = j._list.get_node("Quest_q9")
	t.check(last.position.y >= bottom - 0.5 and last.position.y + last.size.y <= bottom + scroll.size.y + 0.5, "scrolled down, the tenth story shows whole")
	(j._list.get_node("Quest_q8") as Button).pressed.emit()
	for k in 3:
		await t.process_frame
	t.eq([j.selected, scroll.scroll_vertical], ["q8", bottom], "picking a story low in the list does not jump back to the top")
	qs[8].status = "available"
	j.update_quests(qs, {})
	for k in 3:
		await t.process_frame
	t.eq(scroll.scroll_vertical, bottom, "a server update that rebuilds the rows keeps the scroll")
	j.free()


func test_journal_opens_on_the_active_quest() -> void:
	var j := QuestJournal.new()
	t.root.add_child(j)
	j.update_quests([_quest("echo", "complete"), _quest("lantern", "active"), _quest("thread", "locked")], {})
	t.eq(j.selected, "lantern", "the active quest is shown first")
	j.update_quests([_quest("echo", "complete"), _quest("lantern", "complete"), _quest("thread", "available")], {})
	t.eq(j.selected, "lantern", "a just-completed quest stays shown, without an action")
	t.check(j.action_button() == null, "no claim button on a completed quest")
	j.select("echo")
	j.update_quests([_quest("echo", "complete"), _quest("lantern", "complete"), _quest("thread", "active")], {})
	t.eq(j.selected, "echo", "a quest the player picked stays shown")
	j.reset_selection()
	t.eq(j.selected, "thread", "a fresh session opens on the active quest again")
	j.free()
	# Through main: a reconnect's first snapshot resets the pick.
	var server = MockServer.new()
	t.eq(server.start(), OK, "fixture listens")
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	main.config = ClientConfig.from_args(PackedStringArray(["--name=Fern", "--url=ws://127.0.0.1:%d/ws" % server.port]))
	t.root.add_child(main)
	await _pump(server, 400, func() -> bool: return server.received.size() >= 1)
	var s := MockServer.state(3, "Fern", 10, 8)
	s.quests = [_quest("echo", "complete"), _quest("lantern", "active")]
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.has_state)
	main.hud.journal.select("echo")
	main.state.reset()   # as on reconnect: the next snapshot is a first state
	s.tick = 1
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.has_state)
	await _pump(server, 2)
	t.eq(main.hud.journal.selected, "lantern", "after a reconnect the journal shows the active quest")
	main.free()
	await t.process_frame
	server.stop()


func test_trader_fits_many_offers() -> void:
	var offers: Array = []
	for i in 14:
		offers.append({"id": "item%d" % i, "name": "Offer %d" % i, "side": "sell" if i < 7 else "buy", "price": i + 1})
	var m := {"id": "nella", "name": "Nella Vey", "x": 8, "y": 4, "offers": offers}
	for res: Vector2i in [Vector2i(1280, 720), Vector2i(1024, 600), Vector2i(2560, 1080)]:
		t.root.size = res
		var hud := Hud.new()
		t.root.add_child(hud)
		for i in 3:
			await t.process_frame
		hud.trader.open(m, {"marks": 6, "item0": 1})
		for i in 3:
			await t.process_frame
		var screen := Rect2(Vector2.ZERO, hud._root.size)
		t.check(screen.encloses(hud.trader.get_global_rect()), "14 offers stay on screen at %s (%s)" % [res, hud.trader.get_global_rect()])
		var last: Control = hud.trader.find_child("buy_item13", true, false)
		t.check(last != null and (last.get_node("Trade") as Button).disabled, "last offer present and priced out")
		var scroll: ScrollContainer = hud.trader.find_child("OfferScroll", true, false)
		t.check(scroll.get_global_rect().encloses(last.get_global_rect()) or scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO, "every offer visible or reachable by scrolling at %s" % res)
		hud.free()
	t.root.size = Vector2i(1600, 900)


func test_every_glyph_draws() -> void:
	var box := HFlowContainer.new()
	t.root.add_child(box)
	var drawn := {}
	for kind: String in Glyph.KINDS:
		var g := Glyph.new(kind, 48)
		g.draw.connect(func() -> void: drawn[kind] = true)
		box.add_child(g)
	for i in 3:
		await t.process_frame
	t.eq(drawn.size(), Glyph.KINDS.size(), "every glyph kind ran its antialiased draw (%d)" % drawn.size())
	box.free()


func test_skill_tooltips_explain_unlocks() -> void:
	var panel := SkillsPanel.new()
	t.root.add_child(panel)
	var wc := {"id": "woodcutting", "name": "Woodcutting", "xp": 40, "level": 1, "floor": 0, "next": 83, "perk": ""}
	panel.update_skills([wc], {})
	panel.set_unlocks([
		{"kind": "tree", "name": "Willow tree", "skill": "woodcutting", "level": 2, "xp": 18, "steps": 10},
		{"kind": "tree", "name": "Alder tree", "skill": "woodcutting", "level": 1, "xp": 10, "steps": 8},
		{"kind": "tree", "name": "Alder tree", "skill": "woodcutting", "level": 1, "xp": 10, "steps": 8},
		{"kind": "rock", "name": "Old rock"},
	])
	var tip: String = panel.get_node("Skill_woodcutting").tooltip_text
	t.check(tip.find("Alder tree") < tip.find("Willow tree") and tip.count("Alder tree") == 1, "unlocks sorted by level, deduplicated:\n" + tip)
	t.check(tip.contains("Willow tree  (18 xp, 2.5 s)  - needs level 2"), "locked tier explains its level, xp and time")
	t.check(not tip.contains("Alder tree  (10 xp, 2.0 s)  - needs"), "open tier not marked locked")
	wc.level = 2
	panel.update_skills([wc], {})
	t.check(not panel.get_node("Skill_woodcutting").tooltip_text.contains("needs level"), "level 2 opens willow")
	t.eq(panel.unlock_text("mining", 1), "", "no unlock text without data")
	panel.free()


func _click(c: Control) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	c.gui_input.emit(e)


func test_trader_and_gear_clicks() -> void:
	var hud := Hud.new()
	t.root.add_child(hud)
	await t.process_frame
	var trades: Array = []
	var wears: Array = []
	hud.trade_requested.connect(func(k: String, id: String) -> void: trades.append([k, id]))
	hud.equip_requested.connect(func(id: String) -> void: wears.append(["equip", id]))
	hud.unequip_requested.connect(func(id: String) -> void: wears.append(["unequip", id]))
	var m := {"id": "nella", "name": "Nella Vey", "x": 8, "y": 4, "offers": [
		{"id": "dust", "name": "Glimmer dust", "side": "sell", "price": 3},
		{"id": "reed_staff", "name": "Reedglass staff", "side": "buy", "price": 12}]}
	hud.trader.open(m, {"marks": 5})
	var offers: Node = hud.trader.find_child("Offers", true, false)
	var sell: Button = offers.get_node("sell_dust/Trade")
	var buy: Button = offers.get_node("buy_reed_staff/Trade")
	t.check(sell.disabled and buy.disabled, "nothing to sell and too few marks: both disabled")
	t.check(buy.tooltip_text.contains("12"), "buy explains the price")
	var built: int = hud.trader.builds
	hud.trader.refresh(m, {"marks": 12, "dust": 2})
	t.check(offers.get_node("sell_dust/Trade") == sell and hud.trader.builds == built, "snapshots update rows in place: the pressed button survives")
	t.check(not sell.disabled and not buy.disabled, "stock and marks enable trades")
	t.check((offers.get_node("sell_dust/Info") as Label).text.contains("have 2"), "stock updated in place")
	sell.pressed.emit()
	buy.pressed.emit()
	t.eq(trades, [["sell", "dust"], ["buy", "reed_staff"]], "trade requests carry side and id")
	t.check(hud.trader.find_child("Balance", true, false).text.contains("12 marks"), "purse shown")
	hud.trader.refresh({}, {})
	t.check(not hud.trader.visible, "trader closes when the merchant leaves")
	hud.set_counts({"reed_staff": 1, "wood": 2}, {})
	_click(hud._items_box.get_node("Item_reed_staff"))
	_click(hud._items_box.get_node("Item_wood"))
	hud.set_equipment({"weapon": "reed_staff"})
	var weapon: Control = hud._gear_box.get_node("Weapon")
	t.eq((weapon.find_child("Caption", true, false) as Label).text, "Reedglass staff", "staff shown in the weapon slot")
	_click(weapon)
	_click(hud._gear_box.get_node("Head"))
	t.eq(wears, [["equip", "reed_staff"], ["unequip", "reed_staff"]], "only wearable items equip; only filled slots unequip")
	hud.free()

func test_strongbox_in_the_scene() -> void:
	var server = MockServer.new()
	t.eq(server.start(), OK, "fixture listens")
	t.root.size = Vector2i(1600, 900)
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	main.config = ClientConfig.from_args(PackedStringArray(["--name=Fern", "--url=ws://127.0.0.1:%d/ws" % server.port]))
	t.root.add_child(main)
	t.check(await _pump(server, 400, func() -> bool: return server.received.size() >= 1), "hello sent")
	var s := MockServer.state(4, "Fern", 10, 8)
	s.inventory = {"wood": 6, "fish": 2}
	s.bank = {"x": 6, "y": 5, "items": {"ore": 9}, "revision": 1}
	server.send_all(s)
	await _pump(server, 300, func() -> bool: return main.state.has_state)
	await _pump(server, 3)
	t.check(main.strongbox_view != null and main.strongbox_view.tile == Vector2i(6, 5), "the strongbox stands beside its tile")
	t.check(Grid.is_walkable(Vector2i(6, 5), main.state.blocked_tiles()), "the bank tile stays clear to stand on")
	t.check(main.strongbox_view.position.x < 6.0 - 0.2, "the chest sits against the cottage wall (x %.2f)" % main.strongbox_view.position.x)
	var mark: int = server.raw.size()
	main.open_strongbox()
	await _pump(server, 200, func() -> bool: return server.raw.size() > mark)
	t.eq(server.raw[-1], '{"type":"move","x":6,"y":5}', "a click on the chest walks to it")
	t.check(not main.hud.bank.visible, "it opens on arrival, not before")
	s.tick = 5
	s.players[0].x = 6
	s.players[0].y = 5
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.tick == 5)
	await _pump(server, 3)
	t.check(main.hud.bank.visible, "arriving opens the strongbox")
	mark = server.raw.size()
	(main.hud.bank.find_child("deposit_wood", true, false) as Button).pressed.emit()
	await _pump(server, 200, func() -> bool: return server.raw.size() > mark)
	t.eq(server.raw[-1], '{"type":"deposit","id":"wood","count":1,"revision":1}', "deposit sent with the bank revision")
	s.tick = 6
	s.inventory = {"wood": 5, "fish": 2}
	s.bank = {"x": 6, "y": 5, "items": {"ore": 9, "wood": 1}, "revision": 2}
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.tick == 6)
	await _pump(server, 3)
	t.check(main.hud.bank.find_child("withdraw_wood", true, false) != null and not main.hud.bank.pending, "the strongbox shows the new stack")
	s.tick = 7
	s.inventory = {"wood": 5, "fish": 2, "ore": 9}
	s.bank = {"x": 6, "y": 5, "items": {"wood": 1}, "revision": 3}
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.tick == 7)
	await _pump(server, 3)
	var shown: String = main._reward.text if is_instance_valid(main._reward) else ""
	t.check(not shown.contains("+9"), "withdrawing pops no gathering gain (%s)" % shown)
	(main.hud.bank.find_child("deposit_fish", true, false) as Button).pressed.emit()
	t.check(main.hud.bank.pending, "a second move is in flight")
	server.send_all({"type": "error", "code": "stale", "message": "Your strongbox changed. Check the latest amounts and try again."})
	await _pump(server, 200, func() -> bool: return not main.hud.bank.pending)
	t.check(not main.hud.bank.pending and not (main.hud.bank.find_child("deposit_fish", true, false) as Button).disabled, "a stale refusal frees the controls at once")
	t.check((main.hud.bank.find_child("Note", true, false) as Label).text.contains("try again"), "and says why")
	# Gear put away in the strongbox is still owned: one copy per character.
	s.tick = 8
	s.bank = {"x": 6, "y": 5, "items": {"wood": 1, "reed_staff": 1, "badge": 1}, "revision": 4}
	s.merchant = {"id": "nella", "name": "Nella Vey", "x": 8, "y": 4, "offers": [{"id": "reed_staff", "name": "Reedglass staff", "side": "buy", "price": 12}]}
	s.inventory = {"marks": 40}
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.tick == 8)
	await _pump(server, 3)
	t.check(main._kept_gear().has("reed_staff") and main._kept_gear().has("badge"), "banked gear counts as owned (%s)" % [main._kept_gear()])
	main.hud.bank.hide()
	main.hud.trader.open(main.state.merchant, main.state.inventory, main._kept_gear())
	var buy: Button = main.hud.trader.find_child("buy_reed_staff", true, false).get_node("Trade")
	t.check(buy.disabled and buy.tooltip_text.contains("already own"), "the trader will not sell a second staff (%s)" % buy.tooltip_text)
	t.eq(GearPanel.blocker({"id": "reed_staff", "name": "Reedglass staff", "skill": "crafting", "level": 1, "inputs": {}}, {}, {}, main._kept_gear()), "You already have a Reedglass staff", "the bench agrees")
	main.hud.trader.hide()
	main.free()
	server.stop()


func test_strongbox_fits_every_stack() -> void:
	var items := {}
	var satchel := {}
	for id: String in Hud.ITEM_NAMES.keys().slice(0, 40):
		items[id] = 3
		satchel[id] = 2
	for i in 64 - items.size():   # room to grow past today's item list
		items["extra%d" % i] = 1
		satchel["extra%d" % i] = 1
	t.eq(items.size(), 64, "a crowded strongbox")
	for res: Vector2i in [Vector2i(1024, 600), Vector2i(1280, 720), Vector2i(2560, 1080)]:
		t.root.size = res
		var hud := Hud.new()
		t.root.add_child(hud)
		for i in 3:
			await t.process_frame
		hud.bank.open({"x": 6, "y": 5, "items": items, "revision": 1}, satchel, true)
		for i in 3:
			await t.process_frame
		var screen := Rect2(Vector2.ZERO, hud._root.size)
		t.check(screen.encloses(hud.bank.get_global_rect()), "the strongbox stays on screen at %s (%s)" % [res, hud.bank.get_global_rect()])
		for scroll_name: String in ["SatchelScroll", "BankScroll"]:
			var scroll: ScrollContainer = hud.bank.find_child(scroll_name, true, false)
			var grid := scroll.get_child(0) as Control
			var reachable := scroll.get_global_rect().encloses(grid.get_global_rect()) or scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO
			t.check(reachable and scroll.size.y >= BankPanel.MIN_ROOM - 1.0, "every %s stack visible or reachable by scrolling at %s" % [scroll_name, res])
			t.check(grid.size.x <= scroll.size.x, "%s columns are not clipped sideways at %s" % [scroll_name, res])
		var cell: Button = hud.bank.find_child("withdraw_wood", true, false)
		var box := cell.get_global_rect()
		var icon := (cell.get_node("Icon") as Control).get_child(0) as Control
		var count: Label = cell.get_node("Count")
		var digits := count.get_theme_font("font").get_string_size(count.text, HORIZONTAL_ALIGNMENT_LEFT, -1, count.get_theme_font_size("font_size"))
		t.check(box.encloses(icon.get_global_rect()) and icon.get_global_rect().get_center().distance_to(box.get_center()) < 3.0, "the icon is centred inside its cell at %s (%s in %s)" % [res, icon.get_global_rect(), box])
		t.check(box.encloses(count.get_global_rect()) and count.text == "3" and digits.x < box.size.x * 0.5, "the count is drawn inside its own cell at %s" % res)
		hud.free()
	t.root.size = Vector2i(1600, 900)


func _logged(main: Node, part: String) -> bool:
	for l: Label in main.hud._log.get_children():
		if l.text.contains(part):
			return true
	return false


func test_exchange_in_the_scene() -> void:
	var server = MockServer.new()
	t.eq(server.start(), OK, "fixture listens")
	t.root.size = Vector2i(1600, 900)
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	main.config = ClientConfig.from_args(PackedStringArray(["--name=Fern", "--url=ws://127.0.0.1:%d/ws" % server.port]))
	t.root.add_child(main)
	t.check(await _pump(server, 400, func() -> bool: return server.received.size() >= 1), "hello sent")
	var s := MockServer.state(4, "Fern", 10, 8)
	s.players.append({"name": "Wren", "x": 12, "y": 8, "action": "idle"})
	s.inventory = {"wood": 2, "ore": 0}
	s.exchanges_enabled = true
	server.send_all(s)
	await _pump(server, 300, func() -> bool: return main.state.has_state)
	await _pump(server, 3)
	t.check(main.exchange_blocker("Wren").contains("Stand beside"), "a distant villager: walk beside them first")
	var mark: int = server.raw.size()
	main.offer_exchange("Wren")
	await _pump(server, 200, func() -> bool: return server.raw.size() > mark)
	t.eq(server.raw[-1], '{"type":"move","x":11,"y":8}', "walks to the free tile beside Wren, without inviting")
	s.tick = 5
	s.players[0].x = 11
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.tick == 5)
	await _pump(server, 3)
	t.eq(main.exchange_blocker("Wren"), "", "beside an idle villager an exchange can start")
	mark = server.raw.size()
	var at: Vector2 = main.rig.camera.unproject_position(Grid.tile_to_world(Vector2i(12, 8)))
	main._click(at)
	await _pump(server, 200, func() -> bool: return server.raw.size() > mark)
	t.eq(server.raw[-1], '{"type":"exchange_invite","name":"Wren"}', "clicking Wren invites them")
	s.tick = 6
	s.exchange = {"token": "tok9", "phase": "outgoing", "partner": "Wren", "revision": 0, "expires_tick": 86,
		"mine": {"id": "", "count": 0, "confirmed": false}, "theirs": {"id": "", "count": 0, "confirmed": false}}
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.tick == 6)
	await _pump(server, 3)
	t.check(main.hud.exchange.visible and _logged(main, "You invited Wren"), "the wait is shown and logged")
	s.tick = 7
	s.exchange.phase = "editing"
	s.exchange.revision = 2
	s.exchange.mine = {"id": "wood", "count": 2, "confirmed": true}
	s.exchange.theirs = {"id": "ore", "count": 3, "confirmed": true}
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.tick == 7)
	await _pump(server, 3)
	t.check((main.hud.exchange.find_child("Editor", true, false) as Control).visible, "the editor opens")
	s.tick = 8
	s.erase("exchange")
	s.exchange_receipt = "tok9"
	s.inventory = {"wood": 0, "ore": 3}
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.tick == 8)
	await _pump(server, 3)
	t.check(not main.hud.exchange.visible, "the panel closes when it settles")
	t.check(_logged(main, "Exchange complete: gave 2 Alder logs, received 3 Russet ore."), "the log states exactly what changed hands")
	var shown: String = main._reward.text if is_instance_valid(main._reward) else ""
	t.check(not shown.contains("+3"), "a trade pops no gathering gain (%s)" % shown)
	main.free()
	server.stop()


func test_clothier_in_the_scene() -> void:
	var server = MockServer.new()
	t.eq(server.start(), OK, "fixture listens")
	t.root.size = Vector2i(1600, 900)
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	main.config = ClientConfig.from_args(PackedStringArray(["--name=Fern", "--url=ws://127.0.0.1:%d/ws" % server.port]))
	t.root.add_child(main)
	t.check(await _pump(server, 400, func() -> bool: return server.received.size() >= 1), "hello sent")
	var s := MockServer.state(4, "Fern", 10, 8)
	s.inventory = {"marks": 6}
	s.clothier = {"x": 12, "y": 4, "name": "Iven Pell", "options": [
		{"id": "home", "name": "Village colours", "price": 0, "owned": true},
		{"id": "kingfisher", "name": "Kingfisher blue", "price": 0, "requires": "colours", "owned": false},
		{"id": "madder", "name": "Madder red", "price": 5, "owned": false},
		{"id": "saffron", "name": "Saffron gold", "price": 9, "owned": false}]}
	server.send_all(s)
	await _pump(server, 300, func() -> bool: return main.state.has_state)
	await _pump(server, 3)
	var view: ClothierView = main.clothier_view
	t.check(view != null and view.tile == Vector2i(12, 4), "Iven's window stands beside its tile")
	t.check(Grid.is_walkable(Vector2i(12, 4), main.state.blocked_tiles()), "the window tile stays clear to stand on")
	var iven := view.figure.global_position
	t.check(Grid.world_to_tile(iven) != Vector2i(12, 4) and iven.x > 11.45 and iven.x < 11.9, "Iven stands by the wall, off the customer's tile (%s)" % iven)
	var parts: Array = view.find_children("Window*", "MeshInstance3D", false, false)
	var box: AABB = parts[0].get_aabb()
	for p: MeshInstance3D in parts:
		box = box.merge(p.get_aabb())
	t.check(box.position.z > -ClothierView.WALL - 0.01 and box.end.z < -0.05, "the window and counter stay between the wall and the customer (%s)" % box)
	var mark: int = server.raw.size()
	main.open_clothier()
	await _pump(server, 200, func() -> bool: return server.raw.size() > mark)
	t.eq(server.raw[-1], '{"type":"move","x":12,"y":4}', "a click on the window walks to it")
	s.tick = 5
	s.players[0].x = 12
	s.players[0].y = 4
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.tick == 5)
	await _pump(server, 3)
	t.check(main.hud.clothier.visible, "arriving opens the dye book")
	var iven_home: float = view.figure.rotation.y
	var to_fern: Vector3 = main.characters["Fern"].global_position - view.figure.global_position
	for i in 40:
		await t.process_frame
	var turned: float = absf(angle_difference(view.figure.rotation.y, iven_home))
	t.check(turned > 0.05 and absf(angle_difference(view.figure.rotation.y, atan2(to_fern.x, to_fern.z))) < absf(angle_difference(iven_home, atan2(to_fern.x, to_fern.z))), "Iven turns toward Fern at her window (%.2f rad)" % turned)
	var home_coat: Variant = (main.characters["Fern"].get_node("Gear") as GearView).part_color("Coat")
	mark = server.raw.size()
	(main.hud.clothier.find_child("Colour_madder", true, false).get_node("Action") as Button).pressed.emit()
	await _pump(server, 200, func() -> bool: return server.raw.size() > mark)
	t.eq(server.raw[-1], '{"type":"buy_dye","id":"madder"}', "buy request")
	s.tick = 6
	s.inventory = {"marks": 1}
	s.clothier.options[2].owned = true
	s.players[0].dye = "madder"
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.tick == 6)
	await _pump(server, 3)
	t.check(_logged(main, "Madder red is yours") and _logged(main, "You now wear Madder red"), "unlock and change are logged")
	var me: CharacterView = main.characters["Fern"]
	t.eq(me.dye, "madder", "Fern's coat takes the colour")
	var coat_found := false
	var body: MeshInstance3D = me._body
	for i in body.mesh.get_surface_count():
		var m := body.get_surface_override_material(i) as StandardMaterial3D
		if m != null and m.resource_name == "Coat":
			coat_found = m.albedo_color.is_equal_approx(Color(CharacterView.DYES.madder))
	t.check(coat_found, "the coat material is madder red")
	var gear: GearView = me.get_node("Gear")
	s.tick = 7
	s.players[0].gear = {"body": "reed_coat", "trinket": "badge"}
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.tick == 7)
	await _pump(server, 3)
	t.eq(gear.part_color("Coat"), Color("7c8a4a"), "a reed coat put on over madder shows")
	t.eq(gear.part_color("Cape"), Color(CharacterView.DYES.madder).darkened(0.36), "the mantle keeps madder under the reed coat")
	s.tick = 8
	s.players[0].dye = "home"
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.tick == 8)
	await _pump(server, 3)
	t.eq(gear.part_color("Coat"), Color("7c8a4a"), "changing back to home keeps the worn reed coat")
	s.tick = 9
	s.players[0].gear = {"trinket": "badge"}
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.tick == 9)
	await _pump(server, 3)
	t.eq(gear.part_color("Coat"), home_coat, "taking the coat off shows the villager's own colours, not madder")
	main.hud.clothier.hide()
	main.free()
	server.stop()


## DEV-037: Tamsin Rill serves from the Counting house window at (47, 11).
## The view, hover, click target and counter follow the trader the player
## chose, switch cleanly between traders, show an empty counter and pick up
## her extra orders when the server adds them.
func test_tamsin_window_in_the_scene() -> void:
	var server = MockServer.new()
	t.eq(server.start(), OK, "fixture listens")
	t.root.size = Vector2i(1600, 900)
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	main.config = ClientConfig.from_args(PackedStringArray(["--name=Fern", "--url=ws://127.0.0.1:%d/ws" % server.port]))
	t.root.add_child(main)
	t.check(await _pump(server, 400, func() -> bool: return server.received.size() >= 1), "hello sent")
	var s := MockServer.state(3, "Fern", 47, 8)
	s.map = {"width": 56, "height": 29, "region": "larkcross"}
	var blocked: Array = []
	for p: Vector2i in Grid.permanent_solids():
		blocked.append({"x": p.x, "y": p.y})
	s.blocked = blocked
	s.inventory = {"marks": 2, "board": 1}
	var nella := {"id": "nella", "name": "Nella Vey", "x": 8, "y": 4, "offers": [{"id": "reed_staff", "name": "Reedglass staff", "side": "buy", "price": 12}]}
	var counter := [{"id": "board", "name": "Alder board", "side": "sell", "price": 3},
		{"id": "rivets", "name": "Copper rivets", "side": "sell", "price": 3},
		{"id": "cloth", "name": "Sailcloth", "side": "sell", "price": 4}]
	var tamsin := {"id": "tamsin", "name": "Tamsin Rill", "x": 47, "y": 11, "offers": counter.duplicate(true)}
	s.merchant = nella
	s.other_merchants = [tamsin]
	server.send_all(s)
	await _pump(server, 300, func() -> bool: return main.state.has_state)
	await _pump(server, 3)
	var shop: ShopView = main.other_merchant_views.get("tamsin")
	t.check(shop != null and shop.tile == Vector2i(47, 11) and shop.facing == Vector2i(0, -1), "Tamsin gets a shop window facing the street")
	var aim := Grid.tile_to_world(Vector2i(47, 11)) + Vector3(0, 1.1, -0.45)
	t.check(shop.aim_point().is_equal_approx(aim), "her aim point is the shared test target (%s)" % shop.aim_point())
	t.check(main.state.blocked_tiles().has(Vector2i(47, 11)) and Grid.is_walkable(Vector2i(47, 10), main.state.blocked_tiles()), "her tile is solid; the service tile in front is open")
	var keeper: Node3D = shop.figure
	var at: Vector3 = keeper.global_position
	t.check(absf(at.x - 47.0) < 0.05 and at.z > 11.05 and at.z < 11.3, "she stands behind the counter, in front of the wall (%s)" % at)
	# The pentice, posts and counter stay out of the street.
	var reach := -INF
	var ground: float = main.world.height_at(47.0, 10.0)
	for mi: MeshInstance3D in main.world.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D and n.name.begins_with("Larkcross")):
		var verts: PackedVector3Array = mi.mesh.get_faces()
		for v in verts:
			var w: Vector3 = mi.global_transform * v
			if w.x > 45.5 and w.x < 49.5 and w.z < 11.0 and w.z > 9.0 and w.y < ground + 2.0 and w.y > ground + 0.05:
				reach = maxf(reach, -w.z)
	t.check(-reach >= 10.45, "nothing below head height stands past the block edge into (47, 10) (%.2f)" % -reach)
	t.eq(main.state.scenery.size(), 207, "the window adds no tile to the shared scenery")
	# From Codex's Market Street view, the window is picked, and its glint and tooltip follow.
	var rig: CameraRig = main.rig
	await _pump(server, 400, func() -> bool: return Vector2(rig.focus.x, rig.focus.z).distance_to(Vector2(47, 8)) < 0.1)
	rig._yaw_goal = 156.0
	rig._pitch_goal = 13.0
	rig._dist_goal = 4.4
	rig._apply(1.0)
	var occ: Occlusion = main.world.occlusion
	occ.update(rig.camera.global_position, occ.line_end(rig.camera, occ.villager))   # the camera stands in the inn block there: the inn fades
	var spot: Vector2 = rig.camera.unproject_position(aim)
	t.eq(main._merchant_at(spot), "tamsin", "the window is the target at %s" % spot)
	main._update_hover(spot)
	t.eq(main.hud._tooltip_label.text, "Trade with Tamsin Rill", "the hover names her")
	t.check(main.hud._tooltip.visible and shop._glint.visible, "tooltip shown and the service tile glints")
	# A click opens her counter: her own stock only, the same panel as Nella's.
	var trader: TraderPanel = main.hud.trader
	main._click(spot)
	t.check(trader.visible and trader.merchant_id == "tamsin", "the window opens Tamsin's counter")
	var said := func() -> String:
		var bubble: Node = shop.figure.get_node_or_null("SpeechBubble")
		return (bubble as SpeechBubble).text if bubble != null and not bubble.is_queued_for_deletion() else ""
	t.eq(said.call(), NpcLines.GREET.tamsin[0], "Tamsin greets you over the counter")
	t.check(trader.find_child("sell_board", true, false) != null and trader.find_child("buy_reed_staff", true, false) == null, "her offers, none of Nella's")
	t.check(trader.find_child("sell_plate", true, false) == null, "tower orders stay locked")
	var mark: int = server.raw.size()
	(trader.find_child("sell_board", true, false).get_node("Trade") as Button).pressed.emit()
	await _pump(server, 200, func() -> bool: return server.raw.size() > mark)
	t.eq(server.raw[-1], '{"type":"sell","id":"board"}', "the same sell order as at Nella's cart")
	# Snapshots keep the chosen trader: no jump back to Nella's stock. An
	# unrelated change to the satchel (another board, or a harvest on the way to the
	# counter) is no sale: only the server's receipt earns thanks.
	var satchel: Dictionary = s.inventory.duplicate()
	s.tick = 4
	s.inventory = satchel.merged({"board": int(satchel.get("board", 0)) + 1}, true)   # another board off the bench
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.tick == 4)
	t.eq(trader.merchant_id, "tamsin", "a snapshot keeps the counter on Tamsin")
	t.eq(said.call(), NpcLines.GREET.tamsin[0], "no thanks for an unrelated change to the satchel")
	s.tick = 5
	s.inventory = {"marks": 5, "board": 0, "wood": 2}
	s.merchant_receipt = {"merchant": "tamsin", "side": "sell", "item": "board", "price": 5, "tick": 5}
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.tick == 5)
	t.eq(said.call(), NpcLines.THANKS.tamsin[0], "thanks once the server's receipt arrives")
	s.erase("merchant_receipt")
	# The measure is done: the server adds her tower orders.
	s.tick = 6
	tamsin.offers = counter + [{"id": "plate", "name": "Ferry crest plate", "side": "sell", "price": 5},
		{"id": "chime", "name": "Reed chime", "side": "sell", "price": 9},
		{"id": "bellwork", "name": "Restored bell fitting", "side": "sell", "price": 22}]
	s.other_merchants = [tamsin]
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.tick == 6)
	t.check(trader.find_child("sell_bellwork", true, false) != null and trader.find_child("sell_plate", true, false) != null, "unlocked orders appear on the open counter")
	# An empty counter says so instead of showing a blank panel.
	s.tick = 7
	tamsin.offers = []
	s.other_merchants = [tamsin]
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.tick == 7)
	t.check(trader.visible and trader.find_child("EmptyStock", true, false) != null and trader.find_child("sell_board", true, false) == null, "an empty counter reads as empty")
	t.eq(int(main._npc_turn.get("thanks:tamsin", 0)), 1, "one receipt, one thanks, however many snapshots follow")
	# Switching to Nella shows only her stock.
	trader.open(main.state.merchant_by_id("nella"), main.state.inventory)
	t.check(trader.merchant_id == "nella" and trader.find_child("buy_reed_staff", true, false) != null and trader.find_child("EmptyStock", true, false) == null, "back at Nella, her stock and no stale note")
	# Tamsin leaves the snapshot: her view goes, and her counter closes if open.
	main._click(spot)
	t.eq(trader.merchant_id, "tamsin", "clicking her window switches the open counter back")
	t.eq(said.call(), NpcLines.THANKS.tamsin[0], "she does not greet again so soon")
	s.tick = 8
	s.other_merchants = []
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.tick == 8)
	await _pump(server, 2)
	t.check(not trader.visible and not main.other_merchant_views.has("tamsin") and main._merchant_at(spot) == "", "a vanished trader closes her counter and stops being a target")
	main.free()
	await t.process_frame
	server.stop()


## DEV-038: the bench lists all thirteen patterns, the four rare ones named
## and tinted apart from their common twins, and a worn rare piece shows in
## its slot with its effect.
func test_rare_patterns_on_the_bench() -> void:
	var hud := Hud.new()
	t.root.add_child(hud)
	await t.process_frame
	var rare := [
		{"id": "moon_pendant", "name": "Moon pendant", "slot": "amulet", "inputs": {"moon_glass": 1, "plate": 1}, "skill": "engraving", "level": 2, "xp": 35, "effect": "+2 Spark damage.", "x": 10, "y": 6, "steps": 9},
		{"id": "briar_boots", "name": "Briar boots", "slot": "boots", "inputs": {"heartwood": 1, "cloth": 1}, "skill": "carpentry", "level": 2, "xp": 40, "effect": "+4 starting health against monsters.", "x": 10, "y": 6, "steps": 10},
		{"id": "pearl_gloves", "name": "Pearl gloves", "slot": "gloves", "inputs": {"night_pearl": 1, "cloth": 1, "rivets": 1}, "skill": "crafting", "level": 3, "xp": 50, "effect": "+1 Quick and +2 Power damage.", "x": 10, "y": 6, "steps": 12},
		{"id": "star_cape", "name": "Starfall cape", "slot": "cape", "inputs": {"star_opal": 1, "chitin": 1, "cloth": 2}, "skill": "weaving", "level": 4, "xp": 65, "effect": "Take 1 less damage per unguarded pulse.", "x": 10, "y": 6, "steps": 14}]
	var recipes: Array = GEAR_RECIPES.duplicate(true)
	for k in 3:   # pad to the server's thirteen with plain rows
		recipes.append({"id": "extra%d" % k, "name": "Extra %d" % k, "slot": "head", "inputs": {"cloth": 1}, "skill": "weaving", "level": 1, "xp": 5, "effect": "", "x": 10, "y": 6, "steps": 8})
	recipes.append_array(rare)
	var panel := hud.gear_panel
	hud._show_pack_tab("Gear")
	(hud._root.find_child("CraftGearButton", true, false) as Button).pressed.emit()
	panel.refresh(recipes, {"moon_glass": 1, "plate": 1}, {"engraving": 2}, [])
	await t.process_frame
	var rows: Node = panel.find_child("Recipes", true, false)
	t.eq(rows.get_child_count(), 13, "thirteen patterns on the bench")
	t.check(Rect2(Vector2.ZERO, hud._root.size).encloses(panel.get_global_rect()), "the bench still fits on screen (%s)" % panel.get_global_rect())
	var moon: Node = rows.get_node("gear_moon_pendant")
	t.check(not (moon.find_child("Craft", true, false) as Button).disabled, "a held moon glass and plate make the pendant")
	t.check((moon.find_child("Materials", true, false) as Label).text.contains("Moon glass"), "the rare drop is named among its materials")
	for r: Dictionary in rare:
		var icon: Glyph = null
		for c in rows.get_node("gear_" + r.id).find_children("*", "Glyph", true, false):
			icon = c
			break
		t.check(icon != null and icon.modulate == Hud.TIER_TINTS[r.id] and icon.modulate != Color.WHITE, "%s has its own tint on the bench" % r.name)
	var scroll: ScrollContainer = panel.find_child("RecipeScroll", true, false)
	scroll.ensure_control_visible(rows.get_node("gear_star_cape"))
	await t.process_frame
	await t.process_frame
	t.check(scroll.get_global_rect().grow(1.0).encloses(rows.get_node("gear_star_cape").get_global_rect()), "the last pattern scrolls into view")
	panel.hide()
	hud.set_gear_catalog(recipes)
	hud.set_counts({"pearl_gloves": 1}, {})
	var sat: Control = hud._items_box.get_node("Item_pearl_gloves")
	t.check(sat.tooltip_text.contains("Pearl gloves") and sat.tooltip_text.contains("+2 Power") and sat.tooltip_text.contains("Click to equip"), "the satchel names it, its effect and that it can be worn")
	hud.set_equipment({"cape": "star_cape", "amulet": "moon_pendant", "boots": "briar_boots", "gloves": "pearl_gloves"})
	for pair: Array in [["Cape", "star_cape", "cape"], ["Amulet", "moon_pendant", "amulet"], ["Boots", "briar_boots", "boots"], ["Gloves", "pearl_gloves", "gloves"]]:
		var cell: Control = hud._gear_box.get_node(pair[0])
		var icon: Glyph = cell.find_child("Icon", true, false)
		t.check(icon.visible and icon.kind == pair[2] and icon.modulate == Hud.TIER_TINTS[pair[1]], "%s slot shows the tinted %s icon" % [pair[0], pair[2]])
		t.check(cell.tooltip_text.contains(Hud.ITEM_NAMES[pair[1]]), "%s slot names %s" % [pair[0], Hud.ITEM_NAMES[pair[1]]])
	hud.set_equipment({"cape": "wake_cape"})
	t.eq(hud._gear_box.get_node("Cape").find_child("Icon", true, false).modulate, Color.WHITE, "a common cape drops the tint")
	hud.free()


## DEV-040: the millrace trail and Iven's window follow the local journal
## entry from the snapshots, and nothing changes on a server without it.
func test_millrace_follows_the_journal_in_the_scene() -> void:
	var server = MockServer.new()
	t.eq(server.start(), OK, "fixture listens")
	t.root.size = Vector2i(1600, 900)
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	main.config = ClientConfig.from_args(PackedStringArray(["--name=Fern", "--url=ws://127.0.0.1:%d/ws" % server.port]))
	t.root.add_child(main)
	t.check(await _pump(server, 400, func() -> bool: return server.received.size() >= 1), "hello sent")
	var s := MockServer.state(4, "Fern", 10, 8)
	s.clothier = {"x": 12, "y": 4, "name": "Iven Pell", "options": [{"id": "home", "name": "Village colours", "price": 0, "owned": true}]}
	server.send_all(s)
	await _pump(server, 300, func() -> bool: return main.state.has_state)
	await _pump(server, 3)
	var trail: MillraceTrail = main.world.millrace
	t.check(trail.stage == "" and not trail.threads.visible and main.clothier_view.millrace_stage == "", "no story on the server: the trail stays bare")
	var steps := [[5, "active", 1, 0, 0, "open", "thread"], [6, "active", 1, 1, 0, "found", "den"], [7, "complete", 1, 1, 1, "done", "complete"]]
	for step: Array in steps:
		s.tick = step[0]
		s.quests = [{"id": "millrace", "title": "A Knock in the Millrace", "description": "d", "status": step[1], "requires": "colours", "rewards": {"fishing": 25},
			"objectives": [{"label": "Follow the blue thread upriver", "current": step[2], "required": 1}, {"label": "Find where the thread goes", "current": step[3], "required": 1}, {"label": "Drive off whatever lives there", "current": step[4], "required": 1}]}]
		server.send_all(s)
		await _pump(server, 200, func() -> bool: return main.state.tick == step[0])
		await _pump(server, 3)
		t.eq([trail.stage, main.clothier_view.millrace_stage], [step[5], step[5]], "tick %d: trail and window show %s" % [step[0], step[5]])
		main._npc_greeted.clear()
		main._open_dye_book()
		var said: SpeechBubble = main.clothier_view.figure.get_node_or_null("SpeechBubble")
		var spoken: String = NpcLines.millrace_key(main.state.quest("millrace"), MillraceTrail.is_night(float(main.state.world.get("minute", 720.0))))
		t.check(spoken == step[6] or spoken == step[6] + "_night", "tick %d: Iven speaks to the %s stage" % [step[0], step[6]])
		t.check(said != null and NpcLines.MILLRACE[spoken][0].begins_with(said.text), "tick %d: in Story's words (%s)" % [step[0], said.text if said != null else "silent"])
		main.hud.clothier.hide()
	t.check(trail.basket.visible and not trail.threads.visible and main.clothier_view._mended.visible and not main.clothier_view._stray.visible, "claimed: basket on the bank and the mended sill")
	main.free()
	server.stop()


## MOTION-14 with the server's players[].harvest_id: two villagers work the
## same tree and the node goes unready for both, but only the one the server
## names finishes with the completion pose. The other simply stops.
func test_only_the_named_harvester_settles() -> void:
	var server = MockServer.new()
	t.eq(server.start(), OK, "fixture listens")
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	main.config = ClientConfig.from_args(PackedStringArray(["--name=Fern", "--url=ws://127.0.0.1:%d/ws" % server.port]))
	t.root.add_child(main)
	t.check(await _pump(server, 400, func() -> bool: return server.received.size() >= 1), "hello sent")
	var s := MockServer.state(4, "Fern", 7, 8)
	s.players[0].action = "gather"
	s.players[0].gather = {"id": "t1", "skill": "woodcutting", "elapsed": 11, "steps": 12}
	s.players.append({"name": "Wren", "x": 6, "y": 7, "action": "gather", "gather": {"id": "t1", "skill": "woodcutting", "elapsed": 11, "steps": 12}})
	server.send_all(s)
	await _pump(server, 300, func() -> bool: return main.state.tick == 4)
	for i in 30:
		await t.process_frame
	s.tick = 5
	s.nodes[0].ready = false
	s.players[0].action = "idle"
	s.players[0].erase("gather")
	s.players[0].harvest_id = "t1"
	s.players[1].action = "idle"
	s.players[1].erase("gather")
	server.send_all(s)
	await _pump(server, 200, func() -> bool: return main.state.tick == 5)
	var fern: CharacterView = main.characters["Fern"]
	var wren: CharacterView = main.characters["Wren"]
	t.check(fern._finish_time < GatherMotion.FINISH, "Fern, named by the server, settles from her harvest (%.2f)" % fern._finish_time)
	t.check(wren._finish_time >= GatherMotion.FINISH, "Wren saw the same tree fall but was not named: no completion pose (%.2f)" % wren._finish_time)
	t.check(fern.harvest_node() == "" and wren.harvest_node() == "", "both confirmations are spent")
	main.free()
	server.stop()
