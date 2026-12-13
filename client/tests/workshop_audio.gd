extends SceneTree
## Real parsed work snapshots drive CharacterView and the same hand clock
## used by the standalone sound component. Nothing touches inventory or saves.
const Workshop := preload("res://scripts/audio/workshop_sfx.gd")
const JOBS := {"rivets": [11, 6, 6], "board": [9, 6, 6], "flax": [5, 9, 6],
	"stew": [4, 6, 6], "cloth": [5, 6, 8], "plate": [10, 6, 8],
	"skiff": [14, 7, 12], "chart": [16, 9, 8], "bellwork": [10, 6, 10]}
# Material, base steps, visible gestures. Gear requires level 2 or higher,
# so these jobs are always one server step faster than the base duration.
const PATTERNS := {
	"reed_coat": ["cloth", 8, 2], "wake_cape": ["cloth", 12, 4],
	"chime_mantle": ["cloth", 14, 5], "star_cape": ["cloth", 14, 5],
	"tidebrand": ["rivets", 10, 2], "toll_amulet": ["plate", 8, 1],
	"dusk_circlet": ["plate", 12, 2], "moon_pendant": ["plate", 9, 2],
	"bracken_guard": ["board", 12, 2], "briar_boots": ["board", 10, 2],
	"fen_boots": ["stitch", 8, 1], "kiln_gloves": ["stitch", 8, 1],
	"pearl_gloves": ["stitch", 12, 2],
}
var state := WorldState.new()
var actor := CharacterView.new()
var work := Workshop.new()
var failures := 0
var tick := 0
var contacts := 0
var worst := 0.0
var render_us := 0
var warm_us := 0
var pitches := {}


func _initialize() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		work.free()
		actor.free()
		quit(1)
		return
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	if not ok:
		push_error(why)
		failures += 1


func _send(id: String, action := "craft", automatic := false) -> void:
	tick += 1
	var at: Array = JOBS.get(id, [10, 6])
	var p := {"name": "Fern", "action": action, "x": at[0], "y": at[1], "craft_id": id}
	var message := {"type": "state", "v": 1, "tick": tick, "you": "Fern", "players": [p],
		"nodes": [], "inventory": {}, "xp": {}}
	var parsed := Protocol.parse(JSON.stringify(message))
	_check(parsed.ok, "valid craft snapshot")
	state.apply(parsed.state)
	var me := state.local_player()
	actor.set_server_state(Vector2i(me.x, me.y), me.action)
	actor.set_work(me.gather, me.craft_id)
	work.observe(state, actor)
	if not automatic:
		work.set_process(false)


func _height(bone: String) -> float:
	var rig := actor._rig
	return actor.to_local(rig.global_transform * rig.get_bone_global_pose(rig.find_bone(bone)).origin).y


func _job(id: String, fps: int, faster: bool) -> void:
	var dt := 1.0 / fps
	_send(id, "idle")
	actor.position = Grid.tile_to_world(actor.tile)
	for frame in fps:
		actor._process(dt)
	var gear := PATTERNS.has(id)
	var material: String = PATTERNS[id][0] if gear else id
	var steps: int = PATTERNS[id][1] if gear else JOBS[id][2]
	var results := {}
	# First visible state already spent one server tick.
	for step in steps - 1 - int(faster):
		_send(id)
		for frame in floori(fps * 0.25):
			actor._process(dt)
			var prior := work._taps
			var cold := not work._pcm.is_empty()
			var start := Time.get_ticks_usec()
			work._process(dt)
			var cost := Time.get_ticks_usec() - start
			if cold:
				render_us = maxi(render_us, cost)
			else:
				warm_us = maxi(warm_us, cost)
			# Chart and thread rise to the top. Other gestures bottom
			# out, including the shuttle in the opposite hand on alternate passes.
			var period := PI if material == "cloth" else TAU
			var pass_index := floori(actor._activity_time * 5.1 / period)
			if not results.has(pass_index):
				results[pass_index] = {"extreme": 10.0, "hits": 0}
			var r: Dictionary = results[pass_index]
			var left := material == "cloth" and pass_index % 2 == 1
			var hand := _height("WristL" if left else "WristR")
			if material in ["chart", "stitch"]:
				hand = -hand
			# Exclude the opening quarter-second as the idle hand rises
			# into the work pose. Measure from the next snapshot onward.
			if step > 0:
				r.extreme = minf(r.extreme, hand)
			if work._taps != prior:
				r.hits += 1
				r.height = hand
				contacts += 1
				var player := work._voice
				_check(player.playing and player.stream == work._bank[material], "correct material")
				_check(player.pitch_scale != pitches.get(material, 0.0) and player.volume_db <= -23.0, "varied gentle cue")
				pitches[material] = player.pitch_scale
				work._process(0.0)
				_check(work._taps == prior + 1, "duplicate draw never repeats")
	var expected := 1
	match id:
		"cloth":
			expected = 2 if faster else 3
		"plate":
			expected = 1 if faster else 2
		"skiff", "bellwork":
			expected = 2
	if gear:
		expected = PATTERNS[id][2]
	_check(work._taps == expected, "correct passes for %s %d" % [id, fps])
	for p in expected:
		var reach: Dictionary = results[p]
		_check(reach.hits == 1, "one contact per gesture")
		if reach.hits:
			var offset: float = reach.height - reach.extreme
			worst = maxf(worst, offset)
			_check(offset >= 0.0 and offset < 0.025, "hand %s %d pass %d offset %.4f" % [id, fps, p, offset])
	_send(id, "idle")
	_check(not work._voice.playing and work._actor == null, "no completion sound")
	await process_frame


func _pattern_switch() -> void:
	_send("stitch")
	_check(work._actor == null, "material names alone cannot start a recipe")
	_send("fen_boots", "idle")
	actor.position = Grid.tile_to_world(actor.tile)
	for i in 60:
		actor._process(1.0 / 60.0)
	_send("fen_boots")
	if work._families.is_empty():
		_check(work._actor == null and not work.is_processing(), "older rig leaves patterns silent")
		return
	for i in 23:
		if i == 15:
			_send("fen_boots")
		actor._process(1.0 / 60.0)
		work._process(1.0 / 60.0)
	_check(work._taps == 0, "thread has not tightened")
	_send("kiln_gloves")
	actor._process(0.04)
	work._process(0.04)
	_check(work._recipe == "kiln_gloves" and work._taps == 0, "same material restarts on new recipe")
	_send("kiln_gloves", "walk")
	_check(not work._voice.playing and not work.is_processing(), "leaving the bench cancels both pulls")


func _interruptions() -> void:
	_send("board")
	for i in 15:
		actor._process(1.0 / 60.0)
		work._process(1.0 / 60.0)
	_send("board", "walk")
	actor._process(0.12)
	work._process(0.12)
	_check(not work._voice.playing, "interrupt just before plane contact")
	_send("rivets")
	actor._process(0.43)
	work._process(0.43)
	_check(not work._voice.playing and not work.is_processing(), "no stale strike on lost connection")
	_send("cloth")
	work.set_enabled(false)
	actor._process(0.38)
	work.set_enabled(true)
	_send("cloth")
	work._process(0.0)
	_check(not work._voice.playing, "no catch-up after mute")
	_send("unknown")
	_check(work._actor == null, "unsupported recipe")
	_send("stew")
	actor.is_local = false
	work.observe(state, actor)
	_check(work._actor == null, "no peer takeover")
	actor.is_local = true
	# Settle at the new station before testing an active drain. Walking
	# between these artificial fixtures intentionally suppresses work.
	_send("flax", "idle")
	for i in 60:
		actor._process(1.0 / 60.0)
	_send("flax")
	for i in 23:
		actor._process(1.0 / 60.0)
		work._process(1.0 / 60.0)
	_check(work._voice.playing, "confirmed flax contact before disconnect")
	_check(work.stop_all() and not work.stop_all(), "disconnect drains once")
	_check(not work.is_processing() and work.get_child_count() == 1, "one voice")


func _automatic() -> void:
	# Exercise engine order as well as the exact frame simulations above.
	_send("rivets", "idle")
	actor.position = Grid.tile_to_world(actor.tile)
	actor._process(0.25)
	actor.set_process(true)
	await process_frame
	await process_frame
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 1.5
	var slot := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0, capture)
	_send("rivets", "craft", true)
	_check(work.is_processing() and work.process_priority > actor.process_priority, "automatic after character")
	await create_timer(0.25).timeout
	_send("rivets", "craft", true)
	await create_timer(0.25).timeout
	_check(work._taps == 1, "one automatic strike")
	var samples := capture.get_buffer(capture.get_frames_available())
	var peak := 0.0
	for s in samples:
		peak = maxf(peak, maxf(absf(s.x), absf(s.y)))
	_check(peak > 0.01 and peak < 0.1, "automatic strike level")
	work.set_enabled(false)
	await create_timer(0.15).timeout
	capture.clear_buffer()
	_send("board", "craft", true)
	await create_timer(0.25).timeout
	_send("board", "craft", true)
	await create_timer(0.25).timeout
	samples = capture.get_buffer(capture.get_frames_available())
	var muted := 0.0
	for s in samples:
		muted = maxf(muted, maxf(absf(s.x), absf(s.y)))
	_check(not samples.is_empty() and muted == 0.0 and capture.get_discarded_frames() == 0, "silent muted job")
	print("Workshop automatic rivet %.2f dBFS, muted peak %.5f" % [linear_to_db(peak), muted])
	AudioServer.remove_bus_effect(0, slot)
	actor.set_process(false)


func _run() -> void:
	root.add_child(actor)
	root.add_child(work)
	actor.setup("Fern", true, Vector2i(11, 6))
	actor.set_process(false)
	_send("rivets")
	_check(work._actor == null and work._bank.is_empty(), "default off")
	work.set_enabled(true)
	var gear := not work._families.is_empty()
	_check(gear or not OS.get_cmdline_user_args().has("--require-patterns"), "requires MOTION-12")
	for fps in [24, 60, 120]:
		for id: String in JOBS:
			for fast in [false, true]:
				await _job(id, fps, fast)
		if gear:
			for id: String in PATTERNS:
				await _job(id, fps, true)
	_pattern_switch()
	_interruptions()
	await _automatic()
	var hashes := {}
	var total := 0
	var peak := 0
	for clip: AudioStreamWAV in work._bank.values():
		var data := clip.data
		total += data.size()
		hashes[hash(data)] = true
		_check(clip.loop_mode == AudioStreamWAV.LOOP_DISABLED, "one shot")
		_check(data.decode_s16(0) == 0 and data.decode_s16(data.size() - 2) == 0, "taper")
		var high := 0
		for i in Workshop.FRAMES:
			high = maxi(high, absi(data.decode_s16(2 * i)))
		_check(high > 5200 and high < 26000, "PCM headroom")
		peak = maxi(peak, high)
	_check(hashes.size() == JOBS.size() + int(gear) and total <= 48 * 1024, "one clip per material")
	print("Workshop %d contacts, max %.2f mm from wrist extreme, %d bytes peak %d" % [
		contacts, worst * 1000.0, total, peak])
	print("Workshop max cold block %d us, warm process %d us" % [render_us, warm_us])
	await create_timer(0.2).timeout
	work.free()
	actor.free()
	await process_frame
	print("Workshop failures: %d" % failures)
	quit(1 if failures else 0)
