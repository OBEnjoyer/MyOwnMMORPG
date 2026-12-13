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
