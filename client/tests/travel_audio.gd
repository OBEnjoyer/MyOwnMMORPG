extends SceneTree
## Feed compact movement frames through the client protocol, WorldState and
## actual animated character. No sockets or saved settings are involved.
const Travel := preload("res://scripts/audio/travel_sfx.gd")
var engine := Travel.new()
var world := WorldState.new()
var characters := {}
var baseline := {}
var failures := 0


func _initialize() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		engine.free()
		quit(1)
		return
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		push_error(why)


func _player(who: String, x: int, y: int, run := false, action := "walk") -> Dictionary:
	return {"name": who, "x": x, "y": y, "action": action, "running": run}


func _frame(players: Array, weather := "clear") -> void:
	var sky := {"minute": 720, "weather": weather}
	if baseline.is_empty():
		baseline = {"type": "state", "v": 1, "you": "Fern", "tick": 1, "players": players,
			"world": sky, "nodes": [], "inventory": {}, "xp": {}}
	else:
		var motion := {"type": "motion", "v": 1, "you": "Fern", "base": baseline.tick,
			"tick": baseline.tick + 1, "players": players, "world": sky}
		baseline = Protocol.rebuild_motion(baseline, Protocol.decode(JSON.stringify(motion)).data)
	var parsed := Protocol.parse(JSON.stringify(baseline))
	_check(parsed.ok, "valid protocol")
	if not parsed.ok:
		return
	world.apply(parsed.state)
	for who: String in world.players:
		var p: Dictionary = world.players[who]
		var target := Vector2i(p.x, p.y)
		var actor: CharacterView = characters.get(who)
		if actor == null:
			actor = CharacterView.new()
			root.add_child(actor)
			actor.setup(who, who == world.you, target)
			actor.set_process(false)
			characters[who] = actor
		actor.set_server_state(target, p.action)
		actor.running = p.get("running", false)
	engine.observe(world, characters)
	engine.set_process(false)


func _reset() -> void:
	engine.stop_all()
	for actor: CharacterView in characters.values():
		actor.free()
	characters.clear()
	baseline = {}
	world.reset()


func _walk(fps: int, run: bool) -> int:
	_reset()
	_frame([_player("Fern", 10, 8)])
	var actor: CharacterView = characters.Fern
	var last := 0.0
	var contacts := 0
	var deck := 0
	var dt := 1.0 / fps
	var speed := 2 if run else 1
	for x in range(10 + speed, 21, speed):
		_frame([_player("Fern", x, 8, run, "idle" if x == 20 else "walk")])
		var track: Travel.Track = engine._tracks.Fern
		engine.observe(world, characters)
		for i in floori(0.25 * fps):
			var old := track.take
			var prior := actor._stride
			actor._process(dt)
			engine._process(dt)
			# Independent count of returned feet from accumulated stride.
			var plant := floori((prior + PI * 0.5) / PI) != floori((actor._stride + PI * 0.5) / PI)
			if actor._stride < prior:
				plant = false # normal-speed wrap does not cross a contact
			_check(plant == (track.take != old), "one sound per plant")
			if track.take != old:
				var voice := engine._voices[0]
				_check(voice.playing and voice.pitch_scale != last, "varied local footfall")
				last = voice.pitch_scale
				if voice.stream == engine._bank.timber:
					deck += 1
				contacts += 1
			var take := track.take
			engine._process(dt)
			_check(track.take == take, "no duplicate processing")
	_check(deck >= 1 and deck <= 3, "only deck contacts use timber")
	_check(contacts == (6 if run else 8), "10 m cadence including final idle step")
	_check(not engine._tracks.Fern.moving, "rest at accepted destination")
	return contacts


func _guardrails() -> void:
	_reset()
	_frame([_player("Fern", 10, 8)])
	var actor: CharacterView = characters.Fern
	actor.set_server_state(Vector2i(11, 8), "walk")
	actor._process(0.2)
	engine._process(0.2)
	_check(not engine._voices[0].playing, "no accepted frame")
	_frame([_player("Fern", 20, 8)])
	actor._process(0.1)
	engine._process(0.1)
	_check(not engine._voices[0].playing, "snap is silent")
	_frame([_player("Fern", 21, 8)])
	for i in 15:
		actor._process(1.0 / 60.0)
		engine._process(1.0 / 60.0)
	_check(engine._voices[0].playing, "confirmed contact")
	engine.impact_cue("hurt", 1, true)
	_check(engine._voices[0].volume_db <= -38.0, "combat leaves room")
	engine.set_enabled(false)
	_frame([_player("Fern", 22, 8)])
	actor._process(0.24)
	engine.set_enabled(true)
	engine._process(0.1)
	_check(not engine._voices[0].playing and engine._tracks.is_empty(), "muted movement discarded")
	_frame([_player("Fern", 22, 8)])
	_check(not engine._tracks.Fern.moving, "rejoin starts silently")


func _peer(db_distance: int) -> float:
	_reset()
	for x in [10, 11]:
		_frame([_player("Fern", 10, 8, false, "idle"), _player("Oak", x, 8 + db_distance)])
		for i in 15:
			characters.Oak._process(1.0 / 60.0)
			engine._process(1.0 / 60.0)
	var peer := engine._voices[1]
	_check(not engine._voices[0].playing, "peer cannot take listener voice")
	_check(peer.playing == (db_distance < Travel.RANGE), "peer range")
	return peer.volume_db if peer.playing else -100.0


func _crowd() -> void:
	var near_db := _peer(1)
	var far_db := _peer(5)
	_check(near_db > far_db + 15.0 and _peer(8) == -100.0, "distance rolloff and cutoff")
	_reset()
	var costs: Array[int] = []
	for tick in 17:
		var people := [_player("Fern", 10 + tick % 2, 8)]
		for i in 8:
			people.append(_player("Peer" + char(65 + i), 10 + tick % 2, 16 - i))
		_frame(people)
		_check(engine._tracks.size() == 7 and not engine._tracks.has("PeerA"), "six nearest peers")
		for i in 15:
			for actor: CharacterView in characters.values():
				actor._process(1.0 / 60.0)
			var start := Time.get_ticks_usec()
			engine._process(1.0 / 60.0)
			costs.append(Time.get_ticks_usec() - start)
		if tick == 1:
			_check(engine._voices.all(func(p: AudioStreamPlayer) -> bool: return p.playing),
				"three simultaneous steps including listener")
		await process_frame
	_check(engine._voices.size() == 3 and engine.get_child_count() == 3, "bounded players")
	_frame([_player("Fern", 10, 8, false, "idle")])
	_check(engine._tracks.size() == 1, "departures untracked")
	_check(engine.stop_all() and not engine.stop_all(), "drain once")
	_check(not engine.is_processing() and engine._tracks.is_empty(), "disconnect stops tracking")
	costs.sort()
	print("Travel 9 actors, near %.1f dB far %.1f dB, audio p95 %d us, max %d us" % [
		near_db, far_db, costs[int(0.95 * costs.size())], costs.back()])


func _surfaces() -> void:
	_check(Travel.surface(Vector2(13.6, 8), "clear") == "timber", "west deck edge")
	_check(Travel.surface(Vector2(15, 23), "rain") == "timber", "south crossing")
	_check(Travel.surface(Vector2(13.4, 8), "clear") == "earth", "west landing")
	_check(Travel.surface(Vector2(10, 8), "rain") == "sedge", "wet verge")
	_check(Travel.surface(Vector2(12, 22), "clear") == "sedge", "marsh")
	_check(Travel.surface(Vector2(29, 3), "mist") == "stone", "Starwell")
	_check(Travel.surface(Vector2(35, 23), "rain") == "hollow", "sheltered rock")
	var hashes := {}
	var peak := 0
	var bytes := 0
	var cost := 0
	for key: String in Travel.MATERIALS:
		var start := Time.get_ticks_usec()
		var clip := Travel._render(key)
		cost = maxi(cost, Time.get_ticks_usec() - start)
		var data := clip.data
		_check(clip.loop_mode == AudioStreamWAV.LOOP_DISABLED, "one shot")
		_check(data.decode_s16(0) == 0 and data.decode_s16(data.size() - 2) == 0, "taper")
		bytes += data.size()
		var high := 0
		for i in Travel.FRAMES:
			high = maxi(high, absi(data.decode_s16(i * 2)))
		_check(high > 5000 and high < 25000, "clip peak " + key)
		peak = maxi(peak, high)
		hashes[hash(data)] = true
	_check(hashes.size() == 5 and bytes <= 20 * 1024, "distinct bounded material bank")
	print("Travel PCM %d bytes, max sample %d, slowest bake %d us" % [bytes, peak, cost])


func _run() -> void:
	root.add_child(engine)
	_surfaces()
	engine.set_enabled(true)
	var total := 0
	for fps in [24, 60, 120]:
		for run in [false, true]:
			total += _walk(fps, run)
			await process_frame
	print("Travel confirmed rig contacts: %d" % total)
	_guardrails()
	await _crowd()
	_reset()
	await create_timer(0.2).timeout
	engine.free()
	await process_frame
	print("Travel failures: %d" % failures)
	quit(1 if failures else 0)
