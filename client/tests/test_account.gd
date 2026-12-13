extends RefCounted
## Account sign-in (docs/account-pilot.md) against an encrypted loopback
## fixture with throwaway certificates generated in memory. No credential is
## real, nothing is saved, and the fixture listens on 127.0.0.1 only.

const MockServer := preload("res://tests/mock_ws_server.gd")
const PASS := "a long pass phrase 1"   # test input only

var t
var _key: CryptoKey
var _cert: X509Certificate
var _other: X509Certificate


func _certs() -> void:
	if _cert != null:
		return
	var crypto := Crypto.new()
	_key = crypto.generate_rsa(2048)
	_cert = crypto.generate_self_signed_certificate(_key, "CN=localhost,O=Bellwater QA,C=US")
	_other = crypto.generate_self_signed_certificate(crypto.generate_rsa(2048), "CN=localhost,O=Somebody else,C=US")


func _server() -> Variant:
	_certs()
	var server = MockServer.new()
	t.eq(server.start_tls(TLSOptions.server(_key, _cert)), OK, "TLS fixture listens on loopback")
	return server


func _pump(server, frames: int, until: Callable = Callable()) -> bool:
	for i in frames:
		server.poll()
		await t.process_frame
		if until.is_valid() and until.call():
			return true
	return false


func _url(server) -> String:
	return "wss://127.0.0.1:%d/ws" % server.port


func test_config_never_takes_secrets() -> void:
	var cfg := ClientConfig.from_args(PackedStringArray(["--account=ws://127.0.0.1:9/ws", "--password=" + PASS]))
	t.eq(cfg.account_url, "", "plain ws is never an account server")
	var joined := " ".join(cfg.warnings)
	t.check(joined.contains("wss") and joined.contains("never accepted"), "warnings explain the refusals")
	t.check(not joined.contains(PASS), "a password on the command line is never echoed")
	cfg = ClientConfig.from_args(PackedStringArray([PASS]))
	t.check(cfg.warnings.size() == 1 and not cfg.warnings[0].contains(PASS), "a stray argument is reported without its text")
	cfg = ClientConfig.from_args(PackedStringArray(["--account=wss://127.0.0.1:9/ws", "--account-host=localhost", "--account-ca=qa.crt"]))
	t.eq([cfg.account_url, cfg.account_host, cfg.account_ca], ["wss://127.0.0.1:9/ws", "localhost", "qa.crt"], "account options parsed")
	t.eq(AccountGate.host_of("wss://[::1]:8443/ws"), "::1", "IPv6 host")
	t.eq(AccountGate.host_of("wss://Bellwater.Example:443/ws?x=1"), "bellwater.example", "host without port or query")


func test_gate_fails_closed() -> void:
	var seen_before: int = t.allow_errors(["TLS handshake error"])   # provoked on purpose below
	var gate := AccountGate.new()
	t.root.add_child(gate)
	t.check(not gate.open("ws://127.0.0.1:9/ws") and gate.status == AccountGate.Status.REFUSED, "plain ws refused before connecting")
	var server = _server()
	# A certificate the client does not trust.
	gate.open(_url(server), "localhost", _other)
	await _pump(server, 300, func() -> bool: return gate.status == AccountGate.Status.REFUSED)
	t.check(gate.status == AccountGate.Status.REFUSED, "untrusted certificate refused")
	# The right certificate, but not for the host we expect.
	gate.open(_url(server), "bellwater.example", _cert)
	await _pump(server, 300, func() -> bool: return gate.status == AccountGate.Status.REFUSED)
	t.check(gate.status == AccountGate.Status.REFUSED, "certificate for another host refused")
	t.check(t.allow_errors(["TLS handshake error"]) > seen_before, "the TLS layer itself rejected the handshakes")
	await _pump(server, 10)
	t.eq(server.raw.size(), 0, "nothing at all was sent over an unverified socket")
	# Verified, but the server is a local name-only village.
	gate.open(_url(server), "localhost", _cert)
	await _pump(server, 300, func() -> bool: return server.received.size() >= 1)
	t.eq(server.raw[0], '{"type":"availability"}', "one availability probe after the handshake")
	server.send_all({"type": "availability", "mode": "local", "auth_available": false, "worlds": [{"id": "bellwater_1", "name": "Bellwater 1"}]})
	await _pump(server, 200, func() -> bool: return gate.status == AccountGate.Status.REFUSED)
	t.check(gate.status == AccountGate.Status.REFUSED and not gate.submit("login", "Fern", PASS), "local mode never asks for a password")
	t.eq(server.raw.size(), 1, "no credentials were sent")
	gate.free()
	server.stop()


func test_sign_in_panel_flow() -> void:
	var server = _server()
	var panel := AccountPanel.new()
	t.root.add_child(panel)
	var entries: Array = []
	panel.entered.connect(func(you: String, ws: WebSocketPeer, first: Dictionary) -> void: entries.append([you, ws, first]))
	panel.start(_url(server), "localhost", _cert)
	t.check(not panel.form.visible and panel.sign_in.disabled and panel.create.disabled, "no fields or choices before verification")
	await _pump(server, 300, func() -> bool: return server.received.size() >= 1)
	server.send_all({"type": "availability", "mode": "account", "auth_available": true, "worlds": [{"id": "bellwater_1", "name": "Bellwater 1"}]})
	await _pump(server, 200, func() -> bool: return panel.gate.is_ready())
	t.check(not panel.sign_in.disabled and not panel.create.disabled, "choices open once verified")
	t.check(not panel.sign_in.button_pressed and not panel.create.button_pressed and not panel.form.visible, "nothing preselected: an explicit choice is required")
	panel.create.pressed.emit()
	t.check(panel.form.visible and panel.confirm.visible and panel.password.secret, "create shows name, secret password and confirmation")
	panel.username.text = "Fern"
	panel.password.text = PASS
	panel.confirm.text = PASS + "x"
	panel.submit.pressed.emit()
	t.check(panel.hint.text.contains("do not match"), "mismatched confirmation caught locally")
	panel.password.text = "short"
	panel.confirm.text = "short"
	panel.submit.pressed.emit()
	t.check(panel.hint.text.contains("15 to 128"), "short password caught locally")
	await _pump(server, 5)
	t.eq(server.raw.size(), 1, "nothing sent for invalid input")
	panel.password.text = PASS
	panel.confirm.text = PASS
	panel.submit.pressed.emit()
	t.eq([panel.password.text, panel.confirm.text], ["", ""], "password fields cleared the moment they are sent")
	await _pump(server, 200, func() -> bool: return server.raw.size() >= 2)
	t.eq(JSON.parse_string(server.raw[1]), {"type": "register", "world": "bellwater_1", "username": "Fern", "password": PASS}, "exactly type, world, username and password")
	server.send_all({"type": "error", "code": "auth", "message": "rejected"})
	server.drop_all()
	await _pump(server, 300, func() -> bool: return server.raw.size() >= 3)
	t.check(panel.status.text.contains("Sign-in failed") or panel.gate.status == AccountGate.Status.CONNECTING or panel.gate.status == AccountGate.Status.PROBING, "a rejection is reported generically")
	t.eq(server.raw[2], '{"type":"availability"}', "the next attempt re-verifies on a fresh connection")
	server.send_all({"type": "availability", "mode": "account", "auth_available": true, "worlds": [{"id": "bellwater_1", "name": "Bellwater 1"}]})
	await _pump(server, 200, func() -> bool: return panel.gate.is_ready())
	panel.sign_in.pressed.emit()
	t.check(not panel.confirm.visible and panel.submit.text == "Sign in", "sign in asks for no confirmation")
	panel.password.text = PASS
	panel.submit.pressed.emit()
	await _pump(server, 200, func() -> bool: return server.raw.size() >= 4)
	t.eq(JSON.parse_string(server.raw[3]).type, "login", "sign-in request sent")
	server.send_all(MockServer.state(1, "Fern", 10, 8))
	await _pump(server, 200, func() -> bool: return entries.size() == 1)
	t.check(entries.size() == 1 and entries[0][0] == "Fern" and entries[0][2].tick == 1, "the first state confirms entry")
	panel.free()
	server.stop()


func test_main_signs_in_and_never_reconnects_alone() -> void:
	var server = _server()
	var ca_path := OS.get_temp_dir().path_join("bellwater_qa_%d.crt" % Time.get_ticks_usec())
	t.eq(_cert.save(ca_path), OK, "test certificate written to the temp folder")
	t.root.size = Vector2i(1600, 900)
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	main.config = ClientConfig.from_args(PackedStringArray(["--account=" + _url(server), "--account-host=localhost", "--account-ca=" + ca_path]))
	t.root.add_child(main)
	DirAccess.remove_absolute(ca_path)   # loaded once at start; nothing left behind
	t.check(not FileAccess.file_exists(ca_path), "test certificate removed after loading")
	t.check(main.account != null and not main.hud.visible and main.welcome == null, "account build opens sign-in, not the local selector")
	await _pump(server, 300, func() -> bool: return server.received.size() >= 1)
	t.eq(server.raw[0], '{"type":"availability"}', "probe first, never hello")
	server.send_all({"type": "availability", "mode": "account", "auth_available": true, "worlds": [{"id": "bellwater_1", "name": "Bellwater 1"}]})
	await _pump(server, 200, func() -> bool: return main.account.gate.is_ready())
	main.account.sign_in.pressed.emit()
	main.account.username.text = "Fern"
	main.account.password.text = PASS
	main.account.submit.pressed.emit()
	await _pump(server, 200, func() -> bool: return server.raw.size() >= 2)
	server.send_all(MockServer.state(4, "Fern", 10, 8))
	await _pump(server, 200, func() -> bool: return main.state.tick == 4)
	t.check(main.account == null and main.hud.visible and main.state.you == "Fern", "signed in: the village opens on the verified socket")
	t.check(main.net.is_open() and not main.net.auto_reconnect, "no automatic reconnect for account sessions")
	main.net.send_stop()
	await _pump(server, 100, func() -> bool: return server.raw.size() >= 3)
	t.eq(server.raw[2], '{"type":"stop"}', "game intents continue on the same socket")
	for line: String in server.raw:
		if line.contains(PASS):
			t.check(JSON.parse_string(line).type in ["login", "register"], "the password appears only in the sign-in frame")
	main.queue_free()
	await t.process_frame
	server.stop()
