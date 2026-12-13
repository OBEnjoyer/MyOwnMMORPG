extends SceneTree
## A live scene plus a second real NetClient on an isolated loopback village.
var scene
var peer := NetClient.new()
var peer_state := {}
var inbox := []
var prefix := ""


func _fail(detail: String) -> void:
	printerr("FAIL social ", detail)
	quit(1)


func _wait_for(test: Callable, detail: String) -> void:
	var until := Time.get_ticks_msec() + 9000
	while not test.call():
		if Time.get_ticks_msec() >= until:
			_fail(detail)
			return
		await process_frame


func _capture(tag: String) -> void:
	if prefix.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := prefix + "-" + tag + ".png"
	if FileAccess.file_exists(path) or root.get_texture().get_image().save_png(path) != OK:
		_fail("fresh output path required")


func _same_sky() -> bool:
	var state = scene.state
	if state.world.is_empty() or state.tick != peer_state.get("tick", -1):
		return false
	return (state.world == peer_state.get("world", {}) and
			scene.world.atmosphere.has_server_time and
			scene.world.atmosphere.weather == state.world.weather and
			not scene.hud.world_clock().is_empty())


func _initialize() -> void:
	var config := ClientConfig.from_args(OS.get_cmdline_user_args())
	if not config.url.begins_with("ws://127.0.0.1:") or config.url == ClientConfig.DEFAULT_URL:
		_fail("use an isolated village")
		return
	prefix = config.screenshot_path.get_basename()
	config.screenshot_path = ""
	config.show_title = false
	config.player_name = "Fern"
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = config
	root.add_child(scene)
	current_scene = scene
	await _wait_for(func(): return scene.state.has_state, "first join")
	root.add_child(peer)
	peer.state_received.connect(func(s: Dictionary): peer_state = s)
	peer.chat_received.connect(func(ch: String, sender: String, text: String): inbox.append([ch, sender, text]))
	peer.start(config.url, "Milo")
	await _wait_for(func(): return scene.characters.has("Milo") and scene.state.has_friends, "second join")
	await _wait_for(_same_sky, "sky mismatch")
	print("Sky ", scene.hud.world_clock(), " ", scene.state.world.weather)
	var chat = scene.hud.chat
	chat.set_collapsed(false)
	chat.show_tab("friends")
	chat._friend_input.text = "Milo"
	if not chat.request_add():
		_fail("add intent")
		return
	await _wait_for(func(): return "Milo" in scene.hud.minimap.friends and "Milo" in scene.state.friends, "map marker")
	if scene._name_label(scene.characters.Milo).modulate != Minimap.FRIEND or not peer_state.friends.is_empty():
		_fail("friend tag or privacy")
		return
	await create_timer(0.5).timeout
	await _capture("friends")
	chat.show_tab("local")
	chat._input.text = "Can you hear the bell?"
	if not chat.send():
		_fail("send local")
		return
	await _wait_for(func(): return inbox.has(["local", "Fern", "Can you hear the bell?"]), "local delivery")
	await create_timer(0.35).timeout
	peer.send_chat("local", "Yes, from the far bank!")
	await _wait_for(func(): return scene.characters.Milo.has_node("SpeechBubble"), "speech bubble")
	await create_timer(0.4).timeout
	await _capture("chat")
	chat.set_collapsed(true)
	peer.send_chat("global", "The ferry is open.")
	await _wait_for(func(): return chat.unread("global") > 0, "global delivery")
	chat.set_collapsed(false)
	chat.show_tab("global")
	await _wait_for(func(): return chat._cooldown <= 0.0, "chat cooldown")
	chat._input.text = "Meet at the landing."
	if not chat.send():
		_fail("send world")
		return
	await _wait_for(func(): return inbox.has(["global", "Fern", "Meet at the landing."]), "world reply")
	chat.show_tab("friends")
	chat._friend_list.get_node("Friend_Milo/Remove").pressed.emit()
	await _wait_for(func(): return scene.state.friends.is_empty() and scene.hud.minimap.friends.is_empty(), "remove friend")
	await _wait_for(func(): return not scene.characters.Milo.has_node("SpeechBubble"), "bubble expiry")
	peer.shutdown()
	peer.queue_free()
	scene.queue_free()
	await create_timer(0.15).timeout
	print("PASS shared sky, chat, speech, private friends and map")
	quit(0)
