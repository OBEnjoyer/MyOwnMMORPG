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
	main.hud.journal.update_quests(main.state.quests, {})
	await _pump(server, 2)
	var btn: Button = main.hud.journal.action_button()
	t.check(btn != null and not btn.disabled, "accept button enabled")
	var before: int = server.raw.size()
	btn.pressed.emit()
	await _pump(server, 2)
	var again: Button = main.hud.journal.action_button()
	t.check(again == null or again.disabled, "button disabled while waiting for the server")
	await _pump(server, 100, func() -> bool: return server.raw.size() > before)
	t.eq(server.raw[-1], '{"type":"accept","id":"frame"}', "accept intent sent")
	main.hud.journal.selected = "old"
	main.hud.journal.update_quests(main.state.quests, {})
	await _pump(server, 2)
	t.check(main.hud.journal.action_button() == null, "completed quest has no action button")
	main._request_activity(main.activity_views["pool"])
	await _pump(server, 100, func() -> bool: return server.raw[-1].contains("fish"))
	t.eq(server.raw[-1], '{"type":"fish","id":"pool"}', "fish intent sent")

	main.queue_free()
	await t.process_frame
	server.stop()
