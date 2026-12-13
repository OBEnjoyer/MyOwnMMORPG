extends SceneTree
## Real server check for DEV-008 exchanges: Fern (this scene) invites Pip (a
## second network client), both offer, both confirm and the server settles;
## then Pip invites Fern and Fern declines. Needs an isolated loopback
## village prepared with Fern on (10,8) holding 2 wood and Pip on (11,8)
## holding 2 ore (earnExchangeSupplies in server/exchange_test.go).
## godot --path client --script res://tests/exchange_loop.gd -- --url=ws://127.0.0.1:8795/ws --name=Fern

var scene
var panel: ExchangePanel
var until: int


func _fail(detail: String) -> void:
	printerr("FAIL exchange ", detail)
	quit(1)


func _wait(test: Callable, detail: String) -> bool:
	while not test.call():
		if Time.get_ticks_msec() >= until:
			_fail(detail)
			return false
		await process_frame
	return true


func _press(button_name: String) -> bool:
	await process_frame
	var b := panel.find_child(button_name, true, false) as Button
	if b == null or not b.is_visible_in_tree() or b.disabled:
		_fail("cannot press " + button_name)
		return false
	b.pressed.emit()
	return true


func _logged(part: String) -> bool:
	for l: Label in scene.hud._log.get_children():
		if l.text.contains(part):
			return true
	return false


func _initialize() -> void:
	var cfg := ClientConfig.from_args(OS.get_cmdline_user_args())
	if not cfg.url.begins_with("ws://127.0.0.1:") or cfg.url == ClientConfig.DEFAULT_URL:
		_fail("isolated server required")
		return
	cfg.screenshot_path = ""
	cfg.show_title = false
	until = Time.get_ticks_msec() + 60000
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = cfg
	root.add_child(scene)
	current_scene = scene
	var state: WorldState = scene.state
	var pip := NetClient.new()
	var seen := WorldState.new()
	root.add_child(pip)
	pip.state_received.connect(func(s: Dictionary): seen.apply(s))
	pip.start(cfg.url, "Pip")
	if not await _wait(func(): return state.has_state and seen.has_state and state.players.has("Pip"), "join"):
		return
	panel = scene.hud.exchange   # the HUD exists once the scene is ready
	if state.inventory.get("wood", 0) != 2 or seen.inventory.get("ore", 0) != 2 or not state.exchange.is_empty():
		_fail("starting satchels %s %s" % [state.inventory, seen.inventory])
		return
	if scene.exchange_blocker("Pip") != "":
		_fail("Pip should be invitable: " + scene.exchange_blocker("Pip"))
		return
	# Fern invites; Pip sees the invitation and accepts.
	scene.offer_exchange("Pip")
	if not await _wait(func(): return state.exchange.get("phase") == "outgoing" and panel.visible and seen.exchange.get("phase") == "incoming", "invitation"):
		return
	if seen.exchange.partner != "Fern" or state.exchange.partner != "Pip":
		_fail("partners")
		return
	pip.send_exchange("exchange_join", seen.exchange.token)
	if not await _wait(func(): return state.exchange.get("phase") == "editing" and (panel.find_child("Editor", true, false) as Control).visible, "editor"):
		return
	# Fern offers both logs through the panel; Pip offers both ore.
	if not await _press("AmountAll") or not await _press("offer_wood"):
		return
	if not await _wait(func(): return state.exchange.mine.count == 2 and seen.exchange.get("theirs", {}).get("count") == 2, "Fern's offer"):
		return
	if (panel.find_child("Confirm", true, false) as Button).disabled == false:
		_fail("confirm before both offered")
		return
	pip.send_exchange_offer(seen.exchange.token, seen.exchange.revision, "ore", 2)
	if not await _wait(func(): return state.exchange.theirs.get("id") == "ore" and state.exchange.theirs.count == 2, "Pip's offer"):
		return
	if panel.lock_left <= 0.0:
		_fail("a partner edit should lock Confirm briefly")
		return
	if not await _wait(func(): return panel.lock_left <= 0.0, "swap lock"):
		return
	if not await _press("Confirm"):
		return
	if not await _wait(func(): return state.exchange.mine.confirmed and seen.exchange.theirs.confirmed, "Fern's confirmation"):
		return
	if state.inventory.get("ore", 0) != 0:
		_fail("nothing may move on one confirmation")
		return
	pip.send_exchange_confirm(seen.exchange.token, seen.exchange.revision)
	if not await _wait(func(): return state.exchange.is_empty() and not panel.visible, "settlement"):
		return
	if state.inventory.get("wood", 0) != 0 or state.inventory.get("ore", 0) != 2 or not _logged("Exchange complete: gave 2 Alder logs, received 2 Russet ore."):
		_fail("settled satchel %s" % state.inventory)
		return
	if not await _wait(func(): return seen.inventory.get("wood", 0) == 2 and seen.inventory.get("ore", 0) == 0, "Pip's satchel"):
		return
	# Pip invites back; Fern declines and nothing moves.
	pip.send_exchange_invite("Fern")
	if not await _wait(func(): return state.exchange.get("phase") == "incoming" and panel.visible, "second invitation"):
		return
	if not await _press("Cancel"):
		return
	if not await _wait(func(): return state.exchange.is_empty() and seen.exchange.is_empty() and not panel.visible, "decline"):
		return
	if not _logged("Nothing changed hands") or state.inventory.get("ore", 0) != 2:
		_fail("decline left something behind")
		return
	pip.shutdown()
	pip.queue_free()
	scene.queue_free()
	await create_timer(0.3).timeout
	print("PASS exchange invite, offers, double confirmation, settlement and decline")
	quit(0)
