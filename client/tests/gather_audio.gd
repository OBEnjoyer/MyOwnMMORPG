extends SceneTree
## No network or settings. Exercise parsed state and the actual event diff.
signal mixer_done(finished: bool)

const Gather := preload("res://scripts/audio/gather_sfx.gd")
# Flat ground for the low wrist measurement. (14, 8) is on the bridge ramp.
const STAND := Vector2i(6, 8)
const TARGET := Vector2i(7, 8)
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


func _packet(job: Array, tick: int, action: String, elapsed: int, flags: int) -> Dictionary:
	var site := {"id": job[2], "kind": job[1], "x": TARGET.x, "y": TARGET.y, "skill": job[0],
		"item": job[3], "ready": (flags & 1) == 0}
	var player := {"name": "Fern", "x": STAND.x, "y": STAND.y, "action": action,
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
	return packet


func _update(job: Array, tick: int, action: String, elapsed: int, flags := 0) -> String:
	var packet := _packet(job, tick, action, elapsed, flags)
	if flags == 7:
		packet.players[0].harvest_id = job[2]
	return _apply_packet(packet)


func _apply_packet(packet: Dictionary) -> String:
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


func _preparation() -> void:
	# A warm-up in flight may be interrupted or needed immediately.
	_start(JOBS[0])
	audio._process(1.0 / 60.0)
	_check(audio._render != null, "began contact preparation")
	audio.stop_all()
	_check(audio._render == null and not audio.is_processing(), "disconnect clears work buffer")
	_start(JOBS[1])
	audio._process(1.0 / 60.0)
	audio.sync_motion("r4", 0.94, true)
	_check(audio._work.playing and audio._render == null, "immediate fallback")
	_start(JOBS[3])
	var costs: Array[int] = []
	var cast_frame := 0
	for i in 150:
		var start := Time.get_ticks_usec()
		audio._process(1.0 / 24.0)
		costs.append(Time.get_ticks_usec() - start)
		if cast_frame == 0 and audio._bank.has("cast"):
			cast_frame = i + 1
		if not audio.is_processing():
			break
	costs.sort()
	_check(cast_frame > 0 and cast_frame <= 8, "first cast ready before 24 fps release")
	_check(audio._bank.size() == 10 and not audio.is_processing(), "preparation stops")
	_check(audio._render == null and not audio._work.playing, "preparation silent and scratch released")
	_check(costs[int(0.95 * costs.size())] < 2500, "small preparation steps")
	print("Gather render frames %d, first cast %d, p95 %d us, max %d us" % [
		costs.size(), cast_frame, costs[int(0.95 * costs.size())], costs.back()])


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


# Final tick cancellation must discard evidence even when a later snapshot
# shows gains. A retry earns exactly one result on its own last tick.
func _last_tick() -> void:
	var cases := 0
	for job: Array in JOBS:
		var steps: int = job[4]
		for cancel in ["walk", "idle", "disconnect", "restart"]:
			_start(job)
			_update(job, 10 + steps, "gather", steps - 1)
			audio.sync_motion(job[2], (steps - 1) * 0.25, true)
			match cancel:
				"walk", "idle":
					_update(job, 11 + steps, cancel, 0)
				"disconnect":
					audio.stop_all()
				"restart":
					state.reset()
			var late := _update(job, 12 + steps, "idle", 0, 7)
			audio.sync_motion(job[2], steps * 0.25, true)
			_check(late.is_empty() and not audio._result.playing and audio._id == "", "late gain after " + cancel)
			if cancel in ["disconnect", "restart"]:
				_check(not audio._work.playing, "no work after " + cancel)
			var retry := 14 + steps
			_update(job, retry - 1, "idle", 0)
			for elapsed in steps:
				var result := _update(job, retry + elapsed, "gather", elapsed)
				_check(result.is_empty() and not audio._result.playing, "retry waits for confirmation")
			_check(_update(job, retry + steps, "idle", 0, 7) == job[3] and audio._result.playing, "retry rewarded")
			var pitch := audio._result.pitch_scale
			_check(_update(job, retry + steps + 1, "idle", 0, 7) == "" and audio._result.pitch_scale == pitch,
				"repeated balance stays silent")
			cases += 1
	print("Gather last-tick cancellations and retries: %d" % cases)


# The Dummy driver mixes in real time even with a fixed simulation rate.
# Finish on the actual voice signal, with a monotonic deadline for a stuck
# player. Without a player, give pending stop requests a real drain period.
func _drain(ms: int, voice: AudioStreamPlayer = null) -> bool:
	var deadline := Time.get_ticks_msec() + ms
	var expire := func() -> void:
		if Time.get_ticks_msec() >= deadline:
			mixer_done.emit(false)
	var ended := func() -> void: mixer_done.emit(true)
	process_frame.connect(expire)
	if voice != null:
		voice.finished.connect(ended)
	var finished: bool = await mixer_done
	process_frame.disconnect(expire)
	if voice != null:
		voice.finished.disconnect(ended)
	return finished


func _interruptions() -> void:
	var fish: Array = JOBS[3]
	_start(fish)
	audio.sync_motion("pool", 0.1)
	_check(not audio._work.playing, "no sound on lift")
	audio.sync_motion("pool", 0.38)
	_check(audio._work.playing and audio._work.stream == audio._bank.cast, "line cast")
	var pitch := audio._work.pitch_scale
	audio.sync_motion("pool", 0.2)
	audio.sync_motion("pool", 0.39)
	_check(audio._work.pitch_scale == pitch, "no replay on clock correction")
	_update(fish, 23, "gather", 12)
	audio.sync_motion("pool", 3.1)
	_check(audio._work.stream == audio._bank.taut and not audio._result.playing, "tension before catch")
	_update(fish, 24, "walk", 0)
	_check(audio._work.stream == audio._bank.release and not audio._result.playing, "release on walk")
	var time := Time.get_ticks_msec()
	_check(audio._work.playing, "release started")
	var ended := await _drain(1500, audio._work)
	_check(ended, "release finished before wall-clock deadline")
	print("Gather release finished after %d ms" % [Time.get_ticks_msec() - time])
	audio.sync_motion("pool", 3.4)
	_check(not audio._work.playing, "interrupted voice ends")
	_start(fish, 12)
	audio.sync_motion("pool", 3.1)
	_check(not audio._work.playing, "no late cast or tug replay")
	_start(fish)
	audio.sync_motion("pool", 0.39)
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
	_start(JOBS[2], 2)
	audio.sync_motion("herbs", 0.63, false, -1.0, true)
	_check(audio._work.playing, "joining before the kneeling grasp retains it")
	_start(JOBS[2], 3)
	audio.sync_motion("herbs", 0.77, false, -1.0, true)
	_check(not audio._work.playing, "joining after the grasp skips it")
	state.reset()
	_update(JOBS[2], 1, "idle", 0, 7)
	_check(audio._id.is_empty() and not audio._result.playing, "new session resets old work")
	_start(fish)
	audio.sync_motion("pool", 0.39)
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


# The target can be depleted by somebody else on the same tick we stop.
# Use the public winner for the pose, even on mute. Older parsers lack that field.
func _harvest_pose(actor: CharacterView) -> void:
	if not actor.has_method("confirm_harvest"):
		_check(not OS.get_cmdline_user_args().has("--require-harvest"), "MOTION-14 required")
		return
	var poses := 0
	var sounds := 0
	var cases := 0
	for fps: int in [24, 60, 120]:
		var dt := 1.0 / fps
		for job: Array in JOBS:
			var steps: int = job[4]
			var kind: String = "herb" if job[1] == "forage" else job[1]
			actor.gather_kind = kind
			for outcome in ["stop", "other", "muted", "retry"]:
				var muted: bool = outcome == "muted"
				var won: bool = muted or outcome == "retry"
				var flags := 7 if won else (1 if outcome == "other" else 0)
				audio.set_enabled(not muted)
				_start(job, steps - 2)
				actor.set_server_state(actor.tile, "gather")
				for elapsed in range(steps - 2, steps):
					if elapsed == steps - 1:
						_update(job, 12, "gather", elapsed)
					actor.set_work(state.local_player().gather, "")
					for frame in int(fps / 4.0):
						actor._process(dt)
						audio.sync_view(actor, actor.consume_impact())
				_check(not audio._result.playing, "no result from near-complete motion")
				var item := _update(job, 13, "idle", 0, flags)
				actor.set_server_state(actor.tile, state.local_player().action)
				actor.set_work({}, "")
				var site: String = actor.call("harvest_node")
				if kind != "herb":
					_check(site == job[2], "pending tool settle " + kind)
				if not site.is_empty():
					var fallback: String = job[2] if item == job[3] else ""
					actor.call("confirm_harvest", site == state.local_player().get("harvest_id", fallback))
				actor._process(dt)
				_check((item == job[3]) == won, "result requires local gain and XP")
				_check(audio._result.playing == (won and not muted), "result and mute " + outcome)
				sounds += int(audio._result.playing)
				if kind != "herb":
					var held: bool = actor._props[kind].visible
					_check(held == won, "held tool agrees with result " + kind + " " + outcome)
					poses += int(held)
				audio.set_enabled(true)
				_check(_update(job, 13, "idle", 0, flags).is_empty(), "no replay on unmute")
				_check(audio._result.playing == (won and not muted), "no late unmuted result")
				cases += 1
			await process_frame
	_check(cases == 48 and poses == 18 and sounds == 12, "harvest outcomes")
	print("Gather harvest %d outcomes, %d held tools, %d audible results" % [cases, poses, sounds])


# Two actors see the same public winner. Only the local player has
# inventory and XP deltas, and a coincident delta cannot change the winner.
func _shared_site(actor: CharacterView) -> void:
	if not state.local_player().has("harvest_id") or not actor.has_method("confirm_harvest"):
		_check(not OS.get_cmdline_user_args().has("--require-winner"), "winner parser and motion required")
		return
	for job: Array in JOBS:
		for marker in ["", "wrong-site", 3, "x".repeat(33)]:
			_start(job, job[4] - 1)
			var result := _packet(job, 12, "idle", 0, 7)
			result.players[0].harvest_id = marker
			_check(_apply_packet(result).is_empty() and not audio._result.playing, "invalid or mismatched winner")
		for flags in [3, 5, 6]:
			_start(job, job[4] - 1)
			var partial := _packet(job, 12, "idle", 0, flags)
			partial.players[0].harvest_id = job[2]
			_check(_apply_packet(partial).is_empty() and not audio._result.playing, "winner alone cannot reward")
	var peer := CharacterView.new()
	root.add_child(peer)
	peer.setup("Wren", false, TARGET + Vector2i.RIGHT)
	peer.set_process(false)
	var cases := 0
	var sounds := 0
	var poses := 0
	for job: Array in JOBS:
		var steps: int = job[4]
		var kind: String = "herb" if job[1] == "forage" else job[1]
		for view: CharacterView in [actor, peer]:
			view.gather_kind = kind
			view.gather_target = Grid.tile_to_world(TARGET)
		for winner: String in ["Wren", "Fern"]:
			for muted: bool in [false, true]:
				audio.stop_all()
				audio.set_enabled(not muted)
				state.reset()
				for tick: int in [1, 2, 3]:
					var done := tick == 3
					var raw := _packet(job, tick, "idle" if done else "gather", steps - 3 + tick, 7 if done else 0)
					var other: Dictionary = raw.players[0].duplicate(true)
					other.name = "Wren"
					other.x = peer.tile.x
					raw.players.push_front(other)
					if done:
						for row: Dictionary in raw.players:
							if row.name == winner:
								row.harvest_id = job[2]
					var item := _apply_packet(raw)
					for view: CharacterView in [actor, peer]:
						var p: Dictionary = state.players[view.player_name]
						view.set_server_state(view.tile, p.action)
						view.set_work(p.gather, "")
						var site: String = view.call("harvest_node")
						if not site.is_empty():
							view.call("confirm_harvest", p.harvest_id == site)
						for frame in (1 if done else 15):
							view._process(1.0 / 60.0)
							audio.sync_view(view, view.consume_impact())
						if done and kind != "herb":
							var held: bool = view._props[kind].visible
							_check(held == (view.player_name == winner), "only winner holds the tool")
							poses += int(held)
					var local_win := done and winner == "Fern"
					_check(item == (job[3] if local_win else ""), "only consume the local winner's item")
					_check(audio._result.playing == (local_win and not muted), "winner-only sound " + winner)
					if done:
						sounds += int(audio._result.playing)
						audio.set_enabled(false)
						audio.set_enabled(true)
						_check(_apply_packet(raw).is_empty() and not audio._result.playing, "no replay of winner")
						cases += 1
		await process_frame
	peer.free()
	_check(cases == 16 and sounds == 4 and poses == 12, "shared site coverage")
	print("Gather shared site %d contests, %d results, %d winning tools" % [cases, sounds, poses])


## Drive the actual rig, consuming its contact flag only once per frame.
## Verify timing for normal and shortened jobs at three frame rates.
func _rig_checks() -> void:
	var actor := CharacterView.new()
	root.add_child(actor)
	actor.setup("Fern", true, STAND)
	actor.set_process(false)
	var runs := 0
	var actual := actor.has_method("line_tension")
	var max_landing_error := 0.0
	if OS.get_cmdline_user_args().has("--require-motion"):
		_check(actual, "MOTION-02 required")
	var contacts := 0
	var check_kneel := OS.get_cmdline_user_args().has("--require-kneel")
	var plucks := 0
	var worst_height := 0.0
	var worst_time := 0.0
	for fps in [24, 60, 120]:
		for fast in [false, true]:
			for base: Array in JOBS:
				var job := base.duplicate()
				if fast:
					job[4] /= 2
				_start(job)
				actor.set_server_state(actor.tile, "gather")
				actor.set_work(state.local_player().gather, "")
				actor.gather_kind = "herb" if job[1] == "forage" else job[1]
				actor.gather_target = Grid.tile_to_world(TARGET)
				var seen := {}
				var strikes := 0
				var frames := int(job[4]) * int(fps) / 4
				for frame in frames:
					if frame > 0 and frame % (int(fps) / 4) == 0:
						var step := frame * 4 / int(fps)
						_update(job, 11 + step, "gather", step)
						actor.set_work(state.local_player().gather, "")
					actor._process(1.0 / fps)
					var contact := actor.consume_impact()
					var count := audio._contacts
					audio.sync_view(actor, contact)
					if job[1] == "forage" and check_kneel:
						# Measure the hand itself, independently of the audio clock.
						var rig := actor._rig
						var hand := rig.get_bone_global_pose(rig.find_bone("WristR"))
						var y := actor.to_local(rig.global_transform * hand.origin).y
						var cycle := floori(actor._activity_time / (TAU / 4.4))
						if not seen.has(cycle):
							seen[cycle] = {"low": 9.0, "cues": 0}
						var reach: Dictionary = seen[cycle]
						if y < reach.low:
							reach.low = y
							reach.time = actor._activity_time
						if count != audio._contacts:
							reach.cues += 1
							reach.y = y
							reach.at = actor._activity_time
							plucks += 1
					if job[1] in ["tree", "rock"]:
						if contact:
							strikes += 1
						_check(audio._contacts - count == int(contact), "one cue per rig contact")
					elif job[1] == "fish":
						if audio._work.playing and audio._work.stream == audio._bank.get("cast"):
							if not seen.has("cast"):
								seen.cast = actor._activity_time
								seen.bead = seen.cast + 0.26 / audio._work.pitch_scale
						if actual and actor._activity_time >= 0.62 and not seen.has("landing"):
							seen.landing = actor._activity_time
							var to_water := actor._float.position.distance_to(actor.to_local(actor.gather_target))
							_check(to_water < 0.18, "float reached the water")
						if actual and actor._activity_time > job[4] * 0.25 * 0.65 and not seen.has("load"):
							if float(actor.call("line_tension")) >= 0.5:
								seen.load = actor._activity_time
						if audio._work.playing and audio._work.stream == audio._bank.get("taut"):
							if not seen.has("taut"):
								seen.taut = actor._activity_time
				_check(not audio._result.playing, "pose alone cannot confirm collection")
				if job[1] in ["tree", "rock"]:
					_check(strikes > 0, "tool visible contact")
					contacts += strikes
				elif job[1] == "fish":
					_check(absf(seen.get("cast", -1.0) - 0.36) <= 1.01 / fps, "cast within one frame")
					_check(absf(seen.get("taut", -1.0) - job[4] * 0.25 * 0.675) <= 1.01 / fps, "tension within one frame")
					if actual:
						_check(seen.get("taut", -1.0) == seen.get("load", -2.0), "same frame as line tension")
						var error := absf(seen.get("bead", -1.0) - seen.get("landing", -2.0))
						max_landing_error = maxf(error, max_landing_error)
						_check(error <= 1.0 / fps + 0.004, "bead aligns with float")
				else:
					_check(audio._contacts >= 1 and audio._contacts <= 3, "bounded leaf plucks")
					if check_kneel:
						for reach: Dictionary in seen.values():
							_check(reach.cues == 1 and reach.low < 0.42, "one cue per low grasp")
							if reach.cues:
								worst_height = maxf(worst_height, reach.y - reach.low)
								worst_time = maxf(worst_time, absf(reach.at - reach.time))
				actor.set_server_state(actor.tile, "walk")
				actor.set_work({}, "")
				_update(job, 11 + job[4], "walk", 0)
				_check(not audio._result.playing and audio._id == "", "walk clears job")
				runs += 1
				await process_frame
	if actual:
		print("MOTION-02 maximum landing offset %.1f ms" % (1000.0 * max_landing_error))
	if check_kneel:
		print("MOTION-05 plucks %d, maximum offset %.1f ms, %.1f mm" % [plucks, 1000 * worst_time, 1000 * worst_height])
		_check(plucks == 9 and worst_time < 0.05 and worst_height < 0.01, "grasp matches the low wrist")
	await _harvest_pose(actor)
	await _shared_site(actor)
	actor.free()
	print("Rig: %d jobs at 24/60/120 fps, %d matched contacts" % [runs, contacts])


func _run() -> void:
	root.add_child(audio)
	audio.set_enabled(true)
	_preparation()
	_confirmations()
	_last_tick()
	await _interruptions()
	await _stress()
	await _rig_checks()
	audio.stop_all()
	await _drain(150)
	audio.free()
	await process_frame
	print("Gather audio: %d failures" % failures)
	quit(1 if failures else 0)
