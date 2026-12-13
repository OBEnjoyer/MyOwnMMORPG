extends SceneTree
## Cold arrival at the bridge. Simulate presentation frames synchronously
## so the measured work excludes scene drawing, sleeps and packet parsing.
const Combat := preload("res://scripts/audio/combat_sfx.gd")
const Score := preload("res://scripts/audio/gather_score.gd")
const Travel := preload("res://scripts/audio/travel_sfx.gd")
const River := preload("res://scripts/audio/river_soundscape.gd")
const EncounterView := preload("res://scripts/ui/encounter.gd")
var failures := 0


func _initialize() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		quit(1)
		return
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _packet(tick: int, x: int) -> Dictionary:
	var hits := []
	if tick == 2:
		for kind in ["power", "hurt"]:
			hits.append({"tick": tick, "monster_id": "mire", "player": "Wren", "kind": kind,
				"amount": 3, "absorbed": 0, "healed": 0, "final": false, "x": 17, "y": 11})
	var rows := [{"name": "Fern", "x": x, "y": 8, "action": "idle", "running": true},
		{"name": "Wren", "x": 17, "y": 11, "action": "duel", "monster_id": "mire", "technique": "power"}]
	return {"type": "state", "v": 1, "tick": tick, "players": rows, "you": "Fern",
		"world": {"minute": 370, "weather": "rain"}, "impacts": hits, "nodes": [], "inventory": {}, "xp": {}}


func _arrival(fps: int) -> void:
	var dt := 1.0 / fps
	var actor := CharacterView.new()
	var panel: Control = EncounterView.new()
	var combat := Combat.new()
	var score := Score.new()
	var travel := Travel.new()
	var river := River.new()
	var layers := [travel, river, score, combat]
	for node in layers + [actor, panel]:
		root.add_child(node)
	var real := panel.has_signal("impact")
	_check(real or not OS.get_cmdline_user_args().has("--require-encounter"), "real Encounter required")
	if real:
		panel.connect("impact", combat.confirmed_impact)
	var focus := []
	combat.combat_focus.connect(func(level: float) -> void: focus.append(level))
	for layer in [travel, river, score]:
		combat.combat_focus.connect(layer.combat_focus)
	var state := WorldState.new()
	var views := {"Fern": actor}
	actor.setup("Fern", true, Grid.BRIDGE)
	combat.set_enabled(false, false)
	for tick in [1, 2]:
		var parsed := Protocol.parse(JSON.stringify(_packet(tick, 15 if tick == 1 else 17)))
		_check(parsed.ok, "arrival snapshot")
		state.apply(parsed.state)
		var me := state.local_player()
		var tile := Vector2i(me.x, me.y)
		actor.set_server_state(tile, me.action)
		actor.running = me.running
		combat.observe_listener(state)
		travel.observe(state, views)
		river.set_listener(tile, state.world.minute, state.world.weather)
		score.set_scene(Grid.region_of(tile), state.world.minute, state.world.weather)
		combat.prepare_contacts()
		if tick == 1:
			for layer in layers:
				_check(not layer.is_processing(), "muted arrival does no preparation")
			travel.set_enabled(true)
			river.set_enabled(true)
			score.set_music_enabled(true)
			combat.set_enabled(true, false)
			travel.observe(state, views)
		if real:
			panel.call("consume_impacts", state)
		elif tick == 2:
			for i in 2:
				var hit: Dictionary = _packet(2, 17).impacts[i]
				hit.merge({"index": i, "mine": false, "contact": 0.40 if i == 0 else 0.0})
				combat.confirmed_impact(hit)
	_check(combat._pending.size() == 2 and focus.is_empty(), "silent windup")
	var times: Array[int] = []
	var contact_us := 0
	var first_foot := 0
	var first_score := 0
	var first_contact := 0
	var warm := 0
	var voice_count := 0
	var ready := 0
	for frame in range(1, 821):
		var phase := actor._stride
		actor._process(dt)
		var start := Time.get_ticks_usec()
		for layer in layers:
			if layer.is_processing():
				layer._process(dt)
		var elapsed := Time.get_ticks_usec() - start
		if first_foot == 0 and cos(phase) > 0 and cos(actor._stride) <= 0:
			first_foot = frame
			_check(travel._voices[0].playing, "first running foot audible at %d fps" % fps)
		if first_score == 0 and score._beat != 0:
			first_score = frame
		if first_contact == 0 and not focus.is_empty():
			first_contact = frame
			contact_us = elapsed
			_check(focus.size() == 2, "confirmed pair dispatched together")
		if ready == 0:
			times.append(elapsed)
			if combat._bank.size() == 20 and river._bank.streams.size() == 7 and score._samples.size() == 3 \
					and travel._bank.size() == 5:
				ready = frame
		else:
			warm = maxi(warm, elapsed)
			if frame - ready >= 60 and first_score > 0:
				break
		var live := 0
		for voice in combat._impacts + score._parts + travel._voices + river._voices:
			live += int(voice.playing)
		voice_count = maxi(voice_count, live)
	_check(first_foot > 0 and first_score > 0 and first_score <= fps * 3 + 1, "opening deadlines")
	_check(first_contact > 0 and absf(first_contact * dt - 0.4) <= dt + 0.00001, "contact deadline")
	_check(ready > 0 and voice_count <= 13, "finite preparation and bounded active voices")
	var bytes := 0
	for wav in combat._bank.values() + travel._bank.values() + score._samples + river._bank.streams.values():
		bytes += wav.data.size()
	_check(bytes < 768 * 1024, "combined PCM budget")
	times.sort()
	print("Arrival %d fps foot %d hit %d music %d ready %d frames, %d bytes, %d voices" % [
		fps, first_foot, first_contact, first_score, ready, bytes, voice_count])
	print("Arrival %d fps p50/p95/max %d/%d/%d us, pair %d us, warm max %d us" % [
		fps, times[times.size() / 2], times[int(times.size() * 0.95)], times.back(), contact_us, warm])
	for layer in layers:
		layer.stop_all()
		_check(not layer.is_processing() and not layer.stop_all(), "clean stop")
	for node in layers + [actor, panel]:
		node.free()


func _run() -> void:
	for fps in [24, 60, 120]:
		_arrival(fps)
		await process_frame
	await create_timer(0.2).timeout
	print("Arrival failures: %d" % failures)
	quit(1 if failures else 0)
