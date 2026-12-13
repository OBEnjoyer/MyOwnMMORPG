extends RefCounted
## Test fixture only: a tiny local WebSocket peer that records client intents
## and replies with scripted messages. It has no game rules.

var tcp := TCPServer.new()
var peers: Array[WebSocketPeer] = []
var received: Array = []   # parsed JSON dictionaries
var raw: PackedStringArray = []  # exact text frames as sent by the client
var origins: PackedStringArray = []
var port := 0


func start() -> int:
	var err := tcp.listen(0, "127.0.0.1")
	port = tcp.get_local_port()
	return err


func poll() -> void:
	while tcp.is_connection_available():
		var ws := WebSocketPeer.new()
		ws.accept_stream(tcp.take_connection())
		peers.append(ws)
	for ws in peers:
		ws.poll()
		while ws.get_ready_state() == WebSocketPeer.STATE_OPEN and ws.get_available_packet_count() > 0:
			var text := ws.get_packet().get_string_from_utf8()
			raw.append(text)
			var data: Variant = JSON.parse_string(text)
			if data is Dictionary:
				received.append(data)


func open_peers() -> Array[WebSocketPeer]:
	return peers.filter(func(p: WebSocketPeer) -> bool: return p.get_ready_state() == WebSocketPeer.STATE_OPEN)


func send_all(msg: Dictionary) -> void:
	for ws in open_peers():
		ws.send_text(JSON.stringify(msg))


func drop_all() -> void:
	for ws in peers:
		ws.close(1001, "test drop")
	for i in 10:
		for ws in peers:
			ws.poll()


func stop() -> void:
	drop_all()
	peers.clear()
	tcp.stop()


static func state(tick: int, you: String, x: int, y: int, wood: int = 0) -> Dictionary:
	return {
		"type": "state", "v": 1, "tick": tick, "you": you,
		"players": [{"name": you, "x": x, "y": y, "action": "idle"}],
		"nodes": [{"id": "t1", "kind": "tree", "x": 7, "y": 7, "ready": true}],
		"inventory": {"wood": wood, "ore": 0}, "xp": {"woodcutting": wood * 10, "mining": 0},
	}
