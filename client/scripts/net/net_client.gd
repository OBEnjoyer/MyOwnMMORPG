class_name NetClient
extends Node
## WebSocket connection to the authoritative server with automatic reconnect.
## Sends hello on every (re)connect; the next state snapshot rebuilds the view.

signal status_changed(status: String, detail: String)
signal state_received(state: Dictionary)
signal server_error(code: String, message: String)
signal chat_received(channel: String, from: String, text: String)

enum Status { IDLE, CONNECTING, OPEN, WAITING }

const BACKOFF := [0.5, 1.0, 2.0, 4.0, 8.0]
const CONNECT_TIMEOUT := 5.0

var url := ""
var player_name := ""
var status: Status = Status.IDLE
var auto_reconnect := true
var failures := 0
var retry_in := 0.0
var dropped_messages := 0
# DEV-027 motion frames, kept per connection and cleared on every new one.
var motion_enabled := false   # this connection asked for motion frames
var motion_frames := 0        # frames rebuilt into full states (diagnostics)
var motion_fallbacks := 0     # frames discarded, after which full states resume
var _motion_off := false      # declined after a bad frame, until the next connection
var _baseline := {}           # raw object of the last full or rebuilt state

var _ws: WebSocketPeer
var _timeout := 0.0


func start(p_url: String, p_name: String) -> void:
	url = p_url
	player_name = p_name
	auto_reconnect = true
	failures = 0
	_open()


## Account mode: carry on over the verified socket AccountGate signed in on.
## No hello and no automatic reconnect; reconnecting would need the password
## again, so a drop returns the player to manual sign-in.
func adopt(ws: WebSocketPeer, p_url: String, you: String, first_state: Dictionary) -> void:
	_ws = ws
	url = p_url
	player_name = you
	auto_reconnect = false
	failures = 0
	_reset_motion()   # an account transition starts a new baseline
	status = Status.OPEN
	status_changed.emit("open", url)
	state_received.emit(first_state)


func shutdown() -> void:
	auto_reconnect = false
	if _ws != null:
		_ws.close(1000, "client exit")
	_reset_motion()
	status = Status.IDLE


func is_open() -> bool:
	return status == Status.OPEN


func send_step(step: Vector2i) -> bool:
	if absi(step.x) + absi(step.y) != 1:
		return false
	return _send(Protocol.encode_step(step))


func send_run(enabled: bool) -> bool:
	return _send(Protocol.encode_run(enabled))


func send_chat(channel: String, text: String) -> bool:
	var clean := ChatPanel.clean(text).left(Protocol.CHAT_MAX)
	if not channel in ["local", "global"] or clean == "":
		return false
	return _send(Protocol.encode_chat(channel, clean))


func send_friend(add: bool, friend_name: String) -> bool:
	if not Protocol.is_valid_name(friend_name):
		return false
	return _send(Protocol.encode_friend("friend_add" if add else "friend_remove", friend_name))


func send_move(tile: Vector2i) -> bool:
	return _send(Protocol.encode_move(tile))


func send_gather(node_id: String) -> bool:
	return _send(Protocol.encode_gather(node_id))


func send_stop() -> bool:
	return _send(Protocol.encode_stop())


func send_guard() -> bool:
	return _send(Protocol.encode_guard())


## Only the intent and server-issued identifier are sent.
func send_intent(kind: String, id: String) -> bool:
	if not kind in ["accept", "complete", "fish", "forage", "craft", "equip", "unequip", "challenge", "contribute", "engage", "technique", "event_accept", "event_dismiss", "buy", "sell", "buy_dye", "wear_dye"]:
		return false
	return _send(Protocol.encode_id_intent(kind, id))


## A strongbox transfer (DEV-008). The server checks the tile, stock and
## revision; only well-formed requests leave the client.
func send_bank(kind: String, id: String, count: int, revision: int) -> bool:
	if not kind in ["deposit", "withdraw"] or id == "" or id.length() > 32 or count < 1 or count > 9999 or revision < 0:
		return false
	return _send(Protocol.encode_bank(kind, id, count, revision))


func send_deposit_all(revision: int) -> bool:
	if revision < 0:
		return false
	return _send(Protocol.encode_deposit_all(revision))


## DEV-008 exchange. Every message names the open exchange by its token; the
## server checks neighbours, stock and revisions.
func send_exchange_invite(player_name: String) -> bool:
	if not Protocol.is_valid_name(player_name):
		return false
	return _send(Protocol.encode_exchange_invite(player_name))


func send_exchange(kind: String, token: String) -> bool:
	if not kind in ["exchange_join", "exchange_cancel"] or not _valid_token(token):
		return false
	return _send(Protocol.encode_exchange_token(kind, token))


func send_exchange_offer(token: String, revision: int, id: String, count: int) -> bool:
	if not _valid_token(token) or revision < 0 or id == "" or id.length() > 32 or count < 1 or count > 9999:
		return false
	return _send(Protocol.encode_exchange_offer(token, revision, id, count))


func send_exchange_confirm(token: String, revision: int) -> bool:
	if not _valid_token(token) or revision < 0:
		return false
	return _send(Protocol.encode_exchange_confirm(token, revision))


static func _valid_token(token: String) -> bool:
	return not token.is_empty() and token.length() <= 64


func _process(delta: float) -> void:
	match status:
		Status.WAITING:
			retry_in -= delta
			if retry_in <= 0.0:
				_open()
		Status.CONNECTING, Status.OPEN:
			_poll(delta)


func _open() -> void:
	_reset_motion()   # a reconnect starts a new baseline
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = Protocol.MAX_MESSAGE_BYTES * 2
	_ws.max_queued_packets = 256
	var err := _ws.connect_to_url(url)
	if err != OK:
		_schedule_retry("could not connect (error %d)" % err)
		return
	status = Status.CONNECTING
	_timeout = CONNECT_TIMEOUT
	status_changed.emit("connecting", url)


func _poll(delta: float) -> void:
	_ws.poll()
	match _ws.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if status == Status.CONNECTING:
				status = Status.OPEN
				_send(Protocol.encode_hello(player_name))
				status_changed.emit("open", url)
			while status == Status.OPEN and _ws.get_available_packet_count() > 0:
				var packet := _ws.get_packet()
				if not _ws.was_string_packet():
					dropped_messages += 1
					continue
				_handle(packet.get_string_from_utf8())
		WebSocketPeer.STATE_CONNECTING:
			_timeout -= delta
			if _timeout <= 0.0:
				_ws.close()
				_schedule_retry("connection timed out")
		WebSocketPeer.STATE_CLOSED:
			var code := _ws.get_close_code()
			var reason := _ws.get_close_reason()
			var detail := "connection closed" if code < 0 else "closed (%d%s)" % [code, "" if reason == "" else ": " + reason]
			_schedule_retry(detail)


func _handle(text: String) -> void:
	var decoded := Protocol.decode(text)
	if not decoded.ok:
		dropped_messages += 1
		push_warning("Ignored server message: %s" % decoded.reason)
		return
	var raw: Dictionary = decoded.data
	var motion: bool = raw.get("type") == "motion"
	if motion:
		raw = Protocol.rebuild_motion(_baseline, raw) if motion_enabled else {}
		if raw.is_empty():
			_motion_fallback("motion frame does not continue the last state")
			return
	var msg := Protocol.parse_object(raw)
	if not msg.ok:
		if motion:
			_motion_fallback("rebuilt motion state is invalid: %s" % msg.reason)
			return
		dropped_messages += 1
		push_warning("Ignored server message: %s" % msg.reason)
		return
	match msg.type:
		"state":
			failures = 0
			if motion:
				motion_frames += 1
			_keep_baseline(raw, msg.state)
			state_received.emit(msg.state)
		"error":
			server_error.emit(msg.code, msg.message)
		"chat":
			chat_received.emit(msg.channel, msg.from, msg.text)


## Keeps the raw state a motion frame may continue, and asks once per
## connection for motion frames when the server offers them. Legacy servers
## (no motion_supported) never get the request and keep sending full states.
func _keep_baseline(raw: Dictionary, state: Dictionary) -> void:
	if _motion_off or not state.get("motion_supported", false):
		_baseline = {}
		return
	_baseline = raw
	if not motion_enabled:
		motion_enabled = _send(Protocol.encode_motion(true))


## A motion frame that does not continue the baseline is discarded. The
## client asks once for full states and waits for the next one; frames
## already in flight are dropped without asking again. Motion stays off
## until the next connection, so a mismatch can never repeat in a loop.
func _motion_fallback(reason: String) -> void:
	dropped_messages += 1
	motion_fallbacks += 1
	_baseline = {}
	if motion_enabled:
		motion_enabled = false
		_send(Protocol.encode_motion(false))
		push_warning("Motion stream off: %s" % reason)
	_motion_off = true


func _reset_motion() -> void:
	motion_enabled = false
	_motion_off = false
	_baseline = {}


func _schedule_retry(detail: String) -> void:
	if not auto_reconnect:
		status = Status.IDLE
		status_changed.emit("offline", detail)
		return
	retry_in = BACKOFF[mini(failures, BACKOFF.size() - 1)]
	failures += 1
	status = Status.WAITING
	status_changed.emit("waiting", detail)


func _send(text: String) -> bool:
	if status != Status.OPEN or _ws == null:
		return false
	return _ws.send_text(text) == OK
