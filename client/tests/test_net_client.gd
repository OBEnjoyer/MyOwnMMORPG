extends RefCounted

const MockServer := preload("res://tests/mock_ws_server.gd")

var t


func _pump(server, frames: int, until: Callable = Callable()) -> bool:
	for i in frames:
		server.poll()
		await t.process_frame
		if until.is_valid() and until.call():
			return true
	return false


func test_hello_state_intents_and_reconnect() -> void:
	var server = MockServer.new()
	t.eq(server.start(), OK, "mock server listens")
	var net := NetClient.new()
	t.root.add_child(net)
	var states: Array = []
	var statuses: Array = []
	net.state_received.connect(func(s: Dictionary) -> void: states.append(s))
	net.status_changed.connect(func(s: String, _d: String) -> void: statuses.append(s))
	net.start("ws://127.0.0.1:%d/ws" % server.port, "Fern")

	t.check(await _pump(server, 300, func() -> bool: return server.received.size() >= 1), "hello received")
	t.eq(server.received[0], {"type": "hello", "name": "Fern"}, "hello payload")

	server.send_all(MockServer.state(1, "Fern", 10, 8))
	t.check(await _pump(server, 200, func() -> bool: return states.size() >= 1), "state delivered")
	t.eq(states[0].players[0].x, 10, "state content")

	t.check(net.send_move(Vector2i(9, 8)), "move sent")
	t.check(net.send_gather("t1"), "gather sent")
	t.check(net.send_stop(), "stop sent")
	await _pump(server, 200, func() -> bool: return server.received.size() >= 4)
	t.eq(Array(server.raw.slice(1, 4)), ['{"type":"move","x":9,"y":8}', '{"type":"gather","id":"t1"}', '{"type":"stop"}'], "exact intent frames in order")

	# Malformed and binary frames are ignored without disconnecting.
	for ws in server.open_peers():
		ws.send_text("{not json")
		ws.put_packet(PackedByteArray([1, 2, 3]))
	await _pump(server, 30)
	t.check(net.is_open(), "still open after junk")
	t.check(net.dropped_messages >= 2, "junk counted")

	# Drop the connection: the client must back off, reconnect and re-hello.
	server.drop_all()
	t.check(await _pump(server, 300, func() -> bool: return statuses.has("waiting")), "noticed drop")
	t.check(await _pump(server, 600, func() -> bool: return server.received.filter(func(m: Dictionary) -> bool: return m.type == "hello").size() >= 2), "re-sent hello after reconnect")
	server.send_all(MockServer.state(1, "Fern", 11, 8, 2))
	t.check(await _pump(server, 200, func() -> bool: return states.size() >= 2), "state after reconnect")
	t.eq(net.failures, 0, "backoff reset after state")

	net.shutdown()
	net.queue_free()
	server.stop()


func test_offline_backoff_grows() -> void:
	var net := NetClient.new()
	t.root.add_child(net)
	net.start("ws://127.0.0.1:1/ws", "Fern")
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline and net.failures < 2:
		await t.process_frame
	t.check(net.failures >= 2, "retries while server is down")
	t.check(not net.send_move(Vector2i(1, 1)), "cannot send while offline")
	net.shutdown()
	net.queue_free()


# --- DEV-027 motion frames ------------------------------------------------

const SKY := {"id": "bellwater_1", "name": "Bellwater 1", "day": 1, "minute": 600.0, "day_seconds": 1440, "weather": "clear", "weather_until_tick": 400}
const OFFER := {"token": "tok123", "phase": "editing", "partner": "Wren", "revision": 2, "expires_tick": 300,
	"mine": {"id": "wood", "count": 2, "confirmed": false}, "theirs": {"id": "ore", "count": 3, "confirmed": false}}


static func _full(tick: int, x: int, ready := true, exchange := false) -> Dictionary:
	var s := MockServer.state(tick, "Fern", x, 8, 4)
	s.motion_supported = true
	s.exchanges_enabled = true
	s.world = SKY.duplicate()
	s.nodes[0].ready = ready
	if exchange:
		s.exchange = OFFER.duplicate(true)
	return s


static func _frame(base: int, x: int, minute := 601.0, you := "Fern") -> Dictionary:
	var sky := SKY.duplicate()
	sky.minute = minute
	return {"type": "motion", "v": 1, "you": you, "base": base, "tick": base + 1,
		"players": [{"name": you, "x": x, "y": 8, "action": "idle"}, {"name": "Wren", "x": 3, "y": 3, "action": "idle"}], "world": sky}


static func _motion_requests(server) -> Array:
	return server.received.filter(func(m: Dictionary) -> bool: return m.get("type") == "motion")


func _connect(server, states: Array) -> NetClient:
	var net := NetClient.new()
	t.root.add_child(net)
	net.state_received.connect(func(s: Dictionary) -> void: states.append(s))
	net.start("ws://127.0.0.1:%d/ws" % server.port, "Fern")
	await _pump(server, 300, func() -> bool: return server.received.size() >= 1)
	return net


func _deliver(server, states: Array, msg: Dictionary, frames := 200) -> bool:
	var before := states.size()
	server.send_all(msg)
	return await _pump(server, frames, func() -> bool: return states.size() > before)


func test_motion_frames_rebuild_full_states() -> void:
	var server = MockServer.new()
	t.eq(server.start(), OK, "mock server listens")
	var states: Array = []
	var net := await _connect(server, states)
	t.check(await _deliver(server, states, _full(1, 10)), "first full state")
	t.check(await _pump(server, 200, func() -> bool: return _motion_requests(server).size() >= 1), "motion requested after the first full state")
	t.eq(server.raw[-1], '{"type":"motion","enabled":true}', "exact opt-in frame")
	t.check(await _deliver(server, states, _full(2, 10)), "full state before any motion frame")
	await _pump(server, 5)
	t.eq(_motion_requests(server).size(), 1, "asked once per connection")

	t.check(await _deliver(server, states, _frame(2, 11)), "motion frame delivered as a state")
	var s: Dictionary = states[-1]
	t.eq([s.tick, s.players.size(), s.players[0].x, s.world.minute], [3, 2, 11, 601.0], "tick, players and world come from the frame")
	t.eq([s.inventory.wood, s.nodes[0].id, s.exchanges_enabled, s.motion_supported], [4, "t1", true, true], "everything else comes from the last full state")
	t.check(await _deliver(server, states, _frame(3, 12, 602.0)), "frames chain on rebuilt states")
	t.eq([states[-1].tick, states[-1].players[0].x], [4, 12], "second frame continues the first")
	var shorter := _frame(4, 12)
	shorter.players = [{"name": "Fern", "x": 12, "y": 8, "action": "idle"}]
	t.check(await _deliver(server, states, shorter), "Wren leaves")
	t.eq(states[-1].players.size(), 1, "the player list is replaced, never merged")

	# Regrowth: a full state carries the node change, frames keep it.
	t.check(await _deliver(server, states, _full(6, 12, false)), "full state: tree felled")
	t.check(await _deliver(server, states, _frame(6, 13)), "frame after the felling")
	t.check(not states[-1].nodes[0].ready, "a frame keeps the felled tree")
	t.check(await _deliver(server, states, _full(8, 13, true)), "full state: tree regrown")
	t.check(await _deliver(server, states, _frame(8, 14)), "frame after regrowth")
	t.check(states[-1].nodes[0].ready, "a frame keeps the regrown tree")

	# Exchange: an open offer survives frames; its absence in a full state ends it.
	t.check(await _deliver(server, states, _full(10, 14, true, true)), "full state with an open exchange")
	t.check(await _deliver(server, states, _frame(10, 15)), "frame during the exchange")
	t.eq(states[-1].get("exchange", {}).get("token", ""), "tok123", "the open exchange stays")
	t.check(await _deliver(server, states, _full(12, 15)), "full state without the exchange")
	t.check(await _deliver(server, states, _frame(12, 16)), "frame after it closed")
	t.check(not states[-1].has("exchange"), "a closed exchange never comes back from an old baseline")
	t.eq([net.motion_frames, net.motion_fallbacks, _motion_requests(server).size()], [7, 0, 1], "seven frames rebuilt, no fallback")
	net.shutdown()
	net.queue_free()
	server.stop()


func test_motion_falls_back_once_and_resets_on_reconnect() -> void:
	var server = MockServer.new()
	t.eq(server.start(), OK, "mock server listens")
	var states: Array = []
	var net := await _connect(server, states)
	t.check(await _deliver(server, states, _full(1, 10)), "first full state")
	await _pump(server, 200, func() -> bool: return _motion_requests(server).size() >= 1)
	t.check(not await _deliver(server, states, _frame(5, 11), 30), "a stale base is discarded")
	t.check(await _pump(server, 200, func() -> bool: return _motion_requests(server).size() >= 2), "the client asks for full states")
	t.eq(server.raw[-1], '{"type":"motion","enabled":false}', "exact fallback frame")
	t.check(not await _deliver(server, states, _frame(1, 11), 30), "a frame still in flight is dropped too")
	t.check(await _deliver(server, states, _full(7, 11)), "the next full state is used")
	await _pump(server, 10)
	t.eq(_motion_requests(server).size(), 2, "fallback asked once and motion stays off on this connection")
	t.eq([net.motion_enabled, net.motion_fallbacks], [false, 2], "two frames discarded")

	server.drop_all()
	t.check(await _pump(server, 600, func() -> bool: return server.received.filter(func(m: Dictionary) -> bool: return m.type == "hello").size() >= 2), "reconnected")
	t.check(not await _deliver(server, states, _frame(7, 12), 30), "the old connection's state is no baseline after reconnecting")
	server.drop_all()
	t.check(await _pump(server, 600, func() -> bool: return server.received.filter(func(m: Dictionary) -> bool: return m.type == "hello").size() >= 3), "reconnected again")
	t.check(await _deliver(server, states, _full(9, 12)), "full state on the new connection")
	t.check(await _pump(server, 200, func() -> bool: return _motion_requests(server).size() >= 3), "a new connection asks for motion again")
	t.eq(server.raw[-1], '{"type":"motion","enabled":true}', "opt-in on the new connection")
	t.check(not await _deliver(server, states, _frame(9, 13, 601.0, "Wren"), 30), "another identity's frame is discarded")
	await _pump(server, 200, func() -> bool: return _motion_requests(server).size() >= 4)
	t.eq(server.raw[-1], '{"type":"motion","enabled":false}', "identity mismatch falls back")
	net.shutdown()
	net.queue_free()
	server.stop()


func test_motion_rejects_malformed_frames_and_legacy_servers() -> void:
	var server = MockServer.new()
	t.eq(server.start(), OK, "mock server listens")
	var states: Array = []
	var net := await _connect(server, states)
	t.check(await _deliver(server, states, MockServer.state(1, "Fern", 10, 8)), "legacy full state")
	t.check(await _deliver(server, states, MockServer.state(2, "Fern", 11, 8)), "legacy full state again")
	t.eq(_motion_requests(server).size(), 0, "a server without motion_supported is never asked")
	t.check(not await _deliver(server, states, _frame(2, 12), 30), "an unrequested frame is ignored")
	net.shutdown()
	net.queue_free()
	for bad: Dictionary in [{"world": "noon"}, {"players": null}, {"tick": 9}, {"v": 2}, {"base": "3"}]:
		states.clear()
		server.received.clear()
		net = await _connect(server, states)
		await _deliver(server, states, _full(3, 10))
		await _pump(server, 200, func() -> bool: return _motion_requests(server).size() >= 1)
		var frame := _frame(3, 11)
		frame.merge(bad, true)
		t.check(not await _deliver(server, states, frame, 30), "malformed frame %s discarded" % [bad])
		t.check(await _pump(server, 200, func() -> bool: return _motion_requests(server).size() >= 2), "and the client falls back (%s)" % [bad])
		net.shutdown()
		net.queue_free()
	server.stop()
