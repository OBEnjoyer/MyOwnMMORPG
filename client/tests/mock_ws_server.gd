extends RefCounted
## Test fixture only: a tiny local WebSocket peer that records client intents
## and replies with scripted messages. It has no game rules.

var tcp := TCPServer.new()
var peers: Array[WebSocketPeer] = []
var received: Array = []   # parsed JSON dictionaries
var raw: PackedStringArray = []  # exact text frames as sent by the client
var origins: PackedStringArray = []
var port := 0
var tls_options: TLSOptions   # set by start_tls: an encrypted loopback fixture
var _handshakes: Array[StreamPeerTLS] = []


func start() -> int:
	var err := tcp.listen(0, "127.0.0.1")
	port = tcp.get_local_port()
	return err


## Loopback WSS with a test certificate made in memory by the test.
func start_tls(options: TLSOptions) -> int:
	tls_options = options
	return start()


func poll() -> void:
	while tcp.is_connection_available():
		if tls_options != null:
			var tls := StreamPeerTLS.new()
			if tls.accept_stream(tcp.take_connection(), tls_options) == OK:
				_handshakes.append(tls)
			continue
		var ws := WebSocketPeer.new()
		ws.accept_stream(tcp.take_connection())
		peers.append(ws)
	for tls in _handshakes.duplicate():
		tls.poll()
		if tls.get_status() == StreamPeerTLS.STATUS_CONNECTED:
			_handshakes.erase(tls)
			var ws := WebSocketPeer.new()
			ws.accept_stream(tls)
			ws.set_meta("tls", tls)
			peers.append(ws)
		elif tls.get_status() != StreamPeerTLS.STATUS_HANDSHAKING:
			_handshakes.erase(tls)   # the client refused the certificate
	for ws: WebSocketPeer in peers.duplicate():
		var stream: Variant = ws.get_meta("tls") if ws.has_meta("tls") else null
		if stream != null and (stream as StreamPeerTLS).get_status() != StreamPeerTLS.STATUS_CONNECTED:
			peers.erase(ws)   # the encrypted stream is gone; polling it would only error
			continue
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
			if _alive(ws):
				ws.poll()


func _alive(ws: WebSocketPeer) -> bool:
	var stream: Variant = ws.get_meta("tls") if ws.has_meta("tls") else null
	return stream == null or (stream as StreamPeerTLS).get_status() == StreamPeerTLS.STATUS_CONNECTED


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
