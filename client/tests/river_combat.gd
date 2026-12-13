extends SceneTree
## Exercise the real encounter signal on a combined client. On the isolated
## audio branch the fixture emits the same signature. Pass -- --require-encounter
## to make absence of the panel's confirmed impact path a failure.
## --scene-hook checks the title scene for exactly one audio route.
## Add --require-contact to require the delayed route after migration. Use an
## isolated profile (APPDATA and LOCALAPPDATA under client/.godot on Windows).

const River := preload("res://scripts/audio/river_soundscape.gd")
const Effects := preload("res://scripts/audio/combat_sfx.gd")
const Encounter := preload("res://scripts/ui/encounter.gd")
signal fixture(kind: String, amount: int, local_target: bool)

var failures := 0
var panel: Control
var state := WorldState.new()
var received := []
var capture := AudioEffectCapture.new()


func _initialize() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		quit(1)
		return
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failures += 1


func _send(tick: int, events: Array, repeat := false) -> void:
	if not panel.has_signal("impact_cue"):
		if not repeat:
			for e: Array in events:
				fixture.emit(e[0], e[1], e[2] == "Fern" and e[0] in ["hurt", "ward"])
		return
	var impacts := []
	for e: Array in events:
		impacts.append({"tick": tick, "monster_id": "glimmer", "player": e[2],
			"kind": e[0], "amount": e[1], "absorbed": 3 if e[0] == "ward" else 0,
			"healed": 0, "final": false, "x": 14, "y": 8})
	var packet := {"type": "state", "v": 1, "tick": tick, "you": "Fern",
		"players": [{"name": "Fern", "x": 14, "y": 8, "action": "idle"},
			{"name": "Wren", "x": 15, "y": 8, "action": "idle"}],
		"nodes": [], "inventory": {}, "xp": {}, "impacts": impacts}
	if tick == 41 and events.size() == 2:
		packet.players[0].action = "duel"
		packet.players[0].monster_id = "glimmer"
		packet.players[0].technique = "power"
	var parsed := Protocol.parse(JSON.stringify(packet))
	_check(parsed.ok, "impact packet parses")
	if parsed.ok:
		state.apply(parsed.state)
		panel.call("consume_impacts", state)


func _peak(seconds: float) -> float:
	await create_timer(seconds).timeout
	var frames := capture.get_buffer(capture.get_frames_available())
	_check(not frames.is_empty() and capture.get_discarded_frames() == 0, "complete Dummy capture")
	var peak := 0.0
	for f in frames:
		peak = maxf(peak, maxf(absf(f.x), absf(f.y)))
	return peak


func _observer_mix(fx: Effects, r: River) -> void:
	r.set_enabled(true)
	fx.set_enabled(true, false)
	r._phrase_wait = 0.0
	# Move the listener, keeping the sound source at (14, 8).
	fx.set_listener(Vector2i(22, 8))
	_send(45, [["quick", 2, "Wren"]])
	_check(r._duck == 1.0 and r._hold == 0.0, "out of range preserves weather")
	fx.set_listener(Vector2i(18, 8))
	_send(46, [["quick", 2, "Wren"]])
	var mid := r._duck
	_check(mid < 1.0 and mid > River.DUCK and fx._impacts[2].playing, "soft observer duck")
	fx.set_listener(Vector2i(15, 8))
	_send(47, [["hurt", 2, "Wren"]])
	var near := r._duck
	_check(near < mid and near > River.DUCK and r._phrase_wait == 0.0, "nearby preserves phrase")
	for i in 10:
		r._process(0.1)
	_check(r._duck == 1.0, "river recovered")
	_send(48, [["quick", 2, "Wren"]])
	_check(r._duck == 1.0, "no reduction for dropped peer voice")
	_send(49, [["ward", 0, "Fern"]])
	_check(r._duck == River.DUCK and r._phrase_wait >= 5.0, "local emphasis")
	r._process(0.1)
	var hold := r._hold
	fx.stop_all()
	fx.set_listener(Vector2i(15, 8))
	_send(50, [["quick", 2, "Wren"]])
	_check(r._duck == River.DUCK and r._hold == hold, "peer cannot extend local emphasis")
	print("Observer mix at 1/4/8 tiles %.3f %.3f 1.000, local %.3f" % [near, mid, r._duck])
	fx.stop_all()


func _run() -> void:
	var main: Node
	var fx: Effects
	if OS.get_cmdline_user_args().has("--scene-hook"):
		var profile := OS.get_user_data_dir().replace("\\", "/").to_lower()
		if not profile.contains("/.godot/"):
			push_error("Scene test requires an isolated profile below .godot")
			quit(1)
			return
		main = load("res://scenes/main.tscn").instantiate()
		var config := ClientConfig.new()
		config.show_title = true
		main.set("config", config)
		root.add_child(main)
		main.get("welcome").music.stop()
		panel = main.get("combat")
		fx = main.get("sfx") as Effects
		if fx == null:
			push_error("Missing combat audio connection")
			quit(1)
			return
		fx.set_enabled(true, false)
		print("Scene hookup connected")
	else:
		panel = Encounter.new()
		root.add_child(panel)
		fx = Effects.new()
		root.add_child(fx)
	var real := panel.has_signal("impact_cue")
	_check(real or not OS.get_cmdline_user_args().has("--require-encounter"), "real encounter required")
	var cue := Signal(panel, "impact_cue") if real else fixture
	var r := River.new()
	root.add_child(r)
	if main == null:
		if real and panel.has_signal("impact"):
			panel.connect("impact", fx.confirmed_impact)
		else:
			cue.connect(fx.impact_cue)
	var delayed := panel.has_signal("impact") and panel.is_connected("impact", fx.confirmed_impact)
	_check(delayed != cue.is_connected(fx.impact_cue), "exactly one combat audio route")
	_check(delayed or not OS.get_cmdline_user_args().has("--require-contact"), "contact route required")
	if delayed:
		fx.combat_focus.connect(r.combat_focus)
		fx.set_listener(Vector2i(14, 8))
	else:
		cue.connect(r.impact_cue)
	print("River combat route ", "contact" if delayed else "immediate")
	cue.connect(func(kind: String, amount: int, local: bool) -> void: received.append([kind, amount, local]))
	r.set_enabled(true)
	r.set_music_enabled(true)
	r.set_listener(Grid.BRIDGE, 360, "rain")
	r._rng.seed = 917
	# Simulate cold preparation first. Capture only the real-time playback.
	for i in 1500:
		r._process(1.0 / 60.0)
		if r._voices[River.MUSIC].playing:
			break
	_check(r._voices[River.MUSIC].playing, "wet dawn music running")
	var slot := AudioServer.get_bus_effect_count(0)
	capture.buffer_length = 1.5
	AudioServer.add_bus_effect(0, capture)
	await create_timer(0.15).timeout
	capture.clear_buffer()
	var background := await _peak(0.28)
	_check(background > 0.001 and background < 0.21, "unmasked crossing")
	var pair := [["power", 4, "Fern"], ["hurt", 2, "Fern"]]
	_send(40, [])
	capture.clear_buffer()
	_send(41, pair)
	_send(41, pair, true)
	_send(39, pair, true)
	_check(received == [["power", 4, false], ["hurt", 2, true]], "ordered once only")
	_check(r._duck == River.DUCK, "duck begins during windup")
	if delayed:
		_check(fx._pending.size() == 2 and not fx._impacts[0].playing, "one delayed pair")
		await create_timer(0.45).timeout
		_check(fx._pending.is_empty(), "both contacts dispatched")
	_check(fx._impacts[0].playing and fx._impacts[1].playing, "reserved response and strike")
	var contact := await _peak(0.46)
	_check(contact > background and contact < 0.85, "combat has headroom")
	_send(42, [["ward", 0, "Wren"]])
	_check(received.back() == ["ward", 0, false], "observed ward")
	fx.stop_all()
	if delayed:
		fx.set_listener(Vector2i(14, 8))
	state.reset()
	if real:
		panel.call("reset_impacts")
	_send(40, [])
	_send(41, [["ward", 0, "Fern"]])
	_check(received.size() == 4 and received.back() == ["ward", 0, true] and fx._impacts[0].playing, "fresh connection at reused tick")
	await create_timer(0.46).timeout
	# Put a timber drop on the same frame as four impacts to exercise all nine.
	r._voices[River.DETAIL].stop()
	r._detail_wait = 0.0
	r._process(1.0 / 60.0)
	capture.clear_buffer()
	_send(43, [["quick", 12, "Fern"], ["power", 12, "Wren"], ["spark", 12, "Fern"], ["hurt", 12, "Fern"]])
	var active := 0
	for voice in fx._impacts + r._voices:
		if voice.playing:
			active += 1
	_check(active == 9, "overlap across both pools")
	var crowd := await _peak(0.45)
	_check(crowd > 0.05 and crowd < 0.85, "four impacts and weather have headroom")
	r.set_enabled(false)
	fx.set_enabled(false, false)
	await create_timer(0.15).timeout
	capture.clear_buffer()
	_send(44, pair)
	var muted := await _peak(0.18)
	_check(muted == 0.0, "mute holds across signal")
	AudioServer.remove_bus_effect(0, slot)
	if delayed:
		_observer_mix(fx, r)
	print("Source %s, peaks dBFS ambient %.2f pair %.2f crowd %.2f, %d active, muted %.4f" % [
		"Encounter" if real else "fixture", linear_to_db(background), linear_to_db(contact),
		linear_to_db(crowd), active, muted])
	r.set_enabled(true)
	fx.set_enabled(true, false)
	await create_timer(0.1).timeout
	_send(51, pair)
	var river_active := r.stop_all()
	var effects_active := fx.stop_all()
	_check(river_active and effects_active, "both pools drain")
	await create_timer(0.15).timeout
	r.free()
	if main != null:
		_check(main.get("net").status == NetClient.Status.IDLE, "stayed offline")
		main.free()
	else:
		fx.free()
		panel.free()
	await process_frame
	print("River combat: %d failures" % failures)
	quit(1 if failures else 0)
