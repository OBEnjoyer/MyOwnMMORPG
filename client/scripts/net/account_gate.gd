class_name AccountGate
extends Node
## The only path that may carry a password (account pilot, docs/account-pilot.md).
##
## 1. open() refuses anything but wss:// and verifies the server certificate
##    against the expected host with a trusted chain (TLSOptions.client, never
##    the unsafe variant). A failed handshake simply closes: fail closed.
## 2. Over that socket it sends one availability probe and requires mode
##    "account", auth_available true and the world bellwater_1. A server
##    message alone never establishes trust; it only counts on a verified socket.
## 3. Only then is it READY, and only then may submit() send exactly
##    {type, world, username, password}. Nothing is stored: the caller clears
##    its field, and the gate keeps no copy. A rejection closes the socket;
##    the next attempt starts again from a fresh, verified connection.
## 4. The first state confirms entry and the open socket is handed to NetClient.

signal ready_for_credentials()
signal refused(reason: String)
signal rejected(reason: String)
signal entered(you: String, ws: WebSocketPeer, first_state: Dictionary)

enum Status { IDLE, CONNECTING, PROBING, READY, SUBMITTED, ENTERED, REFUSED }

const CONNECT_TIMEOUT := 6.0
const PROBE_TIMEOUT := 5.0
const ANSWER_TIMEOUT := 20.0
const READY_LIMIT := 80.0   # the server allows 90 s after the probe; re-verify before then

var status: Status = Status.IDLE
var url := ""
var expected_host := ""
var message := ""
var _ca: X509Certificate
var _ws: WebSocketPeer
var _timer := 0.0


## Host part of a ws/wss URL, lower case, without port or brackets.
static func host_of(address: String) -> String:
	var rest := address.substr(address.find("://") + 3) if address.contains("://") else address
	for cut: String in ["/", "?", "#"]:
		if rest.contains(cut):
			rest = rest.left(rest.find(cut))
	if rest.begins_with("["):
		return rest.substr(1, rest.find("]") - 1).to_lower()
	if rest.contains(":"):
		rest = rest.left(rest.rfind(":"))
	return rest.to_lower()


## Starts a verified connection. ca: the trusted chain for a QA harness, or
## null for the system store. Returns false (and emits refused) when the
## address is not an encrypted endpoint.
func open(p_url: String, p_expected_host: String = "", ca: X509Certificate = null) -> bool:
	close()
	url = p_url.strip_edges()
	expected_host = p_expected_host.strip_edges().to_lower()
	if expected_host == "":
		expected_host = host_of(url)
	_ca = ca
	if not url.to_lower().begins_with("wss://") or host_of(url) == "" or expected_host == "":
		_refuse("Accounts need an encrypted (wss) server address.")
		return false
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = Protocol.MAX_MESSAGE_BYTES * 2
	var tls := TLSOptions.client(_ca, expected_host)
	if _ws.connect_to_url(url, tls) != OK:
		_refuse("Could not open a secure connection.")
		return false
	status = Status.CONNECTING
	_timer = CONNECT_TIMEOUT
	message = "Checking the secure connection\u2026"
	return true


## Sends a sign-in (login) or account creation (register). Only while READY.
func submit(kind: String, username: String, password: String) -> bool:
	if status != Status.READY or not kind in ["login", "register"]:
		return false
	if not Protocol.is_valid_name(username) or not Protocol.is_valid_password(password):
		return false
	if _ws.send_text(Protocol.encode_credentials(kind, Protocol.ACCOUNT_WORLD, username, password)) != OK:
		_refuse("The secure connection was lost.")
		return false
	status = Status.SUBMITTED
	_timer = ANSWER_TIMEOUT
	message = "Signing in\u2026" if kind == "login" else "Creating your account\u2026"
	return true


func close() -> void:
	if _ws != null and status != Status.ENTERED:
		_ws.close(1000, "account gate closed")
	_ws = null
	if status != Status.REFUSED:
		status = Status.IDLE


func is_ready() -> bool:
	return status == Status.READY


func _process(delta: float) -> void:
	if _ws == null or status in [Status.IDLE, Status.REFUSED, Status.ENTERED]:
		return
	_ws.poll()
	var ready_state := _ws.get_ready_state()
	if ready_state == WebSocketPeer.STATE_CLOSED or ready_state == WebSocketPeer.STATE_CLOSING:
		if status == Status.SUBMITTED:
			_reject("Sign-in failed. Check your name and password.")
		elif status == Status.READY:
			_refuse("The secure connection closed. Try again.")
		else:
			_refuse("Could not verify a secure connection to %s." % expected_host)
		return
	_timer -= delta
	if status == Status.CONNECTING:
		if ready_state == WebSocketPeer.STATE_OPEN:
			_ws.send_text(Protocol.encode_availability())
			status = Status.PROBING
			_timer = PROBE_TIMEOUT
		elif _timer <= 0.0:
			_refuse("Could not verify a secure connection to %s." % expected_host)
		return
	while _ws != null and _ws.get_available_packet_count() > 0:
		var packet := _ws.get_packet()
		if not _ws.was_string_packet():
			continue
		_handle(Protocol.parse(packet.get_string_from_utf8()))
	if _ws == null:
		return
	if status == Status.READY and _timer <= 0.0:
		open(url, expected_host, _ca)   # re-verify quietly before the server's 90 s limit
	elif status in [Status.PROBING, Status.SUBMITTED] and _timer <= 0.0:
		_refuse("The server did not answer in time.")


func _handle(msg: Dictionary) -> void:
	if not msg.get("ok", false):
		return
	match status:
		Status.PROBING:
			if msg.type != "availability":
				_refuse("Unexpected reply from the server.")
				return
			var world_ok := false
			for w: Dictionary in msg.worlds:
				world_ok = world_ok or w.id == Protocol.ACCOUNT_WORLD
			if msg.mode != "account" or not msg.auth_available or not world_ok:
				_refuse("This server does not offer accounts for Bellwater 1.")
				return
			status = Status.READY
			_timer = READY_LIMIT
			message = "Secure connection verified."
			ready_for_credentials.emit()
		Status.SUBMITTED:
			if msg.type == "state":
				status = Status.ENTERED
				message = ""
				var ws := _ws
				_ws = null
				entered.emit(str(msg.state.you), ws, msg.state)
			elif msg.type == "error":
				_reject("Sign-in failed. Check your name and password." if msg.code == "auth" else "The server refused the request.")


func _refuse(reason: String) -> void:
	if _ws != null:
		_ws.close(1000, "refused")
	_ws = null
	status = Status.REFUSED
	message = reason
	refused.emit(reason)


func _reject(reason: String) -> void:
	if _ws != null:
		_ws.close(1000, "rejected")
	_ws = null
	status = Status.IDLE
	message = reason
	rejected.emit(reason)
