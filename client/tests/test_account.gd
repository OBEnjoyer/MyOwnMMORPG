extends RefCounted
## Account sign-in (docs/account-pilot.md) against an encrypted loopback
## fixture with throwaway certificates generated in memory. No credential is
## real, nothing is saved, and the fixture listens on 127.0.0.1 only.

const MockServer := preload("res://tests/mock_ws_server.gd")
const QaCert := preload("res://tests/qa_cert.gd")
const PASS := "a long pass phrase 1"   # test input only

var t
var _key: CryptoKey
var _cert: X509Certificate
var _other: X509Certificate
var _misnamed_key: CryptoKey
var _misnamed: X509Certificate
const HOST := "127.0.0.1"


func _certs() -> void:
	if _cert != null:
		return
	var crypto := Crypto.new()
	_key = crypto.generate_rsa(2048)
	var loopback := PackedByteArray([127, 0, 0, 1])
	_cert = QaCert.make(_key, "Bellwater QA", loopback)
	_other = QaCert.make(crypto.generate_rsa(2048), "Somebody else", loopback)
	_misnamed_key = crypto.generate_rsa(2048)
	_misnamed = QaCert.make(_misnamed_key, "Bellwater QA", PackedByteArray([127, 0, 0, 2]))
	t.check(_cert != null and _other != null and _misnamed != null, "throwaway certificates built")


func _server(misnamed := false) -> Variant:
	_certs()
	var server = MockServer.new()
	var options := TLSOptions.server(_misnamed_key, _misnamed) if misnamed else TLSOptions.server(_key, _cert)
	t.eq(server.start_tls(options), OK, "TLS fixture listens on loopback")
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
	t.eq(cfg.account_url, "", "no account server from the command line")
	var joined := " ".join(cfg.warnings)
	t.check(joined.contains("command line") and joined.contains("never accepted"), "warnings explain the refusals")
	t.check(not joined.contains(PASS) and not joined.contains("127.0.0.1:9"), "argument values are never echoed")
	cfg = ClientConfig.from_args(PackedStringArray([PASS]))
	t.check(cfg.warnings.size() == 1 and not cfg.warnings[0].contains(PASS), "a stray argument is reported without its text")
	cfg = ClientConfig.from_args(PackedStringArray(["--account=wss://127.0.0.1:9/ws", "--account-host=127.0.0.1", "--account-ca=qa.crt"]))
	t.eq([cfg.account_url, cfg.account_host, cfg.account_ca], ["", "", ""], "no endpoint, certificate name or trust override from arguments")
	cfg = ClientConfig.from_args(PackedStringArray(["--name=" + PASS, "--url=" + PASS, "--quality=" + PASS, "--auto=" + PASS, "--" + PASS]))
	t.check(cfg.warnings.size() == 5 and not " ".join(cfg.warnings).contains("pass phrase"), "mistyped values never reach a warning")
	t.eq(AccountGate.host_of("wss://[::1]:8443/ws"), "::1", "IPv6 host")
	t.eq(AccountGate.host_of("wss://Bellwater.Example:443/ws?x=1"), "bellwater.example", "host without port or query")


func test_only_the_editor_qa_target() -> void:
	var ok := "wss://127.0.0.1:43123/ws"
	t.eq(AccountGate.check_target(ok, HOST, true), "", "the harness address is accepted in the editor")
	t.check(AccountGate.check_target(ok, HOST, false) != "", "an exported build never signs in")
	t.eq(AccountGate.target_problem(ok, HOST), "", "tests run in an editor build")
	for bad: String in ["ws://127.0.0.1:43123/ws", "wss://localhost:43123/ws", "wss://bellwater.example:443/ws",
			"wss://user@127.0.0.1:43123/ws", "wss://u:p@127.0.0.1:43123/ws", "wss://127.0.0.1:43123/ws?x=1",
			"wss://127.0.0.1:43123/ws#a", "wss://127.0.0.1:43123/ws/", "wss://127.0.0.1:43123/", "wss://127.0.0.1/ws",
			"wss://127.0.0.1:0/ws", "wss://127.0.0.1:070/ws", "wss://127.0.0.1:65536/ws", "wss://127.0.0.1:99999/ws",
			" wss://127.0.0.1:43123/ws", "wss://127.0.0.1:43123/ws ", "WSS://127.0.0.1:43123/ws", "wss://127.0.0.10:43123/ws",
			"wss://[::1]:43123/ws", "wss://127.0.0.1:43123/ws\n", ""]:
		t.check(AccountGate.check_target(bad, HOST, true) != "", "malformed target refused: %s" % bad.c_escape())
	for host: String in ["", "localhost", "bellwater.test", "127.0.0.1 ", "127.0.0.2"]:
		t.check(AccountGate.check_target(ok, host, true) != "", "unexpected certificate name refused: %s" % host)


func test_gate_fails_closed() -> void:
	var seen_before: int = t.allow_errors(["TLS handshake error"])   # provoked on purpose below
	var gate := AccountGate.new()
	t.root.add_child(gate)
	var server = _server()
	# Malformed targets, a missing trust root or another name: refused before any socket.
	for target: Array in [["ws://127.0.0.1:%d/ws" % server.port, HOST, _cert], ["wss://localhost:%d/ws" % server.port, HOST, _cert],
			[_url(server) + "?a=1", HOST, _cert], [_url(server), "localhost", _cert], [_url(server), HOST, null]]:
		t.check(not gate.open(target[0], target[1], target[2]) and gate.status == AccountGate.Status.REFUSED, "refused before connecting")
	await _pump(server, 30)
	t.check(server.peers.is_empty() and server.raw.is_empty(), "no connection was even attempted")
	# A certificate the client does not trust.
	gate.open(_url(server), HOST, _other)
	await _pump(server, 300, func() -> bool: return gate.status == AccountGate.Status.REFUSED)
	t.check(gate.status == AccountGate.Status.REFUSED, "untrusted certificate refused")
	# A trusted certificate, but issued for another name.
	var misnamed = _server(true)
	gate.open(_url(misnamed), HOST, _misnamed)
	await _pump(misnamed, 300, func() -> bool: return gate.status == AccountGate.Status.REFUSED)
	t.check(gate.status == AccountGate.Status.REFUSED, "certificate for another host refused")
	await _pump(misnamed, 10)
	t.eq(misnamed.raw.size(), 0, "nothing sent to the misnamed server")
	misnamed.stop()
	t.check(t.allow_errors(["TLS handshake error"]) > seen_before, "the TLS layer itself rejected the handshakes")
	await _pump(server, 10)
	t.eq(server.raw.size(), 0, "nothing at all was sent over an unverified socket")
	# Verified, but the server is a local name-only village.
	gate.open(_url(server), HOST, _cert)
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
	panel.start(_url(server), HOST, _cert)
	t.check(not panel.form.visible and panel.sign_in.disabled and panel.create.disabled, "no fields or choices before verification")
	await _pump(server, 300, func() -> bool: return server.received.size() >= 1)
	server.send_all({"type": "availability", "mode": "account", "auth_available": true, "worlds": [{"id": "bellwater_1", "name": "Bellwater 1"}]})
	await _pump(server, 200, func() -> bool: return panel.gate.is_ready())
	t.check(not panel.sign_in.disabled and not panel.create.disabled, "choices open once verified")
	t.check(not panel.sign_in.button_pressed and not panel.create.button_pressed and not panel.form.visible, "nothing preselected: an explicit choice is required")
	panel.create.button_pressed = true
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
	t.check(not panel.form.visible and panel.choice == "" and not panel.create.button_pressed and not panel.sign_in.button_pressed, "a rejection asks for a fresh choice")
	t.eq([panel.username.text, panel.password.text, panel.confirm.text], ["", "", ""], "and empties every field")
	server.send_all({"type": "availability", "mode": "account", "auth_available": true, "worlds": [{"id": "bellwater_1", "name": "Bellwater 1"}]})
	await _pump(server, 200, func() -> bool: return panel.gate.is_ready())
	panel.sign_in.pressed.emit()
	t.check(not panel.confirm.visible and panel.submit.text == "Sign in", "sign in asks for no confirmation")
	panel.username.text = "Fern"
	panel.password.text = PASS
	panel.submit.pressed.emit()
	await _pump(server, 200, func() -> bool: return server.raw.size() >= 4)
	t.eq(JSON.parse_string(server.raw[3]).type, "login", "sign-in request sent")
	server.send_all(MockServer.state(1, "Fern", 10, 8))
	await _pump(server, 200, func() -> bool: return entries.size() == 1)
	t.check(entries.size() == 1 and entries[0][0] == "Fern" and entries[0][2].tick == 1, "the first state confirms entry")
	panel.free()
	server.stop()


func test_reverify_requires_a_fresh_choice() -> void:
	var server = _server()
	var panel := AccountPanel.new()
	t.root.add_child(panel)
	panel.start(_url(server), HOST, _cert)
	await _pump(server, 300, func() -> bool: return server.received.size() >= 1)
	server.send_all({"type": "availability", "mode": "account", "auth_available": true, "worlds": [{"id": "bellwater_1", "name": "Bellwater 1"}]})
	await _pump(server, 200, func() -> bool: return panel.gate.is_ready())
	panel.sign_in.button_pressed = true
	panel.sign_in.pressed.emit()
	panel.username.text = "Fern"
	panel.password.text = PASS
	panel.gate._timer = 0.0   # the quiet re-verification before the server's 90 s limit
	await _pump(server, 300, func() -> bool: return server.raw.size() >= 2)
	t.eq(server.raw[1], '{"type":"availability"}', "re-verified on a new connection, nothing else sent")
	t.check(not panel.form.visible and panel.choice == "" and not panel.sign_in.button_pressed, "the old choice is gone")
	t.eq([panel.username.text, panel.password.text], ["", ""], "fields cleared while unverified")
	t.check(panel.sign_in.disabled and panel.create.disabled, "choices locked until verified again")
	server.send_all({"type": "availability", "mode": "account", "auth_available": true, "worlds": [{"id": "bellwater_1", "name": "Bellwater 1"}]})
	await _pump(server, 200, func() -> bool: return panel.gate.is_ready())
	t.check(not panel.sign_in.disabled and not panel.form.visible, "verified again: choose once more")
	server.drop_all()
	await _pump(server, 300, func() -> bool: return panel.gate.status == AccountGate.Status.REFUSED)
	t.check(not panel.form.visible and panel.retry.visible and panel.sign_in.disabled, "a lost connection hides the form and offers a retry")
	panel.free()
	server.stop()


func _account_config(url: String, ca_path: String) -> ClientConfig:
	# Set in code exactly as the editor QA harness does; never from arguments.
	var cfg := ClientConfig.from_args(PackedStringArray(["--screenshot=never.png", "--report=never.json", "--auto=gather:t1"]))
	cfg.account_url = url
	cfg.account_host = HOST
	cfg.account_ca = ca_path
	return cfg


func test_main_refuses_bad_targets_without_connecting() -> void:
	var server = _server()
	t.root.size = Vector2i(1600, 900)
	for target: Array in [["wss://localhost:%d/ws" % server.port, "unused.crt"], [_url(server) + "#x", "unused.crt"], [_url(server), ""],
			[_url(server), OS.get_temp_dir().path_join("bellwater_missing_%d.crt" % Time.get_ticks_usec())]]:
		var main: Node3D = load("res://scenes/main.tscn").instantiate()
		main.config = _account_config(target[0], target[1])
		t.root.add_child(main)
		t.check(main.account != null and main.account.gate.status == AccountGate.Status.REFUSED and not main.hud.visible, "refused: fail closed")
		t.check(not main.account.form.visible and main.account.sign_in.disabled, "no fields for a refused target")
		t.check(main.config.screenshot_path == "" and main.config.report_path == "" and main.config.auto_steps.is_empty(), "captures, reports and scripted intents are off")
		main.free()
	await _pump(server, 30)
	t.check(server.peers.is_empty() and server.raw.is_empty(), "no connection was attempted")
	server.stop()

func test_main_signs_in_and_never_reconnects_alone() -> void:
	var server = _server()
	var ca_path := OS.get_temp_dir().path_join("bellwater_qa_%d.crt" % Time.get_ticks_usec())
	t.eq(_cert.save(ca_path), OK, "test certificate written to the temp folder")
	t.root.size = Vector2i(1600, 900)
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	main.config = _account_config(_url(server), ca_path)
	t.root.add_child(main)
	DirAccess.remove_absolute(ca_path)   # loaded once at start; nothing left behind
	t.check(not FileAccess.file_exists(ca_path), "test certificate removed after loading")
	t.check(main.account != null and not main.hud.visible and main.welcome == null, "account build opens sign-in, not the local selector")
	t.check(main.config.screenshot_path == "" and main.config.report_path == "", "no generic capture or report during an account run")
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
