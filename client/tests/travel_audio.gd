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
	_frame([_player("Fern", 14, 8)])
	engine._process(1.0 / 60.0)
	_check(engine._bake == null and engine._bank.is_empty(), "no preparation while muted")
	engine.set_enabled(true)
	engine.observe(world, characters)
	engine._process(1.0 / 60.0)
	_check(engine._bake.cursor == Travel.BLOCK, "one bounded block")
	engine.set_enabled(false)
	_check(engine._bake == null and not engine.is_processing(), "mute drops partial PCM")
	engine.set_enabled(true)
	engine.observe(world, characters)
	_frame([_player("Fern", 16, 8, true)])
	for i in 15:
		characters.Fern._process(1.0 / 24.0)
		var start := Time.get_ticks_usec()
		engine._process(1.0 / 24.0)
		cost = maxi(cost, Time.get_ticks_usec() - start)
		_check(engine._bank.size() == floori((i + 1) / 3.0), "one clip per three frames")
		if i == 2:
			_check(engine._bank.has("timber"), "prepare listener's material first")
			_check(engine._voices[0].playing and engine._voices[0].stream == engine._bank.timber,
				"cold deck start meets first running contact at 24 fps")
	_check(not engine.is_processing() and engine._bake == null, "idle after warmup")
	for key: String in Travel.MATERIALS:
		var clip: AudioStreamWAV = engine._bank[key]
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
	print("Travel PCM %d bytes, max sample %d, slowest block %d us" % [bytes, peak, cost])


func _peak(capture: AudioEffectCapture, duration: float) -> float:
	await create_timer(duration).timeout
	var samples := capture.get_buffer(capture.get_frames_available())
	_check(not samples.is_empty() and capture.get_discarded_frames() == 0, "complete capture")
	var peak := 0.0
	for sample in samples:
		peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
	return peak


# A lost duel relocates the listener in the same snapshot as the last hurt.
# A running score must also leave the old scene when effects are disabled.
func _home_mix(panel: Control, combat: Node, river: Node, score: Node, effects: bool) -> void:
	_reset()
	panel.call("reset_impacts")
	combat.stop_all()
	river.stop_all()
	score.stop_all()
	combat.set_enabled(effects, false)
	engine.set_enabled(effects)
	river.set_enabled(effects)
	score.set_music_enabled(true)
	_frame([_player("Fern", 16, 11)], "rain")
	combat.observe_listener(world)
	river.set_listener(Vector2(16, 11), 720, "rain")
	score.set_scene("bellwater", 720, "rain")
	for i in 60:
		river._process(1.0 / 60.0)
	score._wait = 0.0
	score._process(0.016)
	_frame([_player("Fern", 17, 11)], "rain")
	combat.observe_listener(world)
	for i in 9:
		characters.Fern._process(1.0 / 60.0)
		engine._process(1.0 / 60.0)
	_check(engine._voices[0].playing == effects and river._voices[1].playing == effects, "approach in rain")
	_check(score._parts[0].playing, "independent score playing before return")
	var down := baseline.duplicate(true)
	down.tick += 1
	down.players = [_player("Fern", Grid.SPAWN.x, Grid.SPAWN.y, false, "idle")]
	down.impacts = [{"tick": down.tick, "monster_id": "mire", "player": "Fern", "kind": "hurt",
		"amount": 1, "absorbed": 0, "healed": 0, "final": true, "x": 17, "y": 11}]
	var parsed := Protocol.parse(JSON.stringify(down))
	_check(parsed.ok, "home snapshot parses")
	world.apply(parsed.state)
	combat.observe_listener(world)
	_check(engine._tracks.is_empty() and river._river == 0.0 and score._region.is_empty(), "old location gone")
	for voice in engine._voices + river._voices + score._parts:
		_check(not voice.playing, "old location released its voices")
	characters.Fern.set_server_state(Grid.SPAWN, "idle")
	engine.observe(world, characters)
	river.set_listener(Grid.SPAWN, 720, "rain")
	score.set_scene("bellwater", 720, "rain")
	panel.call("consume_impacts", world)
	combat.observe_listener(world)
	panel.call("consume_impacts", world)
	_check(combat._impacts[0].playing == effects, "final hurt follows effects mute")
	_check(score._music and score._region == "bellwater" and score._wait == 3.0, "fresh phrase rest")
	_check((score._duck < 1.0) == effects, "no muted emphasis on the new scene")
	for i in 30:
		characters.Fern._process(1.0 / 60.0)
		engine._process(1.0 / 60.0)
		river._process(1.0 / 60.0)
	_check(not engine._voices[0].playing, "no footsteps along the return jump")
	_check(river._voices[1].playing == effects and river._river < 0.32, "new weather and river gain")
	print("Return mix effects %s, home river %.3f, score rest %.1f s" % [effects, river._river, score._wait])


# Optional combined-tree check. No fake encounter fallback on older clients.
func _crossing() -> void:
	_reset()
	var panel: Control = preload("res://scripts/ui/encounter.gd").new()
	root.add_child(panel)
	if not panel.has_signal("impact_cue"):
		_check(false, "real Encounter required")
		panel.free()
		return
	var combat := preload("res://scripts/audio/combat_sfx.gd").new()
	var river := preload("res://scripts/audio/river_soundscape.gd").new()
	var score := preload("res://scripts/audio/gather_score.gd").new()
	var signal_in := Signal(panel, "impact_cue")
	var received := []
	for part in [combat, river, score]:
		root.add_child(part)
	panel.connect("impact", combat.confirmed_impact)
	for listener in [engine, river, score]:
		combat.combat_focus.connect(listener.combat_focus)
		combat.listener_returned.connect(listener.stop_all)
	signal_in.connect(func(kind: String, amount: int, mine: bool) -> void: received.append([kind, amount, mine]))
	combat.set_enabled(true, false)
	river.set_enabled(true)
	score.set_music_enabled(true)
	_frame([_player("Fern", 14, 8)], "rain")
	river.set_listener(Grid.BRIDGE, 360, world.world.weather)
	score.set_scene("bellwater", 360, world.world.weather)
	for i in 550:
		river._process(1.0 / 60.0)
	for i in 100:
		score._process(1.0 / 60.0)
	score._wait = 0.0
	score._process(1.0 / 60.0)
	var slot := AudioServer.get_bus_effect_count(0)
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 1.5
	AudioServer.add_bus_effect(0, capture)
	await process_frame
	await process_frame
	await create_timer(0.12).timeout
	capture.clear_buffer()
	var bed := await _peak(capture, 0.16)
	_frame([_player("Fern", 15, 8, false, "idle")], "rain")
	panel.call("consume_impacts", world)
	_check(received.is_empty(), "compact motion cannot duck or hit")
	for i in 9:
		characters.Fern._process(1.0 / 60.0)
		engine._process(1.0 / 60.0)
	var foot := engine._voices[0]
	_check(foot.playing and foot.stream == engine._bank.timber, "step on confirmed deck")
	var step_db := foot.volume_db
	var lead := score._parts[0]
	var before := lead.volume_linear
	var full := baseline.duplicate(true)
	var next_note := score._wait
	for distant in [true, false]:
		full.tick += 1
		var who := "Oak" if distant else "Wren"
		var foe := "glimmer" if distant else "mire"
		var tile := Vector2i(3, 12) if distant else Vector2i(18, 11)
		var peer := _player(who, tile.x - 1, tile.y, false, "duel")
		peer.monster_id = foe
		full.players = [baseline.players[0], peer]
		full.impacts = [{"tick": full.tick, "monster_id": foe, "player": who, "kind": "quick",
			"amount": 2, "absorbed": 0, "healed": 0, "final": false, "x": tile.x, "y": tile.y}]
		var observed := Protocol.parse(JSON.stringify(full))
		_check(observed.ok, "peer contact parses")
		world.apply(observed.state)
		combat.observe_listener(world)
		panel.call("consume_impacts", world)
		_check(received == [["quick", 2, false]], "one peer cue")
		received.clear()
		_check(step_db == foot.volume_db and score._wait == next_note, "gait and phrase keep time")
		if distant:
			_check(score._duck == 1.0 and river._duck == 1.0, "distant duel leaves crossing alone")
		else:
			_check(score._duck > 0.8 and score._duck < 1.0 and river._duck < 1.0, "soft nearby emphasis")
			_check(lead.volume_linear < before and combat._impacts[2].playing, "nearby cue under melody")
	print("Travel nearby duel score %.3f, river %.3f, unchanged step %.2f dB" % [
		score._duck, river._duck, step_db])
	full.players = baseline.players
	full.tick += 1
	full.impacts = [{"tick": full.tick, "monster_id": "glimmer", "player": "Fern", "kind": "hurt",
		"amount": 2, "absorbed": 0, "healed": 0, "final": false, "x": 15, "y": 8}]
	var parsed := Protocol.parse(JSON.stringify(full))
	_check(parsed.ok, "contact snapshot")
	world.apply(parsed.state)
	combat.observe_listener(world)
	engine.observe(world, characters)
	capture.clear_buffer()
	panel.call("consume_impacts", world)
	panel.call("consume_impacts", world)
	_check(received == [["hurt", 2, true]] and combat._impacts[0].playing, "one local cue on replay")
	_check(foot.volume_db < step_db - 6.0 and river._duck < 0.7, "duck step and river together")
	_check(lead.playing and lead.volume_linear < before * 0.4, "independent score ducks")
	var hit := await _peak(capture, 0.40)
	_check(bed > 0.001 and hit > bed and hit < 0.8, "audible contact with headroom")
	engine.set_enabled(false)
	river.set_enabled(false)
	combat.set_enabled(false, false)
	# Effects mute leaves music running. An explicit music mute prevents
	# subsequent focus changes from reviving either instrument.
	_check(score._music and score.is_processing(), "effects mute preserves music")
	score.set_music_enabled(false)
	score.combat_focus(1.0)
	_check(not score.is_processing() and score._duck == 1.0, "music mute holds during combat")
	await create_timer(0.16).timeout
	capture.clear_buffer()
	full.tick += 1
	full.impacts[0].tick = full.tick
	world.apply(Protocol.parse(JSON.stringify(full)).state)
	panel.call("consume_impacts", world)
	_check(received.size() == 2, "fresh confirmed hit reaches muted components")
	baseline = full
	_frame([_player("Fern", 16, 8)], "rain")
	panel.call("consume_impacts", world)
	_check(received.size() == 2, "next compact frame does not replay hit")
	for i in 15:
		characters.Fern._process(1.0 / 60.0)
		engine._process(1.0 / 60.0)
	var quiet := await _peak(capture, 0.15)
	_check(quiet == 0.0, "crossing mute")
	print("Travel Encounter mix dBFS bed %.2f hit %.2f, muted peak %.5f" % [
		linear_to_db(bed), linear_to_db(hit), quiet])
	AudioServer.remove_bus_effect(0, slot)
	_home_mix(panel, combat, river, score, true)
	_home_mix(panel, combat, river, score, false)
	score.stop_all()
	river.stop_all()
	combat.stop_all()
	await create_timer(0.2).timeout
	panel.free()
	score.free()
	river.free()
	combat.free()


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
	if OS.get_cmdline_user_args().has("--require-encounter"):
		await _crossing()
	_reset()
	await create_timer(0.2).timeout
	engine.free()
	await process_frame
	print("Travel failures: %d" % failures)
	quit(1 if failures else 0)
