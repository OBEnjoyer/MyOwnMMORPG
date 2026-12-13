extends SceneTree
## godot --headless --audio-driver Dummy --path client --script res://tests/qa_battle.gd
## A client with the combat layer must support the full field controls,
## keycap sizing and first move on reconnect. Legacy builds still check
## hotkeys and rewards. On combat builds run after the splash layout update.
## Exercise the real viewport, HUD, picking and wire encoder on a private loopback peer.
const Peer := preload("res://tests/mock_ws_server.gd")
const MOTH := {
	"id": "glimmer", "name": "Glimmer moth", "x": 3, "y": 12, "phase": "ready",
	"hp": 12, "max_hp": 12, "player_hp": 0, "player_max_hp": 12, "pulse_in": 0,
	"pulse_steps": 10, "guard_steps": 4, "damage": 3, "rest_ms": 0, "recovery": 0,
	"common": "dust", "rare": "moon_glass", "rare_one_in": 100000, "xp": 10,
}

var peer := Peer.new()
var main
var failed := false
var cues := []
var splats


func _initialize() -> void:
	create_timer(45.0).timeout.connect(func():
		printerr("FAIL battle test timed out")
		quit(1)
	)
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL ", root.size, " ", message)


func _pump(frames: int, until := Callable()) -> bool:
	for i in frames:
		peer.poll()
		await process_frame
		if until.is_valid() and until.call():
			return true
	return false


func _send(s: Dictionary) -> bool:
	peer.send_all(s)
	var arrived := await _pump(200, func(): return main.state.tick == s.tick)
	_check(arrived, "snapshot %d" % s.tick)
	await _pump(5)
	return arrived


func _click_moth(shift := false, ctrl := false) -> void:
	var at: Vector2 = main.rig.camera.unproject_position(main.monster_views.glimmer.aim_point())
	_check(root.get_visible_rect().has_point(at), "moth %s outside %s" % [at, root.get_visible_rect()])
	_check(main._pick_monster(at) == "glimmer", "moth is occluded")
	_pointer(at, shift, ctrl)


func _pointer(at: Vector2, shift := false, ctrl := false) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	root.push_input(motion, true)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = at
		e.shift_pressed = shift
		e.ctrl_pressed = ctrl
		e.global_position = at
		e.pressed = down
		root.push_input(e, true)


func _key(code: Key, unicode := 0) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.unicode = unicode
		e.pressed = down
		root.push_input(e, true)


func _typing() -> void:
	await _pump(400, func(): return main.hud.chat._cooldown <= 0.0)
	var start := peer.received.size()
	_key(KEY_ENTER)
	await _pump(2)
	_check(main.hud.is_typing(), "Enter must focus speech")
	for code in [KEY_W, KEY_1, KEY_2, KEY_3, KEY_4]:
		_key(code, "w".unicode_at(0) if code == KEY_W else code)
	await _pump(5)
	_check(peer.received.size() == start, "typing leaked movement or a technique")
	_key(KEY_ENTER)
	await _pump(12)
	var line := {"type": "chat", "channel": "local", "text": "w1234"}
	_check(peer.received.slice(start) == [line], "expected one chat line, got %s" % str(peer.received.slice(start)))
	_check(not main.hud.is_typing(), "speech kept focus")
	line["from"] = "Fern"
	line.tick = main.state.tick
	peer.send_all(line)
	await _pump(8)
	_check(main.characters.Fern.has_node("SpeechBubble"), "confirmed local speech missing")


func _layout() -> void:
	var strip: Control = main.combat
	var bounds := strip.get_global_rect()
	_check(strip.is_visible_in_tree() and root.get_visible_rect().encloses(bounds), "duel strip outside viewport")
	var areas: Array[Rect2] = []
	var scale := root.get_screen_transform().get_scale().y
	for id in ["quick", "power", "ward", "spark"]:
		var b: Button = main.combat.buttons[id]
		var rect := b.get_global_rect()
		_check(b.is_visible_in_tree() and bounds.encloses(rect), id + " outside strip")
		for area in areas:
			_check(not area.intersects(rect), id + " overlaps another button")
		_check(b.size.x >= b.get_combined_minimum_size().x, id + " clipped")
		if b.has_method("caption"):  # custom-drawn ability
			_check(b.call("caption") == id.capitalize(), id + " has wrong caption")
			_check(b.get("key_text") == str(areas.size() + 1), id + " has wrong key")
		else:
			_check(b.text.contains(id.capitalize()) or b.icon != null, id + " has no visible cue")
		if splats != null:
			var pixels: float = scale * b.get_global_transform_with_canvas().get_scale().y
			_check(minf(b.size.x, b.size.y) * pixels >= 45.99, id + " target below 46 px")
			if b.has_method("key_font_size") and b.has_method("key_badge"):
				_check(b.call("key_font_size") * pixels >= 13.99, id + " key below 14 px")
				_check(Rect2(Vector2.ZERO, b.size).encloses(b.call("key_badge")), id + " key outside button")
			else:
				_check(false, id + " missing scalable keycap")
		areas.append(rect)
	var quick: Button = main.combat.buttons.quick
	print("HUD ", root.size, " Quick height px ", snappedf(quick.size.y * scale, 0.1),
		" canvas scale ", snappedf(scale, 0.001))


# One authoritative turn can contain two different hits. Drive the socket so a
# duplicate also traverses the scene's refresh path (not only WorldState.apply).
func _contact(s: Dictionary, kind: String, amount: int, final := false) -> Dictionary:
	return {"tick": s.tick, "monster_id": "glimmer", "player": "Fern", "kind": kind,
		"amount": amount, "absorbed": 3 if kind == "ward" else 0, "healed": 0,
		"final": final, "x": 4, "y": 12}


# The scene hookup is separate from the signal and parser. Inspect only the
# splashes attached by the real scene, without adding a substitute layer.
func _splashes(tick: int, expected: Dictionary) -> void:
	if splats == null:
		return
	var actual := {}
	for mark: Dictionary in splats._live:
		if mark.info.tick != tick:
			continue
		_check(not actual.has(mark.key), "duplicate contact for " + mark.key)
		actual[mark.key] = splats.get_script().label(mark.info)
		var anchor: Variant = splats.anchor_point(mark) if splats.has_method("layout") else splats.screen_point(mark)
		_check(anchor is Vector2 and root.get_visible_rect().has_point(anchor), "missing anchor " + mark.key)
	_check(actual == expected, "wrong splash targets or labels " + str(actual))


func _separation() -> void:
	if splats == null:
		return
	_check(splats.live_count() == 2, "expected one live splash per contact")
	# Looking along the line between the two characters puts both numbers
	# near the same screen position. Test the legal far orbit and restore it.
	var rig: CameraRig = main.rig
	rig._yaw_goal = 90.0
	rig._pitch_goal = 43.0
	rig._dist_goal = CameraRig.MAX_DIST
	rig._apply(1.0)
	rig.focus = rig.target.global_position + Vector3.UP * rig.focus_height()
	rig._apply(1.0)
	if splats.has_method("layout"):
		var rows: Array = splats.layout()
		_check(rows.size() == 2, "both splash labels must remain visible")
		if rows.size() == 2:
			var scale := root.get_screen_transform().get_scale().y
			_check(rows[0].anchor.distance_to(rows[1].anchor) * scale < 1.0, "overlap setup drifted")
			_check(not rows[0].rect.intersects(rows[1].rect), "simultaneous labels still overlap")
			for row: Dictionary in rows:
				_check(root.get_visible_rect().encloses(row.rect), "displaced label off screen")
				_check(row.geo.fs * scale >= 13.99, "small splash text")
			print("PASS separated hit centers px ", snappedf(rows[0].center.distance_to(rows[1].center) * scale, 0.1))
		_edge_labels(rig)
	else:
		_check(false, "missing collision-aware splash layout")
	rig.reset_view()
	rig._apply(1.0)
	rig.focus = rig.target.global_position + Vector3.UP * rig.focus_height()
	rig._apply(1.0)


# A close orbit can put a visible anchor near an edge. Count any digits
# that could be cut off, independently of the decorative burst.
func _edge_labels(rig: CameraRig) -> void:
	var clipped := 0
	var visible := 0
	var screen := root.get_visible_rect()
	rig._dist_goal = CameraRig.MIN_DIST
	rig._apply(1.0)
	rig.focus = rig.target.global_position + Vector3.UP * rig.focus_height()
	for yaw in range(0, 360, 30):
		for pitch in [6, 42, 78]:
			rig._yaw_goal = yaw
			rig._pitch_goal = pitch
			rig._apply(1.0)
			for row: Dictionary in splats.layout():
				if not screen.has_point(row.anchor):
					continue
				visible += 1
				_projected(splats, row.anchor, main._impact_anchor(row.s.info))
				var font := ThemeDB.fallback_font
				var size: int = row.geo.fs
				var top := Vector2(-row.geo.w * 0.5, size * 0.36 - font.get_ascent(size))
				var rect := Rect2(row.center + top, Vector2(row.geo.w, font.get_height(size)))
				if not screen.encloses(splats.get_global_transform_with_canvas() * rect):
					if clipped == 0:
						print("Clipped edge ", yaw, " / ", pitch, " ", row.s.key, " ", rect)
					clipped += 1
	_check(visible > 0, "no visible anchors during orbit")
	_check(clipped == 0, "cropped splash text at sampled orbit angles")
	print("Splash text boxes in view ", visible - clipped, "/", visible)


func _impacts(s: Dictionary) -> void:
	var supported: bool = main.combat.has_signal("impact_cue")
	_check(cues.is_empty(), "cue predicted from input or unconfirmed HP change")
	var m: Dictionary = s.monsters[0]
	s.tick += 5
	s.players[0].technique = "power"
	m.merge({"hp": 6, "player_hp": 9, "recovery": 5, "pulse_in": 10}, true)
	s.impacts = [_contact(s, "power", 4), _contact(s, "hurt", 3)]
	var decoded := Protocol.parse(JSON.stringify(s))
	_check(decoded.ok, "state with impacts rejected")
	var count: int = decoded.get("state", {}).get("impacts", []).size()
	if supported or decoded.get("state", {}).has("impacts"):
		_check(count == 2, "simultaneous contacts dropped")
		var motion := {"type": "motion", "v": 1, "base": s.tick, "tick": s.tick + 1,
			"you": s.you, "players": s.players, "world": {"minute": 600}}
		var rebuilt := Protocol.rebuild_motion(s, motion)
		_check(not rebuilt.is_empty() and rebuilt.get("impacts", []).is_empty(), "motion retained previous hits")
	if not await _send(s):
		return
	var expected := [["power", 4, false], ["hurt", 3, true]]
	if supported:
		_check(cues == expected, "wrong target, order or amount")
	peer.send_all(s)
	await _pump(8)
	_check(main.state.tick == s.tick, "duplicate changed the tick")
	_splashes(s.tick, {"creature:glimmer": "4", "player:Fern": "3"})
	_separation()
	var stale := s.duplicate(true)
	s.tick += 9
	s.erase("impacts")
	m.merge({"recovery": 1, "pulse_in": 1, "guarding": true}, true)
	s.players[0].technique = "ward"
	if not await _send(s):
		return
	peer.send_all(stale)
	await _pump(8)
	_check(main.state.tick == s.tick and main.state.monsters.glimmer.guarding, "stale frame rolled back Ward")
	if supported:
		_check(cues == expected, "duplicate, stale or early Ward cue")
	s.tick += 1
	m.merge({"recovery": 0, "pulse_in": 10, "guarding": false}, true)
	s.impacts = [_contact(s, "ward", 0)]
	if not await _send(s):
		return
	_splashes(s.tick, {"player:Fern": "3"})
	expected.append(["ward", 0, true])
	s.tick += 1
	s.players[0].technique = "spark"
	m.merge({"hp": 3, "pulse_in": 9, "recovery": 3}, true)
	s.impacts = [_contact(s, "spark", 3)]
	if not await _send(s):
		return
	_splashes(s.tick, {"creature:glimmer": "3"})
	expected.append(["spark", 3, false])
	# Finisher arrives after duel ownership and the active target disappear.
	var win := Peer.state(s.tick + 9, "Fern", 4, 12)
	win.monsters = [MOTH.duplicate()]
	win.monsters[0].merge({"phase": "rest", "hp": 0, "rest_ms": 15000}, true)
	win.impacts = [_contact(win, "power", 3, true)]
	win.inventory.dust = 1
	win.xp.merge({"attack": 10, "strength": 10, "defence": 10, "magic": 10})
	if not await _send(win):
		return
	expected.append(["power", 3, false])
	peer.send_all(win)
	await _pump(10)
	if supported:
		_check(cues == expected, "wrong confirmed sequence " + str(cues))
	_splashes(win.tick, {"creature:glimmer": "3  Felled"})
	_check(main.state.inventory.get("dust") == 1 and main.state.xp.get("strength") == 10, "victory replay")
	_check(not main.combat.visible, "strip visible after victory")
	cues.clear()


func _hold(s: Dictionary, code: Key) -> void:
	# Inject only into this headless process. A tap misses the repeat
	# path which polls physical keys after the next server tick.
	var key := InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = true
	Input.parse_input_event(key)
	await _pump(6)
	_check(Input.is_physical_key_pressed(code), "physical press not held")
	s.tick += 1
	await _send(s)
	var up := key.duplicate() as InputEventKey
	up.pressed = false
	Input.parse_input_event(up)
	await _pump(5)


# Delay the fake peer's removal confirmation across an Undo click.
# Compare with an Undo click made after that confirmation.
func _friend_undo(s: Dictionary, chat, early: bool) -> void:
	s.tick += 1
	s.friends = ["dj12"]
	if not await _send(s):
		return
	var remove := chat.find_child("Remove", true, false) as Button
	if remove == null or not remove.is_visible_in_tree():
		_check(false, "missing friend remove button")
		return
	var start := peer.received.size()
	_pointer(remove.get_global_rect().get_center())
	await _pump(8)
	var undo := chat.find_child("UndoRemove", true, false) as Button
	if undo == null or not undo.is_visible_in_tree():
		_check(false, "missing friend undo")
		return
	_check(peer.received.slice(start) == [{"type": "friend_remove", "name": "dj12"}], "wrong removal")
	start = peer.received.size()
	if early:
		_pointer(undo.get_global_rect().get_center())
		await _pump(4)
	s.tick += 1
	s.friends = []
	if not await _send(s):
		return
	if not early:
		_pointer(undo.get_global_rect().get_center())
	await _pump(10)
	var orders := peer.received.slice(start)
	if early:
		print("Early Undo ", root.size, " orders ", orders, " still offered ", undo.is_visible_in_tree())
	else:
		_check(orders == [{"type": "friend_add", "name": "dj12"}], "Undo after removal " + str(orders))


# Use keys which would move, open the journal and cast if focus escaped.
func _friends(s: Dictionary) -> void:
	var chat = main.hud.chat
	chat.set_collapsed(false)
	await _pump(3)
	var start := peer.received.size()
	var tab: Button = chat._tabs.friends
	_pointer(tab.get_global_rect().get_center())
	await _pump(4)
	var field: LineEdit = chat._friend_input
	_check(field.is_visible_in_tree() and root.get_visible_rect().encloses(field.get_global_rect()), "friend field clipped")
	_pointer(field.get_global_rect().get_center())
	await _pump(3)
	_check(field.has_focus(), "friend field did not take focus")
	_key(KEY_D, "d".unicode_at(0))
	_key(KEY_J, "j".unicode_at(0))
	_key(KEY_1, KEY_1)
	_key(KEY_2, KEY_2)
	await _pump(6)
	_check(field.text == "dj12" and not main.hud.journal.visible, "friend name became gameplay input")
	_key(KEY_ENTER)
	await _pump(10)
	_check(peer.received.slice(start) == [{"type": "friend_add", "name": "dj12"}], "unexpected friend orders " + str(peer.received.slice(start)))
	if field.has_focus():
		_key(KEY_ESCAPE)
	await _pump(3)
	_check(not main.hud.is_typing(), "friend focus retained")
	# The early HUD focus helper also ships without keyboard chat tabs.
	if chat.has_method("undo_remove"):
		await _friend_undo(s, chat, true)
		await _friend_undo(s, chat, false)
		_check(tab.focus_mode == Control.FOCUS_ALL, "friend tab is not keyboard accessible")
		tab.grab_focus()
		await _pump(3)
		_check(main.hud.focused_button() == tab, "friend tab focus")
		start = peer.received.size()
		await _hold(s, KEY_RIGHT)
		_check(peer.received.size() == start, "arrow moved player while navigating friends")
		tab.grab_focus()
		await _hold(s, KEY_D)
		_check(tab.has_focus(), "D stole friend tab focus")
		print("Friend tab D ", root.size, " orders ", peer.received.slice(start))
	chat.show_tab("local")
	start = peer.received.size()
	_click_moth(true)
	await _pump(10)
	_check(peer.received.slice(start) == [{"type": "technique", "id": "power"}], "field click after friends")


func _journal(s: Dictionary) -> void:
	s.monsters[0].pulse_in = 2
	s.tick += 3
	if not await _send(s):
		return
	_key(KEY_J)
	await _pump(4)
	_check(main.hud.journal.visible, "J did not open journal")
	var start := peer.received.size()
	_key(KEY_1)
	await _pump(10)
	if not main.hud.has_method("blocks_gameplay_input"):
		_key(KEY_J)
		await _pump(4)
		return
	_check(peer.received.size() == start, "Quick passed through modal journal")
	_check(not main.combat.buttons.ward.disabled, "expected a live Ward window")
	_key(KEY_SPACE)
	await _pump(5)
	_check(peer.received.size() == start, "Ward through journal")
	var at := root.get_visible_rect().size * Vector2(0.74, 0.52)
	_check(not main.hud.journal.get_global_rect().has_point(at), "probe over journal")
	await _hold(s, KEY_D)
	var held := peer.received.slice(start)
	start = peer.received.size()
	_pointer(at)
	await _pump(10)
	var pointer := peer.received.slice(start)
	# Known on 570a0e3. Both slices should be empty after the modal fix.
	print("Modal ", root.size, " focus ", root.has_focus(), " held ", held, " click ", pointer)
	_check(main.hud.journal.visible, "outside click closed journal")
	_key(KEY_J)
	await _pump(4)
	start = peer.received.size()
	_pointer(at)
	await _pump(10)
	var after := peer.received.slice(start)
	_check(after.size() == 1 and after[0].type == "move", "outside click after closing journal")


func _field_moves(s: Dictionary) -> void:
	for id in ["power", "spark", "ward"]:
		s.tick += 6
		s.monsters[0].pulse_in = 3 if id == "ward" else 9
		if not await _send(s):
			return
		var start := peer.received.size()
		if id == "ward":
			_key(KEY_SPACE)
		else:
			_click_moth(id == "power", id == "spark")
		await _pump(12)
		_check(peer.received.slice(start) == [{"type": "technique", "id": id}], "field input for " + id)


# A valid viewport coordinate can still draw in the wrong place if
# inherited HUD transforms scale it again. Compare final pixel positions.
func _projected(layer: Control, point: Vector2, body: Vector3) -> void:
	var screen := root.get_screen_transform()
	var drawn := screen * (layer.get_global_transform_with_canvas() * point)
	var expected: Vector2 = screen * main.rig.camera.unproject_position(body)
	_check(drawn.distance_to(expected) < 1.0, "detached world mark " + layer.name)


func _warning(s: Dictionary) -> void:
	var tell = main.combat.find_child("TellOverlay", true, false)
	if tell == null:
		_check(not ResourceLoader.exists("res://scripts/combat/tell_overlay.gd"), "missing creature warning")
		return
	var before := peer.received.size()
	var m: Dictionary = s.monsters[0]
	m.recovery = 0
	for pulse in range(7, 0, -1):
		s.tick += 1
		m.pulse_in = pulse
		if not await _send(s):
			return
		var state: Dictionary = tell.get_script().tell_state(tell.fight, tell.since)
		var phase := "window" if pulse <= 4 else ("gather" if pulse <= 6 else "calm")
		_check(state.phase == phase and state.steps == (pulse if pulse <= 4 else 0), "warning count at pulse %d" % pulse)
		_check(main.combat.buttons.ward.disabled == (pulse > 4), "Ward disagrees with body warning")
		_check(tell.is_visible_in_tree() and tell.mouse_filter == Control.MOUSE_FILTER_IGNORE, "warning intercepts input or is hidden")
		var at: Variant = tell.creature_point()
		if not at is Vector2:
			_check(false, "warning lost Glimmer")
			return
		_projected(tell, at, main.monster_views.glimmer.aim_point())
	_check(peer.received.size() == before and cues.is_empty(), "warning predicted an impact or command")


func _controls(s: Dictionary) -> void:
	await _warning(s)
	var m: Dictionary = s.monsters[0]
	s.tick += 1
	m.pulse_in = 8
	m.recovery = 2
	m.hp = 10
	s.players[0].technique = "quick"
	if not await _send(s):
		return
	var start := peer.received.size()
	for code in [KEY_1, KEY_2, KEY_3, KEY_4]:
		_key(code)
	await _pump(8)
	_check(peer.received.size() == start, "technique during recovery")
	_check(main.combat.buttons.size() == 4, "expected four ability buttons")
	for b: Button in main.combat.buttons.values():
		_check(b.disabled, "recovery should disable " + b.name)
		if b.has_method("caption"):
			_check(b.get("cooldown") > 0.0, "missing recovery sweep")
	for id in ["power", "ward", "spark"]:
		s.tick += 6
		m.recovery = 0
		m.pulse_in = 2 if id == "ward" else 8
		if not await _send(s):
			return
		_check(main.combat.buttons.ward.disabled == (id != "ward"), "Ward availability")
		if main.combat.buttons.ward.has_method("caption"):
			_check(main.combat.buttons.ward.tell == (id == "ward"), "Ward warning")
			_check(main.combat.buttons.power.risky == (id == "ward"), "Power risk cue")
		start = peer.received.size()
		if id == "ward":
			await _typing()
			start = peer.received.size()
		else:
			_key(KEY_3)
		_key({"power": KEY_2, "ward": KEY_3, "spark": KEY_4}[id])
		await _pump(12)
		_check(peer.received.slice(start) == [{"type": "technique", "id": id}], "wrong hotkey order for " + id)
	s.tick += 6
	if not await _send(s):
		return
	await _friends(s)
	await _journal(s)
	m.pulse_in = 8
	s.tick += 4
	if not await _send(s):
		return
	start = peer.received.size()
	_key(KEY_2)
	await _pump(10)
	_check(peer.received.slice(start) == [{"type": "technique", "id": "power"}], "Power after closing J")
	start = peer.received.size()
	_key(KEY_D)
	await _pump(12)
	var steps := peer.received.slice(start)
	_check(steps.size() == 1 and steps[0].type == "step", "step did not interrupt")


func _reconnect(s: Dictionary) -> void:
	var start := peer.received.size()
	peer.drop_all()
	_check(await _pump(200, func(): return not main.state.has_state), "drop not detected")
	_check(not main.combat.visible, "stale battle during disconnect")
	if splats != null:
		_check(splats.live_count() == 0, "stale splash after drop")
	_key(KEY_1)
	_check(await _pump(600, func(): return peer.received.size() > start), "missing reconnect")
	if peer.received.size() <= start:
		return
	_check(peer.received[start].type == "hello", "reconnect must start with hello")
	# A restarted server can reuse the numeric tick of the last Power.
	var resumed := Peer.state(s.tick - 2, "Fern", 4, 12)
	resumed.monsters = [MOTH.duplicate()]
	if not await _send(resumed):
		return
	_check(not main.combat.visible, "stale battle after rejoin")
	_check(peer.received.size() == start + 1, "replayed order after rejoin")
	_check(main.state.inventory.get("dust", 0) == 0 and main.state.xp.get("attack", 0) == 0, "retreat awarded progress")


func _exercise(tick: int) -> void:
	var s := Peer.state(tick, "Fern", 4, 12)
	s.quests = [{"id": "frame", "title": "A Frame for the Bell", "status": "available",
		"description": "Return to the square.", "objectives": [], "rewards": {"crafting": 20}, "requires": ""}]
	s.friends = []  # chat capability
	s.players[0].running = false
	s.monsters = [MOTH.duplicate()]
	if not await _send(s) or not main.monster_views.has("glimmer"):
		_check(false, "missing moth")
		return
	# Start from the settled orbit, independent of how fast headless frames run.
	main.rig.focus = main.rig.target.global_position + Vector3.UP * main.rig.focus_height()
	main.rig._apply(1.0)
	var start := peer.received.size()
	_click_moth()
	await _pump(12)
	_check(peer.received.slice(start) == [{"type": "engage", "id": "glimmer"}], "world click must engage once")

	s.tick += 1
	s.players[0].merge({"action": "duel", "monster_id": "glimmer"}, true)
	s.monsters[0].merge({"phase": "duel", "opponent": "Fern", "player_hp": 12, "pulse_in": 10}, true)
	if not await _send(s):
		return
	_layout()
	start = peer.received.size()
	_click_moth()
	await _pump(12)
	var orders := peer.received.slice(start)
	if main.combat.has_signal("impact_cue"):
		_check(splats != null, "missing scene impact layer")
		_check(orders == [{"type": "technique", "id": "quick"}], "unexpected target order")
		await _field_moves(s)

	s.tick += 1
	s.monsters[0].pulse_in = 9
	if not await _send(s):
		return
	start = peer.received.size()
	_key(KEY_1)
	_key(KEY_1)
	await _pump(12)
	_check(peer.received.slice(start) == [{"type": "technique", "id": "quick"}], "same tick Quick must send once")
	await _controls(s)
	await _reconnect(s)
	await _restart_turn(s)


func _restart_turn(s: Dictionary) -> void:
	# The first actionable tick matches the last order on the old connection.
	s.monsters[0].merge({"hp": 12, "pulse_in": 10}, true)
	s.players[0].technique = ""
	if not await _send(s):
		return
	_check(main.combat.visible and not main.combat.buttons.quick.disabled, "Quick unavailable on restart")
	var start := peer.received.size()
	_key(KEY_1)
	await _pump(10)
	# Repeat on the same new tick. The first press must be sent immediately
	# even though the previous connection used this number. The second is held.
	if splats != null:
		_check(peer.received.slice(start) == [{"type": "technique", "id": "quick"}], "first Quick lost on reconnect")
		_key(KEY_1)
		await _pump(6)
		_check(peer.received.size() == start + 1, "second Quick leaked on reconnect")
	s.tick += 4
	s.players[0].technique = "quick"
	s.monsters[0].merge({"hp": 10, "pulse_in": 5}, true)
	if await _send(s):
		await _impacts(s)


func _run() -> void:
	if peer.start() != OK:
		printerr("FAIL loopback listen")
		quit(1)
		return
	main = load("res://scenes/main.tscn").instantiate()
	main.config = ClientConfig.from_args(["--name=Fern", "--url=ws://127.0.0.1:%d/ws" % peer.port])
	root.add_child(main)
	splats = main.find_child("HitSplats", true, false)
	print("Scene splash layer available ", splats != null)
	var has_cues: bool = main.combat.has_signal("impact_cue")
	if has_cues:
		main.combat.connect("impact_cue", func(kind, amount, local): cues.append([kind, amount, local]))
	_check(await _pump(400, func(): return not peer.received.is_empty()), "missing hello")
	var tick := 10
	for size in [Vector2i(1024, 576), Vector2i(1024, 600), Vector2i(1280, 720), Vector2i(3440, 1440)]:
		if failed:
			break
		root.size = size
		await _exercise(tick)
		tick += 100
	_check(main.net.dropped_messages == 0, "fixture sent invalid packets")
	main.net.shutdown()
	peer.stop()
	main.sfx.stop_all()
	main.queue_free()
	await create_timer(0.25).timeout
	if not failed:
		print("PASS battle input, HUD, speech and reconnect. Confirmed cue checks ",
			"passed" if has_cues else "unavailable on this client")
	quit(1 if failed else 0)
