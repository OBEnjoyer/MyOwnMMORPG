extends SceneTree
## Real server check for DEV-026: walk to Iven's window, read why Kingfisher
## blue is locked, buy Madder red with satchel marks, wear it, finish the
## side story to earn Kingfisher blue, wear that, change back home, then
## reconnect and find every colour still owned and the choice kept. Needs
## an isolated loopback village prepared by earnColourSamples (Fern on
## (12,5) with 6 marks and the colours objectives met, server/clothier_test.go).
## godot --path client --script res://tests/clothier_loop.gd -- --url=ws://127.0.0.1:8795/ws --name=Fern

var scene
var panel: ClothierPanel
var until: int


func _fail(detail: String) -> void:
	printerr("FAIL clothier ", detail)
	quit(1)


func _wait(test: Callable, detail: String) -> bool:
	while not test.call():
		if Time.get_ticks_msec() >= until:
			_fail(detail)
			return false
		await process_frame
	return true


func _button(id: String) -> Button:
	var row := panel.find_child("Colour_" + id, true, false)
	return null if row == null else row.get_node("Action") as Button


func _press(id: String) -> bool:
	await process_frame
	var b := _button(id)
	if b == null or not b.is_visible_in_tree() or b.disabled:
		_fail("cannot press %s (%s)" % [id, "missing" if b == null else b.tooltip_text])
		return false
	b.pressed.emit()
	return true


func _owned(state: WorldState, id: String) -> bool:
	for o: Dictionary in state.clothier.get("options", []):
		if o.id == id:
			return o.owned
	return false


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
	if not await _wait(func(): return state.has_state and scene.clothier_view != null, "join"):
		return
	panel = scene.hud.clothier   # the HUD exists once the scene is ready
	if state.inventory.get("marks", 0) != 6 or state.local_player().dye != "home" or state.quest("colours").get("status") != "active":
		_fail("starting state %s %s" % [state.inventory, state.quest("colours")])
		return
	# Walk to the window; the dye book opens on arrival.
	scene.open_clothier()
	if not await _wait(func(): return state.at_clothier() and panel.visible, "walk and open"):
		return
	var locked := _button("kingfisher")
	if locked == null or not locked.disabled or not locked.tooltip_text.contains("A Colour for the Crossing"):
		_fail("Kingfisher blue should name its quest: %s" % ("missing" if locked == null else locked.tooltip_text))
		return
	if not _button("saffron").disabled or not _button("saffron").tooltip_text.contains("9 marks"):
		_fail("Saffron gold should explain its price")
		return
	# Buy Madder red, then wear it.
	if not await _press("madder"):
		return
	if not await _wait(func(): return _owned(state, "madder") and state.inventory.get("marks", 0) == 1 and not panel.pending, "purchase"):
		return
	if state.local_player().dye != "home" or not _logged("Madder red is yours"):
		_fail("a purchase must not change the colour worn")
		return
	if not await _press("madder"):
		return
	if not await _wait(func(): return state.local_player().dye == "madder" and scene.characters[state.you].dye == "madder", "wear madder"):
		return
	if state.inventory.get("marks", 0) != 1:
		_fail("wearing must be free")
		return
	# Finish the side story; Kingfisher blue unlocks and can be worn.
	scene.net.send_intent("complete", "colours")
	if not await _wait(func(): return _owned(state, "kingfisher") and state.quest("colours").get("status") == "complete", "story unlock"):
		return
	if not await _wait(func(): return _button("kingfisher") != null and not _button("kingfisher").disabled, "kingfisher button"):
		return
	if not await _press("kingfisher"):
		return
	if not await _wait(func(): return state.local_player().dye == "kingfisher", "wear kingfisher"):
		return
	if not await _press("home"):
		return
	if not await _wait(func(): return state.local_player().dye == "home", "back home"):
		return
	if not await _press("madder"):
		return
	if not await _wait(func(): return state.local_player().dye == "madder", "madder again"):
		return
	# Reconnect: ownership and the worn colour persist on the server.
	panel.hide()
	scene.net._ws.close(1000, "test reconnect")
	if not await _wait(func(): return not state.has_state, "disconnected"):
		return
	if not await _wait(func(): return state.has_state and not state.clothier.is_empty(), "reconnect"):
		return
	if not _owned(state, "madder") or not _owned(state, "kingfisher") or _owned(state, "saffron") or state.local_player().dye != "madder" or state.inventory.get("marks", 0) != 1:
		_fail("changed after reconnect: %s %s" % [state.clothier.options, state.local_player()])
		return
	scene.queue_free()
	await create_timer(0.3).timeout
	print("PASS clothier window, purchase, free wear, earned colour and reconnect")
	quit(0)
