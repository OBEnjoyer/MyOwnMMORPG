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
	t.eq((main.hud._counts["woodcutting"] as Label).text, "10 xp", "HUD xp")
	t.check(not main.characters.has("Oak"), "departed peer removed")
	t.check(not main.node_views.has("r1"), "missing node removed")

	main.queue_free()
	await t.process_frame
	server.stop()
