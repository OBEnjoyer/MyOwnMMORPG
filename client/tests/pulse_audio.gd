extends SceneTree
## Full and compact v1 snapshots. No server, real profile or speakers.
const Pulse := preload("res://scripts/audio/pulse_sfx.gd")
const CASES := [
	["reed", "", 8, 13, 10], ["glimmer", "", 10, 3, 12], ["mire", "", 8, 18, 11],
	["veil", "swell", 10, 31, 4], ["veil", "rush", 7, 31, 4],
	["weaver", "toll", 12, 41, 23], ["weaver", "echo", 7, 41, 23],
	["weaver", "aftertone", 6, 41, 23],
]
var sound := Pulse.new()
var state := WorldState.new()
var failures := 0
var tick := 0


func _initialize() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		sound.free()
		quit(1)
		return
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _packet(row: Array, left: int, window := 4, guarding := false) -> Dictionary:
	tick += 1
	var foe := {"id": row[0], "name": "Test", "x": row[3], "y": row[4], "phase": "duel",
		"opponent": "Fern", "hp": 8, "max_hp": 12, "player_hp": 6, "player_max_hp": 12,
		"pulse_in": left, "pulse_steps": row[2], "guard_steps": window, "guarding": guarding,
		"rest_ms": 0, "xp": 10, "rare_one_in": 100000, "damage": 3, "recovery": 0}
	var me := {"name": "Fern", "x": row[3] - 1, "y": row[4], "action": "duel"}
	var raw := {"type": "state", "v": 1, "you": "Fern", "tick": tick, "players": [me],
		"nodes": [], "inventory": {}, "xp": {}, "monsters": []}
	if row[0] == "reed":
		raw.encounter = foe
	else:
		me.monster_id = row[0]
		if row[1] != "":
			foe.rhythm = row[1]
		raw.monsters.append(foe)
	return raw


func _observe(raw: Dictionary) -> bool:
	var parsed := Protocol.parse(JSON.stringify(raw))
	_check(parsed.ok, "snapshot parses")
	if not parsed.ok:
		return false
	state.apply(parsed.state)
	return sound.observe(state, parsed.state)


func _reset() -> void:
	sound.stop_all()
	state.reset()
	tick = 0


func _cycles() -> void:
	var pulses := 0
	var max_us := 0
	var previous := {}
	for row: Array in CASES:
		for window in [4, 5]:
			_reset()
			for cycle in 2:
				for left in range(row[2], 0, -1):
					var raw := _packet(row, left, window)
					var heard := _observe(raw)
					_check(heard == (left == window), "opening %s %d/%d" % [row[0], left, window])
					for frame in 6:
						if not sound.is_processing():
							break
						var start := Time.get_ticks_usec()
						sound._process(1.0 / 24.0)
						max_us = maxi(max_us, Time.get_ticks_usec() - start)
					_check(not _observe(raw), "duplicate is silent")
					if heard:
						pulses += 1
						var p := sound._voice
						_check(p.playing and p.stream == sound._bank[row[0]], "correct stream")
						_check(p.pitch_scale != previous.get(row[0], 0.0), "different adjacent pitch")
						previous[row[0]] = p.pitch_scale
						_check(p.volume_db <= -21 and p.stream.get_length() / p.pitch_scale < 0.25, "quiet one-tick decay")
			await process_frame
	_check(pulses == 32 and sound.get_child_count() == 1, "one bounded warning player")
	var bytes := 0
	var hashes := {}
	for clip: AudioStreamWAV in sound._bank.values():
		var data := clip.data
		hashes[hash(data)] = true
		bytes += data.size()
		_check(clip.loop_mode == AudioStreamWAV.LOOP_DISABLED, "one-shot")
		_check(data.decode_s16(0) == 0 and data.decode_s16(data.size() - 2) == 0, "endpoints silent")
		var peak := 0
		for i in Pulse.FRAMES:
			peak = maxi(peak, absi(data.decode_s16(i * 2)))
		_check(peak > 6000 and peak < 26000, "sample headroom")
	_check(hashes.size() == 5 and bytes <= 24 * 1024, "five original clips")
	print("Pulse openings %d, five clips %d bytes, largest block %d us" % [pulses, bytes, max_us])


func _interruptions() -> void:
	_reset()
	var moth: Array = CASES[1]
	_check(not _observe(_packet(moth, 2)), "late join")
	var peer := _packet(moth, 4)
	peer.monsters[0].opponent = "Oak"
	_check(not _observe(peer), "no warning for another player")
	_check(_observe(_packet(moth, 4)), "new local duel")
	var old := _packet(moth, 3)
	old.tick = 1
	_check(not _observe(old) and sound._voice.playing, "stale snapshot cannot interrupt")
	_check(not _observe(_packet(moth, 3, 4, true)) and not sound._voice.playing, "guard cuts warning")
	_observe(_packet(moth, 5))
	_check(not _observe(_packet(moth, 4, 4, true)), "already guarding")
	_observe(_packet(moth, 5))
	sound.set_enabled(false)
	_check(not _observe(_packet(moth, 4)), "muted window")
	sound.set_enabled(true)
	_check(not _observe(_packet(moth, 3)), "no delayed sound")
	var locked := _packet(moth, 4)
	locked.monsters[0].locked = true
	_check(not _observe(locked), "locked creature")
	_check(_observe(_packet(CASES[0], 4)), "sprite starts")
	var absent := _packet(CASES[0], 3)
	absent.erase("encounter")
	_check(not _observe(absent) and not sound._voice.playing, "no retained sprite")
	_check(_observe(_packet(moth, 4)), "new warning")
	var leave := _packet(moth, 3)
	leave.players[0].action = "walk"
	_check(not _observe(leave) and not sound._voice.playing, "retreat")
	_reset()
	_check(_observe(_packet(moth, 4)), "reused tick")
	_check(sound.stop_all() and not sound.stop_all() and not sound.is_processing(), "disconnect drains once")


func _height(actor: CharacterView, bone: String) -> float:
	var rig := actor._rig
	var point := rig.get_bone_global_pose(rig.find_bone(bone)).origin
	return actor.to_local(rig.global_transform * point).y


func _step(actor: CharacterView, fps: int, seconds: float) -> void:
	for frame in ceili(seconds * fps):
		actor._process(1.0 / fps)


func _pose(actor: CharacterView) -> void:
	var me := state.local_player()
	var m: Dictionary = state.monsters.get(me.monster_id, state.encounter)
	actor.set_server_state(Vector2i(me.x, me.y), me.action)
	actor.guarding = m.guarding
	actor.set("threat", m.opponent == state.you and m.pulse_in > 0 and m.pulse_in <= m.guard_steps and not m.guarding)


func _peak(capture: AudioEffectCapture) -> float:
	await create_timer(0.33).timeout
	var frames := capture.get_buffer(capture.get_frames_available())
	_check(not frames.is_empty() and capture.get_discarded_frames() == 0, "complete silent capture")
	var peak := 0.0
	for sample in frames:
		peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
	return peak


# Combined client only. Route confirmed contacts through the real panel,
# leaving the warning component independent of the impact signals.
func _motion() -> void:
	var actor := CharacterView.new()
	var panel: Control = preload("res://scripts/ui/encounter.gd").new()
	if actor.get("threat") == null or not actor.has_method("react_to_impact") or not panel.has_signal("impact_cue"):
		_check(false, "requires MOTION-07 and Encounter")
		actor.free()
		panel.free()
		return
	var fx := preload("res://scripts/audio/combat_sfx.gd").new()
	root.add_child(fx)
	root.add_child(panel)
	root.add_child(actor)
	actor.setup("Fern", true, Vector2i(2, 12))
	actor.set_process(false)
	actor.gather_target = Grid.tile_to_world(Vector2i(3, 12))
	fx.set_enabled(true, false)
	var impacts := []
	panel.connect("impact", Callable(actor, "react_to_impact"))
	panel.connect("impact_cue", fx.impact_cue)
	panel.connect("impact_cue", func(kind: String, amount: int, mine: bool) -> void:
		impacts.append([kind, amount, mine]))
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 1.5
	var slot := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0, capture)
	await process_frame
	await process_frame
	var moth: Array = CASES[1]
	for fps in [24, 60, 120]:
		_reset()
		panel.call("reset_impacts")
		impacts.clear()
		_observe(_packet(moth, 5))
		_pose(actor)
		_step(actor, fps, 1.0)
		var hand := _height(actor, "WristR")
		var heel := _height(actor, "AnkleL")
		capture.clear_buffer()
		var raw := _packet(moth, 4)
		_check(_observe(raw) and sound._voice.playing, "cue at accepted warning")
		_pose(actor)
		_step(actor, fps, 0.15)
		_check(_height(actor, "WristR") - hand > 0.02 and _height(actor, "AnkleL") - heel > 0.008,
			"hands and heel rise with cue")
		var frame := {"type": "motion", "v": 1, "you": "Fern", "base": tick, "tick": tick + 1,
			"players": raw.players, "world": {"minute": 830, "weather": "rain"}}
		tick += 1
		_check(not _observe(Protocol.rebuild_motion(raw, frame)), "retained window stays quiet")
		panel.call("consume_impacts", state)
		_check(impacts.is_empty(), "pose does not resolve hit")
		var warning := await _peak(capture)
		_check(warning > 0.008 and warning < 0.08, "warning level")
		var block: bool = fps != 60
		_observe(_packet(moth, 2, 4, block))
		_pose(actor)
		_step(actor, fps, 0.2)
		_check((float(actor.get("_alert")) < 0.05) == block, "guard replaces alert")
		_observe(_packet(moth, 1, 4, block))
		var result := _packet(moth, 10)
		var kind := "ward" if block else "hurt"
		result.impacts = [{"tick": tick, "monster_id": "glimmer", "player": "Fern",
			"kind": kind, "amount": 0 if block else 3, "absorbed": 3 if block else 0,
			"healed": 0, "final": false, "x": 2, "y": 12}]
		_check(not _observe(result), "silent pulse boundary")
		_pose(actor)
		capture.clear_buffer()
		panel.call("consume_impacts", state)
		panel.call("consume_impacts", state)
		_check(impacts == [[kind, 0 if block else 3, true]] and fx._impacts[0].playing,
			"one confirmed sound across duplicate delivery")
		_check(actor.get("_react_kind") == ("block" if block else "hurt"), "same frame reaction")
		var hit := await _peak(capture)
		_check(hit > warning and hit < 0.4, "room for contact")
		print("Pulse %d fps warning %.2f %s %.2f dBFS" % [fps, linear_to_db(warning), kind, linear_to_db(hit)])
	AudioServer.remove_bus_effect(0, slot)
	fx.stop_all()
	panel.free()
	fx.free()
	actor.free()


# Story prototype only, using the proposed normalized WorldState shape.
# Neither the real Protocol nor its live creature list is altered.
func _paddle(count: int, left: int, change := {}) -> bool:
	var row := ["racehob", "knock%d" % count, 3 * (count + 1), 15, 1]
	var proposed := _packet(row, left)
	var m: Dictionary = proposed.monsters[0]
	m.merge(change, true)
	state.apply(proposed)
	return sound.observe(state, proposed)


func _millrace() -> void:
	_reset()
	var knocks := []
	var max_us := 0
	for count in [3, 2, 3, 1]:
		var span: int = 3 * (count + 1)
		var beats := []
		for left in range(span, 0, -1):
			var heard := _paddle(count, left)
			if heard:
				beats.append(left)
				_check(sound._voice.playing and sound._voice.stream == sound._bank.racehob, "paddle only")
				_check((sound._voice.pitch_scale > 1.0) == (left == 3), "last knock lifts")
			for frame in 6:
				if not sound.is_processing():
					break
				var start := Time.get_ticks_usec()
				sound._process(1.0 / 24.0)
				max_us = maxi(max_us, Time.get_ticks_usec() - start)
		knocks.append(beats)
		await process_frame
	_check(knocks == [[9, 6, 3], [6, 3], [9, 6, 3], [3]], "3/2/3/1 and silence on pulse")
	var clip: AudioStreamWAV = sound._bank.racehob
	var data := clip.data
	var peak := 0
	for i in Pulse.FRAMES:
		peak = maxi(peak, absi(data.decode_s16(2 * i)))
	_check(peak > 10000 and peak < 26000 and clip.loop_mode == AudioStreamWAV.LOOP_DISABLED, "paddle peak")
	_check(data.decode_s16(0) == 0 and data.decode_s16(data.size() - 2) == 0, "paddle taper")
	_check(sound._bank.size() == 6 and sound.get_child_count() == 1, "same voice and one new clip")
	_reset()
	_check(not _paddle(3, 7) and _paddle(3, 6), "join between beats")
	_check(not _paddle(3, 6), "held frame")
	_check(not _paddle(3, 2), "skip missing knock")
	_check(not _paddle(2, 6, {"rhythm": "knock3"}), "inconsistent span")
	_check(not _paddle(2, 3, {"locked": true}), "hidden den")
	_check(not _paddle(2, 6, {"opponent": "Oak"}), "no peer prompts")
	_check(_paddle(2, 6) and not _paddle(2, 5, {"phase": "rest"}) and not sound._voice.playing, "interruption")
	_check(not _paddle(2, 3, {"guarding": true}), "guarded")
	sound.set_enabled(false)
	_check(not _paddle(3, 9), "muted knock")
	sound.set_enabled(true)
	_check(not _paddle(3, 9) and not _paddle(3, 8), "no replay after mute")
	_check(_paddle(3, 6) and sound.stop_all(), "disconnect drains")
	_check(not sound._voice.playing and not sound.is_processing(), "no pending knocks")
	print("Pulse millrace fixture %s, peak %d, max block %d us" % [knocks, peak, max_us])


# Integrated display check. The reed sprite has its own HUD. Only the four
# current monster ids and their seven rhythm rows use TellOverlay.
func _overlay() -> void:
	var panel: Control = preload("res://scripts/ui/encounter.gd").new()
	root.add_child(panel)
	var tell: Variant = panel.get("tell")
	if not is_instance_valid(tell) or not tell.has_method("tell_state"):
		_check(false, "requires integrated TellOverlay")
		panel.free()
		return
	var matched := 0
	var anticipation := 0
	for row: Array in CASES:
		if row[0] == "reed":
			continue
		for window in [4, 5]:
			_reset()
			var prior := ""
			for left in range(row[2], 0, -1):
				var cue := _observe(_packet(row, left, window))
				panel.call("refresh", state)
				var visible: Dictionary = tell.call("tell_state", tell.fight, 0.0)
				var phase: String = visible.phase
				var opening := phase == "window" and prior != "window"
				_check(cue == opening, "display and audio agree for " + row[0])
				if phase == "gather":
					anticipation += 1
					_check(not cue, "visual approach is silent")
				if cue:
					matched += 1
					_check(visible.steps == window and panel.get("buttons").ward.tell, "initial ring and Ward icon")
				prior = phase
			_observe(_packet(row, window + 1, window))
			var guarded := _observe(_packet(row, window, window, true))
			panel.call("refresh", state)
			var raised: Dictionary = tell.call("tell_state", tell.fight, 0.0)
			_check(not guarded and raised.phase == "warded" and not sound._voice.playing, "raised guard")
			var quit_row := _packet(row, window, window)
			quit_row.players[0].action = "walk"
			_check(not _observe(quit_row), "retreat is quiet")
			panel.call("refresh", state)
			_check(tell.fight.is_empty(), "clear ring on retreat")
			await process_frame
	# The cue describes the creature, even if a previous technique is
	# still recovering. The ability button alone indicates availability.
	_reset()
	var recovering := _packet(CASES[1], 4)
	recovering.monsters[0].recovery = 2
	_check(_observe(recovering), "incoming warning during recovery")
	panel.call("refresh", state)
	var incoming: Dictionary = tell.call("tell_state", tell.fight, 0.0)
	_check(incoming.phase == "window" and panel.get("buttons").ward.disabled, "recovery still blocks Ward")
	_check(matched == 14 and anticipation > 0, "all current window lengths")
	print("Pulse overlay %d openings, %d silent approach frames" % [matched, anticipation])
	panel.free()


# The candidate client exposes a real tail stroke and water ring. Drive
# both from the same parsed row, then measure the PCM peak at playback pitch.
func _paddle_motion() -> void:
	var view: Node3D = preload("res://scripts/world/monster_view.gd").new()
	if not view.has_method("knocks_due"):
		_check(false, "requires the millrace MonsterView")
		view.free()
		return
	root.add_child(view)
	view.call("setup", "racehob")
	view.set_process(false)
	var panel: Control = preload("res://scripts/ui/encounter.gd").new()
	root.add_child(panel)
	var impacts := []
	panel.connect("impact", func(info: Dictionary) -> void: impacts.append(info.kind))
	var peak_frame := 0
	var data: PackedByteArray = sound._bank.racehob.data
	for i in Pulse.FRAMES:
		if absi(data.decode_s16(i * 2)) > absi(data.decode_s16(peak_frame * 2)):
			peak_frame = i
	var hits := 0
	var worst := 0.0
	var nominal := 0.0
	for fps in [24, 60, 120]:
		_reset()
		panel.call("reset_impacts")
		var dt := 1.0 / float(fps)
		for count in [3, 2, 3, 1]:
			var span: int = (count + 1) * 3
			for left in range(span, 0, -1):
				var raw := _packet(["racehob", "knock%d" % count, span, 15, 1], left)
				raw.monsters[0].merge({"max_hp": 28, "damage": 4, "xp": 20, "common": "perch",
					"rare": "heartwood", "rare_one_in": 10000}, true)
				if left == span and tick > 1:
					raw.impacts = [{"tick": tick, "monster_id": "racehob", "player": "Fern",
						"kind": "hurt", "amount": 4, "absorbed": 0, "healed": 0, "final": false, "x": 14, "y": 1}]
				var heard := _observe(raw)
				if not state.monsters.has("racehob"):
					_check(false, "requires millrace parser")
					panel.free()
					view.free()
					return
				var before: int = view.get("knocks")
				view.call("refresh", state.monsters.racehob, Grid.tile_to_world(Vector2i(14, 1)), "")
				panel.call("consume_impacts", state)
				panel.call("consume_impacts", state)
				_check(view.call("knocks_due") == count, "parsed knock count")
				_check(heard == (view.get("knocks") > before), "one sound per paddle stroke")
				_check(not _observe(raw), "repeated millrace state")
				var bottom := 0.0
				var lowest := INF
				for frame in int(fps / 4.0):
					view.call("_process", dt)
					if heard:
						var tail: Node3D = view.get("_tail")
						if tail.rotation.x < lowest:
							lowest = tail.rotation.x
							bottom = (frame + 1) * dt
				if heard:
					hits += 1
					var ring: MeshInstance3D = view.get("_splash")
					_check(ring.visible and sound._voice.playing, "splash with paddle")
					var peak := float(peak_frame) / (Pulse.RATE * sound._voice.pitch_scale)
					# At 24 fps the deepest displayed frame is 83 ms. The
					# continuous stroke bottoms at 16% of its 340 ms arc.
					_check(absf(peak - bottom) <= dt + 0.001, "within one displayed frame")
					worst = maxf(worst, absf(peak - bottom))
					nominal = maxf(nominal, absf(peak - 0.16 * 0.34))
			await process_frame
	_check(hits == 27 and impacts.size() == 9 and impacts.count("hurt") == 9, "27 knocks separate from nine confirmed pulses")
	_check(nominal < 0.010, "paddle peak near tail reversal")
	print("Pulse paddle %d real knocks, %d contacts, max sampled %.1f ms, continuous %.1f ms" % [
		hits, impacts.size(), worst * 1000, nominal * 1000])
	panel.free()
	view.free()


func _run() -> void:
	root.add_child(sound)
	_observe(_packet(CASES[0], 4))
	_check(not sound._voice.playing and sound._bank.is_empty(), "default off")
	sound.set_enabled(true)
	_reset()
	_observe(_packet(CASES[1], 8))
	sound._process(0.01)
	_check(sound._cursor == Pulse.BLOCK, "incremental")
	sound.set_enabled(false)
	_check(sound._pcm.is_empty() and not sound.is_processing(), "mute discards partial work")
	sound.set_enabled(true)
	await _cycles()
	_interruptions()
	await _millrace()
	if OS.get_cmdline_user_args().has("--require-paddle"):
		await _paddle_motion()
	if OS.get_cmdline_user_args().has("--require-overlay"):
		await _overlay()
	if OS.get_cmdline_user_args().has("--require-alert"):
		await _motion()
	_reset()
	await create_timer(0.2).timeout
	sound.free()
	await process_frame
	print("Pulse failures: %d" % failures)
	quit(1 if failures else 0)
