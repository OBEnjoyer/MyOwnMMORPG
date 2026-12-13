extends SceneTree
## Visit the Millrace, follow the knocks and claim the story once.

const MonsterView := preload("res://scripts/world/monster_view.gd")
var scene
var prefix := ""
var deadline: int
var captures := {}


func _fail(reason: String) -> void:
	printerr("FAIL Millrace ", reason)
	quit(1)


func _wait(test: Callable, reason: String) -> void:
	while not test.call():
		if Time.get_ticks_msec() >= deadline:
			_fail(reason)
			return
		await process_frame


func _shot(tag: String) -> void:
	if prefix.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := prefix + "-" + tag + ".png"
	if FileAccess.file_exists(path) or captures.has(path):
		_fail("capture " + tag)
		return
	# Encoding a PNG during a 250 ms input window can outlast the
	# current beat. Keep the frame and encode after the playthrough.
	captures[path] = root.get_texture().get_image()


func _write_shots() -> bool:
	for path: String in captures:
		if FileAccess.file_exists(path) or captures[path].save_png(path) != OK:
			_fail("saving captured frame")
			return false
	captures.clear()
	return true


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = down
		root.push_input(e, true)


func _click(button: Button) -> void:
	if button == null or button.disabled or not button.is_visible_in_tree() or not root.get_visible_rect().encloses(button.get_global_rect()):
		_fail("missing action")
		return
	var p := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = p
	root.push_input(motion, true)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = p
		e.global_position = p
		e.pressed = down
		root.push_input(e, true)


func _at(tile: Vector2i) -> bool:
	var p: Dictionary = scene.state.local_player()
	return p.get("x") == tile.x and p.get("y") == tile.y and p.get("action") == "idle"


func _scroll_click(button: Button) -> void:
	if button == null:
		_fail("missing button")
		return
	var parent := button.get_parent()
	while parent is Control:
		if parent is ScrollContainer:
			parent.ensure_control_visible(button)
			await create_timer(0.3).timeout
			if not parent.get_global_rect().has_point(button.get_global_rect().get_center()):
				_fail("offscreen choice")
				return
			break
		parent = parent.get_parent()
	_click(button)


func _journal(accepting: bool) -> void:
	var book: QuestJournal = scene.hud.journal
	var state: WorldState = scene.state
	_key(KEY_J)
	await create_timer(0.45).timeout
	await _scroll_click(book.find_child("Quest_millrace", true, false))
	await create_timer(0.35).timeout
	var button := book.action_button()
	if book.selected != "millrace" or button == null or button.text != ("Accept quest" if accepting else "Complete quest"):
		_fail("eleventh story action")
		return
	if not accepting:
		if not book.objectives_met(state.quest("millrace")):
			_fail("missing credit")
			return
		var detail: ScrollContainer = book.find_child("DetailScroll", true, false)
		detail.scroll_vertical = 0
		await create_timer(0.4).timeout
		await _shot("millrace")
	await _scroll_click(button)
	var status := "active" if accepting else "complete"
	await _wait(func(): return state.quest("millrace").status == status, status)
	await create_timer(0.7).timeout
	if not accepting:
		if book.action_button() != null:
			_fail("repeat claim")
			return
		var completed: ScrollContainer = book.find_child("DetailScroll", true, false)
		completed.scroll_vertical = int(completed.get_v_scroll_bar().max_value)
		await create_timer(0.3).timeout
		await _shot("millrace-done")
	_key(KEY_J)
	await create_timer(0.35).timeout


func _check_trail(stage: String) -> bool:
	var trail: MillraceTrail = scene.world.millrace
	var done := stage == "done"
	return trail.stage == stage and trail.threads.visible != done and trail.basket.visible == done \
			and scene.clothier_view.millrace_stage == stage and scene.clothier_view._mended.visible == done \
			and scene.clothier_view._stray.visible != done


func _duel() -> void:
	var state: WorldState = scene.state
	var view: MonsterView = scene.monster_views.racehob
	var prior := state.xp.duplicate()
	var perch := int(state.inventory.get("perch", 0))
	_key(KEY_M)
	await _wait(func(): return scene.combat.visible and scene.combat.hunts.has("racehob"), "show guide")
	await create_timer(0.3).timeout
	var hunt: Button = scene.combat.hunts.racehob
	if hunt.disabled or not "10000" in hunt.tooltip_text or not "missing knock" in hunt.tooltip_text:
		_fail("missing encounter or rare odds")
		return
	_click(hunt)
	await _wait(func(): return state.monsters.racehob.phase == "duel", "engage")
	var spans := {"knock3": 12, "knock2": 9, "knock1": 6}
	var seen := {}
	var strikes := 0
	var wards := 0
	for step in 125:
		var m: Dictionary = state.monsters.racehob
		if m.phase != "duel":
			break
		if m.opponent != "Fern" or spans.get(m.rhythm) != m.pulse_steps or m.rare_one_in != 10000:
			_fail("wrong opponent, odds or phrase")
			return
		seen[m.rhythm] = true
		if m.pulse_in in [9, 6, 3] and m.pulse_in < m.pulse_steps:
			strikes += 1
			if view.knocks < 1 or view.knocks != MonsterView.knocks_struck(m):
				_fail("lost knock")
				return
		if m.pulse_in == 3 and strikes == 3:
			await _shot("millrace-fight")
		var tick := state.tick
		if m.recovery == 0 and not m.guarding:
			if m.pulse_in <= m.guard_steps:
				_click(scene.combat.buttons.ward)
				wards += 1
			else:
				_click(scene.combat.buttons.spark)
		await _wait(func(): return state.tick > tick, "duel clock")
	if state.monsters.racehob.phase != "rest" or seen.size() < 3 or strikes < 9 or wards < 3:
		_fail("duel ended without the full phrase")
		return
	if state.xp.magic != prior.magic + 20 or state.xp.defence != prior.defence + 20 or int(state.inventory.perch) != perch + 1:
		_fail("practice or perch")


func _watch(state: WorldState) -> void:
	var bag := state.inventory.duplicate()
	var practice := state.xp.duplicate()
	var rhythms := {}
	var hit_count := 0
	for turn in 320:
		var m: Dictionary = state.monsters.racehob
		if not m.get("locked", false) or state.quest("millrace").status != "locked" or not _check_trail("open"):
			_fail("observer borrowed the den")
			return
		if m.phase == "rest":
			break
		if m.phase == "duel":
			if m.opponent != "Fern" or scene.monster_views.racehob.knocks != MonsterView.knocks_struck(m):
				_fail("wrong observer rhythm")
				return
			rhythms[m.rhythm] = true
			hit_count += 1 if scene.monster_views.racehob.knocks > 0 else 0
		var tick := state.tick
		await _wait(func(): return state.tick > tick, "observer tick")
	if rhythms.size() != 3 or hit_count == 0 or state.monsters.racehob.phase != "rest":
		_fail("observer missed tail or rest")
		return
	await _wait(func(): return not state.players.has("Fern"), "fighter left")
	await _wait(func(): return state.players.has("Fern"), "fighter returned")
	if not _check_trail("open") or state.quest("millrace").status != "locked" or state.xp != practice or state.inventory != bag:
		_fail("private progress crossed on rejoin")
		return
	scene.net.shutdown()
	scene.queue_free()
	await create_timer(0.2).timeout
	print("PASS observer saw the knocks, shared rest and private trail after rejoin")
	quit(0)


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		await process_frame
		root.size = Vector2i(1600, 900)
	var args := OS.get_cmdline_user_args()
	var observer := args.has("--watch")
	args.erase("--watch")
	args.erase("--millrace")
	var cfg := ClientConfig.from_args(args)
	if not cfg.url.begins_with("ws://127.0.0.1:") or cfg.url == ClientConfig.DEFAULT_URL:
		_fail("isolated loopback required")
		return
	prefix = cfg.screenshot_path.get_basename()
	cfg.screenshot_path = ""
	cfg.show_title = false
	deadline = Time.get_ticks_msec() + 95000
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = cfg
	root.add_child(scene)
	current_scene = scene
	var state: WorldState = scene.state
	await _wait(func(): return state.has_state and scene.characters.has("Fern") and scene.characters.has("Milo"), "join")
	scene.net.server_error.connect(func(code: String, message: String) -> void:
		_fail("command rejected at tick %d (%s) %s" % [state.tick, code, message]))
	if observer:
		await _watch(state)
		return
	if state.quest("millrace").get("status") != "available" or not state.monsters.has("racehob") or not state.monsters.racehob.get("locked", false):
		_fail("initial discovery")
		return
	await _journal(true)
	_key(KEY_M)
	await _wait(func(): return scene.combat.visible and scene.combat.hunts.has("racehob"), "sealed guide")
	var sealed: Button = scene.combat.hunts.racehob
	if not sealed.disabled or not "Follow the blue thread" in sealed.tooltip_text:
		_fail("guide missed the first objective")
		return
	_key(KEY_M)
	await _wait(func(): return not scene.combat.visible, "close guide")
	if not _check_trail("open"):
		_fail("thread at Iven's window")
		return
	scene._request_move(Vector2i(14, 1))
	await _wait(func(): return _at(Vector2i(14, 1)), "blue thread")
	if state.monsters.racehob.get("locked", false):
		if not scene.net.send_intent("fish", "pool2"):
			_fail("request perch")
			return
		await _wait(func(): return not state.monsters.racehob.get("locked", false), "den after perch")
	if not _check_trail("found"):
		_fail("den found")
		return
	await _duel()
	var expected := state.xp.duplicate()
	expected.attack += 20
	expected.fishing += 25
	expected.defence += 35
	await _journal(false)
	if expected != state.xp or not _check_trail("done"):
		_fail("once-only XP")
		return
	var inventory := state.inventory.duplicate()
	scene.net._ws.close(1001, "test rejoin")
	await _wait(func(): return not state.has_state, "disconnect")
	await _wait(func(): return state.has_state and scene.characters.has("Fern"), "rejoin")
	if not _check_trail("done") or state.quest("millrace").get("status") != "complete" or state.xp != expected or state.inventory != inventory or state.monsters.racehob.get("locked", false):
		_fail("lost completion")
		return
	await _wait(func(): return not state.players.has("Milo"), "observer verified rejoin")
	if not _write_shots():
		return
	scene.net.shutdown()
	scene.queue_free()
	await create_timer(0.2).timeout
	print("PASS Millrace discovery, knock cycle, practice, journal, rewards and rejoin")
	quit(0)
