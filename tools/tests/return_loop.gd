extends SceneTree
## Reconnect a local client after the character made progress elsewhere.
## This script uses only disposable local slots in a temporary test world.
var scene
var until: int


func _fail(reason: String) -> void:
	printerr("FAIL returning journal ", reason)
	quit(1)


func _wait(test: Callable, reason: String) -> void:
	while not test.call():
		if Time.get_ticks_msec() >= until:
			_fail(reason)
			return
		await process_frame


func _initialize() -> void:
	var cfg := ClientConfig.from_args(OS.get_cmdline_user_args())
	if not cfg.url.begins_with("ws://127.0.0.1:") or cfg.url == ClientConfig.DEFAULT_URL:
		_fail("fresh isolated world required")
		return
	cfg.screenshot_path = ""
	cfg.show_title = false
	until = Time.get_ticks_msec() + 35000
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = cfg
	root.add_child(scene)
	current_scene = scene
	var state: WorldState = scene.state
	await _wait(func(): return state.has_state, "first join")
	var journal: QuestJournal = scene.hud.journal
	if journal.selected != "lantern" or state.gate_open():
		_fail("first choice")
		return
	journal.select("frame")
	scene.net._ws.close(1000, "integration test")
	await _wait(func(): return scene.net.status == NetClient.Status.WAITING and not state.has_state, "lost connection")
	scene.net.retry_in = 20.0
	# The second client uses the same local name, only after disconnect.
	var other := NetClient.new()
	var newer := WorldState.new()
	root.add_child(other)
	other.state_received.connect(func(s: Dictionary): newer.apply(s))
	other.start(cfg.url, "Fern")
	await _wait(func(): return newer.has_state, "second join")
	other.send_intent("complete", "lantern")
	await _wait(func(): return newer.gate_open(), "open gate")
	other.send_intent("accept", "thread")
	await _wait(func(): return newer.quest("thread").status == "active", "new quest")
	other.shutdown()
	other.queue_free()
	await create_timer(0.35).timeout
	scene.net.retry_in = 0.0
	await _wait(func(): return state.has_state and state.gate_open(), "rejoin")
	await process_frame
	if journal.selected != "thread" or state.quest("thread").status != "active" or state.xp.mining != 125:
		_fail("expected thread, found " + journal.selected)
		return
	scene.queue_free()
	await create_timer(0.3).timeout
	print("PASS reconnect chose newly active story")
	quit(0)
