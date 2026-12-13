extends SceneTree
## No network or settings. Exercise parsed state and the actual event diff.
const Gather := preload("res://scripts/audio/gather_sfx.gd")
const JOBS := [
	["woodcutting", "tree", "t4", "willow", 16],
	["mining", "rock", "r4", "tin", 18],
	["foraging", "forage", "herbs", "herbs", 10],
	["fishing", "fish", "pool", "fish", 16],
]
var audio := Gather.new()
var state := WorldState.new()
var failures := 0


func _initialize() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		audio.free()
		quit(1)
		return
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1


func _update(job: Array, tick: int, action: String, elapsed: int, flags := 0) -> String:
	var site := {"id": job[2], "kind": job[1], "x": 15, "y": 8, "skill": job[0],
		"item": job[3], "ready": (flags & 1) == 0}
	var player := {"name": "Fern", "x": 14, "y": 8, "action": action,
		"gather": {"id": job[2], "skill": job[0], "elapsed": elapsed, "steps": job[4]}}
	var packet := {"type": "state", "v": 1, "tick": tick, "you": "Fern", "players": [player],
		"nodes": [], "activities": [], "inventory": {}, "xp": {}}
	if job[1] in ["tree", "rock"]:
		packet.nodes.append(site)
	else:
		packet.activities.append(site)
	if flags & 2:
		packet.inventory[job[3]] = 1
	if flags & 4:
		packet.xp[job[0]] = 25
	var parsed := Protocol.parse(JSON.stringify(packet))
	_check(parsed.ok, "snapshot parses")
	if not parsed.ok:
		return ""
	return audio.observe(state, state.apply(parsed.state))


func _start(job: Array, elapsed := 0) -> void:
	audio.stop_all()
	state.reset()
	_update(job, 10, "idle", 0)
	_update(job, 11, "gather", elapsed)


func _confirmations() -> void:
	for job: Array in JOBS:
		for flags in 8:
			_start(job)
			audio.sync_motion(job[2], 0.4, true)
			_check(audio._work.playing and not audio._result.playing, "work only")
			audio.sync_motion(job[2], float(job[4]) * 0.25)
			_check(not audio._result.playing, "time never awards")
			var id := _update(job, 11 + job[4], "idle", 0, flags)
			_check(audio._result.playing == (flags == 7), "requires site, item and XP %s/%d" % [job[2], flags])
			if flags == 7:
				_check(id == job[3] and audio._result.stream == audio._bank[Gather.FINISH[job[0]]], "specific result")
				var pitch := audio._result.pitch_scale
				_check(_update(job, 11 + job[4], "idle", 0, flags) == "", "no duplicate")
				_check(_update(job, 10, "idle", 0, flags) == "" and pitch == audio._result.pitch_scale, "no stale cue")
			else:
				_check(id.is_empty(), "no reward consumed")
		_start(job)
		_update(job, 12, "idle", 0, 7)
		_check(not audio._result.playing, "early gains cannot finish work")


func _interruptions() -> void:
	var fish: Array = JOBS[3]
	_start(fish)
	audio.sync_motion("pool", 0.1)
	_check(not audio._work.playing, "no sound on lift")
	audio.sync_motion("pool", 0.3)
	_check(audio._work.playing and audio._work.stream == audio._bank.cast, "line cast")
	var pitch := audio._work.pitch_scale
	audio.sync_motion("pool", 0.2)
	audio.sync_motion("pool", 0.33)
	_check(audio._work.pitch_scale == pitch, "no replay on clock correction")
	_update(fish, 23, "gather", 12)
	audio.sync_motion("pool", 3.1)
	_check(audio._work.stream == audio._bank.taut and not audio._result.playing, "tension before catch")
	_update(fish, 24, "walk", 0)
	_check(audio._work.stream == audio._bank.release and not audio._result.playing, "release on walk")
	await create_timer(0.32).timeout
	audio.sync_motion("pool", 3.4)
	_check(not audio._work.playing, "interrupted voice ends")
	_start(fish, 12)
	audio.sync_motion("pool", 3.1)
	_check(not audio._work.playing, "no late cast or tug replay")
	_start(fish)
	audio.sync_motion("pool", 0.35)
	_update(JOBS[0], 12, "gather", 0)
	audio.sync_motion("pool", 3.1)
	_check(not audio._work.playing, "target switch")
	audio.sync_motion("t4", 0.91, true)
	_check(audio.stop_all(), "disconnect cuts contact")
	audio.sync_motion("t4", 1.8, true)
	_update(fish, 45, "idle", 0, 7)
	_check(not audio._work.playing and not audio._result.playing, "disconnect clears pending finish")
	_start(JOBS[2], 6)
	audio.sync_motion("herbs", 1.55)
	_check(not audio._work.playing, "late join skips past leaves")
	state.reset()
	_update(JOBS[2], 1, "idle", 0, 7)
	_check(audio._id.is_empty() and not audio._result.playing, "new session resets old work")
	_start(fish)
	audio.sync_motion("pool", 0.33)
	audio.set_enabled(false)
	audio.sync_motion("pool", 3.1)
	_update(fish, 27, "idle", 0, 7)
	audio.set_enabled(true)
	_check(not audio._work.playing and not audio._result.playing, "mute drops events")


func _stress() -> void:
	var previous := 0.0
	for i in 128:
		_start(JOBS[1])
		audio.sync_motion("r4", 0.96, true)
		var pitch := audio._work.pitch_scale
		_check(previous != pitch, "adjacent strikes vary")
		previous = pitch
		audio.sync_motion("r4", 1.01, true)
		_check(pitch == audio._work.pitch_scale, "same stroke coalesced")
		if i % 16 == 0:
			await process_frame
	_check(audio.get_child_count() == 2 and audio._bank.size() == 10, "fixed voices and bank")
	var size := 0
	var hashes := {}
	for id: String in Gather.LENGTH:
		var wav := Gather.synthesize(id)
		var bytes := wav.data
		size += bytes.size()
		hashes[hash(bytes)] = true
		_check(bytes == audio._bank[id].data and wav.loop_mode == AudioStreamWAV.LOOP_DISABLED, "stable one shot")
		_check(bytes.decode_s16(0) == 0 and bytes.decode_s16(bytes.size() - 2) == 0, "silent edges")
		var peak := 0
		for i in bytes.size() / 2:
			peak = maxi(peak, absi(bytes.decode_s16(i * 2)))
		_check(peak > 12000 and peak < 29200, "source peak " + id)
	_check(hashes.size() == 10 and size < 110000, "original bounded PCM")
	print("Gather: 32 outcome combinations, 128 strikes, 2 voices, %d bytes" % size)


func _run() -> void:
	root.add_child(audio)
	audio.set_enabled(true)
	_confirmations()
	await _interruptions()
	await _stress()
	audio.stop_all()
	await create_timer(0.15, true, false, true).timeout
	audio.free()
	await process_frame
	print("Gather audio: %d failures" % failures)
	quit(1 if failures else 0)
