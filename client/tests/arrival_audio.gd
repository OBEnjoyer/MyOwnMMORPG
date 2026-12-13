extends SceneTree
## Cold arrival at the bridge. Simulate presentation frames synchronously
## so the measured work excludes scene drawing, sleeps and packet parsing.
const Combat := preload("res://scripts/audio/combat_sfx.gd")
const Score := preload("res://scripts/audio/gather_score.gd")
const Travel := preload("res://scripts/audio/travel_sfx.gd")
const River := preload("res://scripts/audio/river_soundscape.gd")
const EncounterView := preload("res://scripts/ui/encounter.gd")
signal mixer_drained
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
		var pair_ready := combat._bank.has("power0") and combat._bank.has("hurt0")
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
			_check(pair_ready, "pair rendered before dispatch")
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


# First confirmed pair while a different take is in progress. Every
# contact must use completed PCM, with no sample creation on dispatch.
func _pairs() -> void:
	var checked := 0
	var slowest := 0
	for fps in [24, 60, 120]:
		var dt: float = 1.0 / fps
		for kind: String in ["quick", "power", "spark"]:
			var fx := Combat.new()
			root.add_child(fx)
			fx.set_enabled(true, false)
			fx.prepare_contacts()
			fx._process(dt)
			var wait: float = {"quick": 0.15, "power": 0.40, "spark": 0.34}[kind]
			var hit := {"tick": 10, "index": 0, "kind": kind, "amount": 3, "contact": wait, "mine": true}
			fx.confirmed_impact(hit)
			fx.confirmed_impact({"tick": 10, "index": 1, "kind": "hurt", "amount": 1, "mine": true})
			for frame in ceili(wait * fps) + 1:
				var strike: AudioStreamWAV = fx._bank.get(kind + "0")
				var hurt: AudioStreamWAV = fx._bank.get("hurt0")
				var start := Time.get_ticks_usec()
				fx._process(dt)
				var elapsed := Time.get_ticks_usec() - start
				if fx._impacts[0].playing:
					_check(strike != null and hurt != null, "ready before " + kind + " at " + str(fps))
					_check(fx._impacts[0].stream == hurt and fx._impacts[1].stream == strike, "reused pair")
					_check(absf((frame + 1) * dt - wait) <= dt + 0.00001, "pair on original frame")
					slowest = maxi(slowest, elapsed)
					checked += 1
					break
			_check(fx._pending.is_empty(), "no stale windup")
			for sound: String in [kind, "hurt"]:
				var clip: AudioStreamWAV = fx._bank.get(sound + "0")
				_check(clip != null and clip.data == Combat.synthesize(sound, 0).data, "original attack and tail")
			fx.stop_all()
			fx.free()
			await process_frame
	_check(checked == 9, "all cold contact pairs")
	print("Cold %d confirmed pairs, max combat dispatch %d us" % [checked, slowest])


func _cancel() -> void:
	var fx := Combat.new()
	root.add_child(fx)
	fx.set_enabled(true, false)
	fx.prepare_contacts()
	fx._process(0.01)
	var hit := {"tick": 7, "index": 0, "kind": "spark", "amount": 3, "contact": 0.34, "mine": true}
	fx.confirmed_impact(hit)
	fx._process(0.01)
	_check(fx._priority != null and fx._bake != null, "one priority and one suspended take")
	fx.set_enabled(false, false)
	_check(fx._priority == null and fx._bake == null and not fx.is_processing(), "mute cancels both")
	fx.set_enabled(true, false)
	fx.prepare_contacts()
	fx._process(0.4)
	_check(not fx._impacts[1].playing and fx._pending.is_empty(), "no deferred replay")
	fx.stop_all()
	fx.free()


# The first positive-to-negative stride crossing plants the right foot.
# Check its shoe against the animated deck, independent of the sound bank.
func _sole(actor: CharacterView) -> float:
	var mesh := actor._body.mesh
	var skin := actor._body.skin
	var ankle := actor._rig.find_bone("AnkleR")
	var heel := actor._rig.global_transform * actor._rig.get_bone_global_pose(ankle).origin
	var deck: float = actor.call("ground_height", heel)
	_check(deck > 0.03, "actual planting ankle is above the arched deck")
	var low := INF
	for surface in mesh.get_surface_count():
		if mesh.surface_get_material(surface).resource_name != "Sole":
			continue
		var data := mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
		var binds: PackedInt32Array = data[Mesh.ARRAY_BONES]
		var width := int(weights.size() / verts.size())
		for i in verts.size():
			var point := Vector3.ZERO
			var right := false
			for slot in width:
				var j := i * width + slot
				if weights[j] == 0.0:
					continue
				var bind := binds[j]
				var bone := skin.get_bind_bone(bind)
				if bone < 0:
					bone = actor._rig.find_bone(skin.get_bind_name(bind))
				right = right or bone == ankle
				var pose := actor._rig.global_transform * actor._rig.get_bone_global_pose(bone)
				point += (pose * skin.get_bind_pose(bind) * verts[i]) * weights[j]
			if right:
				var floor_y: float = actor.call("ground_height", point)
				low = minf(low, point.y - floor_y)
	_check(is_finite(low) and low <= 0.01, "sole reached deck at the plant")
	return low


func _approaches() -> void:
	var contacts := 0
	var measured := 0
	var lowest := 0.0
	for bridge in [Grid.BRIDGE, Grid.SOUTH_BRIDGE]:
		for direction: int in [-1, 1]:
			for run: bool in [true, false]:
				for fps: int in [24, 60, 120]:
					var actor := CharacterView.new()
					var steps := Travel.new()
					root.add_child(actor)
					root.add_child(steps)
					var state := WorldState.new()
					var start := Grid.RIVER_X - direction * 2
					var dt := 1.0 / fps
					actor.setup("Fern", true, Vector2i(start, bridge.y))
					steps.set_enabled(true)
					for tick in [1, 2]:
						var x := start if tick == 1 else start + direction * (2 if run else 1)
						var raw := _packet(tick, x)
						raw.players = [_player_row(x, bridge.y, run)]
						raw.erase("impacts")
						var parsed := Protocol.parse(JSON.stringify(raw))
						_check(parsed.ok, "bank approach parses")
						state.apply(parsed.state)
						var me := state.local_player()
						actor.set_server_state(Vector2i(me.x, me.y), me.action)
						actor.running = me.running
						steps.observe(state, {"Fern": actor})
						if tick == 1:
							steps._process(dt) # One frame spent preparing the bank surface.
					for frame in int(fps / 4.0):
						actor._process(dt)
						steps._process(dt)
						if cos(actor._stride) <= 0.0:
							var voice := steps._voices[0]
							if voice.playing and voice.stream == steps._bank.get("timber"):
								contacts += 1
							if actor.has_method("ground_height"):
								lowest = minf(lowest, _sole(actor))
								measured += 1
							break
					steps.stop_all()
					steps.free()
					actor.free()
				await process_frame
	print("Arrival bridge first steps %d/24, measured soles %d, lowest %.1f mm" % [contacts, measured, lowest * 1000])
	_check(contacts == 24, "first confirmed timber step on either approach")
	_check(measured == 24 or not OS.get_cmdline_user_args().has("--require-deck"), "MOTION-14 required")


func _player_row(x: int, y: int, running: bool) -> Dictionary:
	return {"name": "Fern", "x": x, "y": y, "action": "idle", "running": running}


func _run() -> void:
	await _approaches()
	_cancel()
	await _pairs()
	for fps in [24, 60, 120]:
		_arrival(fps)
		await process_frame
	# The last synthetic run can occupy a single long frame, consuming a
	# SceneTree timer before the audio thread releases stopped playbacks.
	var deadline := Time.get_ticks_msec() + 200
	var finish := func() -> void:
		if Time.get_ticks_msec() >= deadline:
			mixer_drained.emit()
	process_frame.connect(finish)
	await mixer_drained
	process_frame.disconnect(finish)
	print("Arrival failures: %d" % failures)
	quit(1 if failures else 0)
