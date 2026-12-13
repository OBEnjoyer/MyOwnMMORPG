extends RefCounted
## Boots the real main scene against the local test fixture and checks that
## authoritative state becomes world objects, HUD values and click intents.

const MockServer := preload("res://tests/mock_ws_server.gd")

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
	main.hud.journal.selected = "frame"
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
	main.hud._fit_satchel()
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
	main.hud.journal.selected = "old"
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

	main.queue_free()
	await t.process_frame
	server.stop()
