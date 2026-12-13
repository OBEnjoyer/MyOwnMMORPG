extends SceneTree
## Disposable test inputs only. The two-scene check captures the blank
## selector before generating any input. Process checks never capture.
var scene
var stage := 0
var denial := false


func _fail() -> void:
	print("QA_STAGE ", stage)
	quit(1)


func _wait(test: Callable) -> void:
	var until := Time.get_ticks_msec() + 12000
	while not test.call():
		if Time.get_ticks_msec() >= until:
			_fail()
			return
		await process_frame


func _press(button: Button) -> void:
	await process_frame
	await process_frame
	if not button.is_visible_in_tree() or button.disabled or not root.get_visible_rect().encloses(button.get_global_rect()):
		_fail()
		return
	var at := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = at
	root.push_input(motion, true)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = at
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		root.push_input(e, true)


func _launch() -> void:
	var url := OS.get_environment("BELLWATER_QA_WSS")
	var ca := OS.get_environment("BELLWATER_QA_CA")
	if not OS.has_feature("editor") or not url.begins_with("wss://127.0.0.1:") or not url.ends_with("/ws") or ca.is_empty():
		_fail()
		return
	var cfg := ClientConfig.from_args(PackedStringArray())
	cfg.account_url = url
	cfg.account_ca = ca
	cfg.account_host = "127.0.0.1"
	# Account mode must suppress the generic hooks before the first frame.
	cfg.report_path = "user://account-report.json"
	cfg.screenshot_path = "user://account-screen.png"
	cfg.auto_steps = PackedStringArray(["move:14:8"])
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = cfg
	root.add_child(scene)
	current_scene = scene
	if not scene.is_node_ready():
		await scene.ready
	if not cfg.report_path.is_empty() or not cfg.screenshot_path.is_empty() or not cfg.auto_steps.is_empty():
		_fail()
		return
	var panel: AccountPanel = scene.account
	if panel == null or panel.form.visible or not panel.sign_in.disabled or not panel.create.disabled:
		_fail()
		return
	await _wait(func(): return panel.gate.is_ready())
	if panel.form.visible or not panel.choice.is_empty() or not panel.username.text.is_empty() or not panel.password.text.is_empty() or not panel.confirm.text.is_empty():
		_fail()
		return
	if scene.hud.visible or scene.state.has_state:
		_fail()


func _submit(secret: String, register: bool, player := "Fern") -> void:
	var panel: AccountPanel = scene.account
	await _press(panel.create if register else panel.sign_in)
	await process_frame
	if not panel.form.visible or not panel.password.secret or panel.confirm.visible != register:
		_fail()
		return
	panel.username.text = player
	panel.password.text = secret
	if register:
		panel.confirm.text = secret
	await _press(panel.submit)
	if not panel.password.text.is_empty() or not panel.confirm.text.is_empty():
		_fail()


func _initialize() -> void:
	stage = 1
	await _launch()
	stage = 2
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--qa-launch="):
			await _process_check(arg.trim_prefix("--qa-launch="))
			return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot=") and DisplayServer.get_name() != "headless":
			await create_timer(0.8).timeout
			await RenderingServer.frame_post_draw
			var path := arg.trim_prefix("--screenshot=").get_basename() + "-login.png"
			if FileAccess.file_exists(path) or root.get_texture().get_image().save_png(path) != OK:
				_fail()
				return
	stage = 3
	var secret := Crypto.new().generate_random_bytes(24).hex_encode()
	await _submit(secret, true)
	stage = 4
	await _wait(func(): return scene.state.has_state and scene.account == null)
	if scene.state.you != "Fern" or scene.state.inventory.wood != 0 or scene.net.auto_reconnect:
		_fail()
		return
	scene._request_gather(scene.node_views.t1)
	stage = 5
	await _wait(func(): return scene.state.inventory.wood == 1 and scene.state.xp.woodcutting == 10)
	await _wait(func(): return scene.net.motion_enabled and scene.net.motion_frames >= 3)
	if scene.net.motion_fallbacks != 0 or scene.net.dropped_messages != 0:
		_fail()
		return
	scene.queue_free()
	await create_timer(0.4).timeout
	stage = 6
	await _launch()
	stage = 7
	scene.account.gate.rejected.connect(func(_reason: String): denial = true)
	await _submit(secret + "x", false)
	stage = 8
	await _wait(func(): return denial and scene.account != null and scene.account.gate.is_ready())
	if scene.state.has_state or scene.account.form.visible or not scene.account.choice.is_empty() or not scene.account.username.text.is_empty() or not scene.account.password.text.is_empty():
		_fail()
		return
	stage = 9
	await _submit(secret, false)
	secret = ""
	stage = 10
	await _wait(func(): return scene.state.has_state and scene.account == null)
	await _wait(func(): return scene.net.motion_enabled and scene.net.motion_frames >= 3)
	if scene.net.motion_fallbacks != 0 or scene.net.dropped_messages != 0:
		_fail()
		return
	if scene.state.you != "Fern" or scene.state.inventory.wood != 1 or scene.state.xp.woodcutting != 10 or scene.net.auto_reconnect:
		_fail()
		return
	scene.queue_free()
	await create_timer(0.3).timeout
	if FileAccess.file_exists("user://account-report.json") or FileAccess.file_exists("user://account-screen.png"):
		_fail()
		return
	print("PASS authenticated account")
	quit(0)


func _process_check(phase: String) -> void:
	if DisplayServer.get_name() != "headless" or phase not in ["register", "resume", "fresh", "different-profile", "visit-fern", "visit-pip", "return-fern", "return-pip"]:
		_fail()
		return
	var world: Label = scene.account.find_child("World", true, false)
	if world == null or world.text != "World: Bellwater 1" or not world.is_visible_in_tree():
		_fail()
		return
	# The Go test supplies one generated line via a private pipe only
	# after a verified account endpoint has shown the empty selector.
	var secret := OS.read_string_from_stdin().strip_edges()
	if secret.length() != 48 or not secret.is_valid_hex_number(false):
		_fail()
		return
	var player := "Pip" if phase == "fresh" or phase.ends_with("-pip") else "Fern"
	var together := phase.begins_with("visit-")
	var restored := phase.begins_with("return-")
	var creating := phase in ["register", "fresh"]
	stage = 3
	await _submit(secret, creating, player)
	secret = ""
	stage = 4
	var state: WorldState = scene.state
	await _wait(func(): return state.has_state and scene.account == null)
	if state.you != player or scene.net.auto_reconnect or (not together and state.players.size() != 1):
		_fail()
		return
	if creating:
		if state.quest("frame").status != "available" or state.local_player().x != 10 or state.local_player().y != 8:
			_fail()
			return
		for value in state.inventory.values() + state.xp.values():
			if value != 0:
				_fail()
				return
	if phase == "register":
		stage = 5
		scene._send_quest("accept", "frame")
		await _wait(func(): return state.quest("frame").status == "active")
		scene._request_gather(scene.node_views.t1)
		await _wait(func(): return state.inventory.wood == 1)
		stage = 6
		scene._request_gather(scene.node_views.r1)
		await _wait(func(): return state.inventory.ore == 1)
		scene._send_quest("complete", "frame")
		await _wait(func(): return state.quest("frame").status == "complete")
		scene._request_move(Vector2i(14, 8))
		await _wait(func(): return state.local_player().x == 14 and state.local_player().y == 8)
	if together:
		await _crossing(state, player)
	if not creating and player == "Fern" and not together:
		stage = 7
		scene.net.server_error.connect(func(code: String, _message: String): denial = code == "invalid")
		if not scene.net.send_intent("complete", "frame"):
			_fail()
			return
		await _wait(func(): return denial)
	stage = 8
	await _wait(func(): return scene.net.motion_enabled and scene.net.motion_frames >= 3)
	if scene.net.motion_fallbacks != 0 or scene.net.dropped_messages != 0:
		_fail()
		return
	if player == "Fern":
		var expected_x := 17 if restored or together else 14
		if state.quest("frame").status != "complete" or state.local_player().x != expected_x or state.local_player().y != 8:
			_fail()
			return
		if state.xp.woodcutting != 20 or state.xp.mining != 20 or state.xp.crafting != 10 or state.inventory.wood != 1 or state.inventory.ore != 1:
			_fail()
			return
		if (restored or together) and state.friends != PackedStringArray(["Pip"]):
			_fail()
			return
	elif together or restored:
		if state.quest("frame").status != "available" or state.local_player().x != 12 or state.local_player().y != 8 or not state.friends.is_empty():
			_fail()
			return
		if state.inventory.wood != 1 or state.inventory.ore != 0 or state.xp.woodcutting != 10 or state.xp.mining != 0 or state.xp.crafting != 0:
			_fail()
			return
	scene.queue_free()
	await create_timer(0.4).timeout
	stage = 9
	if FileAccess.file_exists("user://account-report.json") or FileAccess.file_exists("user://account-screen.png"):
		_fail()
		return
	print("PASS account launch")
	quit(0)


## Each move acknowledges a peer state. Neither process reads the
## other profile or the server database to synchronize the trip.
func _crossing(state: WorldState, player: String) -> void:
	stage = 5
	var other := "Pip" if player == "Fern" else "Fern"
	await _wait(func(): return state.players.size() == 2 and scene.characters.has(other))
	if not state.friends.is_empty():
		_fail()
		return
	if player == "Fern":
		if not scene.net.send_friend(true, "Pip"):
			_fail()
			return
		await _wait(func(): return "Pip" in state.friends and "Pip" in scene.hud.minimap.friends)
		stage = 6
		scene._request_move(Vector2i(16, 8))
		await _wait(func(): return state.players.Pip.x == 12 and state.players.Pip.y == 8)
		scene._request_move(Vector2i(17, 8))
		stage = 7
		await _wait(func(): return state.local_player().x == 17 and not state.players.has("Pip"))
	else:
		await _wait(func(): return state.players.Fern.x == 16 and state.players.Fern.y == 8)
		stage = 6
		scene._request_gather(scene.node_views.t2)
		await _wait(func(): return state.inventory.wood == 1)
		scene._request_move(Vector2i(12, 8))
		stage = 7
		await _wait(func(): return state.players.Fern.x == 17)
		if scene._name_label(scene.characters.Fern).modulate == Minimap.FRIEND:
			_fail()
