extends SceneTree
## Confirmed packet -> actual Encounter -> rig, splash and audio.
## Use -- --require-contact on the combined client. No network or profile.
const Effects := preload("res://scripts/audio/combat_sfx.gd")
const EncounterView := preload("res://scripts/ui/encounter.gd")
signal drained

var fx := Effects.new()
var failures := 0


func _initialize() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		fx.free()
		quit(1)
		return
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		push_error(why)


func _voices() -> int:
	var active := 0
	for voice in fx._impacts:
		active += int(voice.playing)
	return active


func _cue(tick: int, index: int, kind: String, delay: float, mine := true) -> Dictionary:
	return {"tick": tick, "index": index, "kind": kind, "contact": delay, "mine": mine,
		"amount": 0 if kind == "ward" else 3, "x": 2, "y": 12}


func _prepare() -> void:
	fx.prepare_contacts()
	fx._process(1.0 / 60.0)
	_check(fx._bake != null and fx._bank.is_empty(), "incremental preparation")
	fx.set_enabled(false, false)
	fx.prepare_contacts()
	_check(fx._bake == null and not fx.is_processing(), "mute cancels partial clip")
	fx.set_enabled(true, false)
	fx.prepare_contacts()
	var costs: Array[int] = []
	for i in 320:
		var start := Time.get_ticks_usec()
		fx._process(1.0 / 60.0)
		costs.append(Time.get_ticks_usec() - start)
		if not fx.is_processing():
			break
	var bytes := 0
	for kind: String in Effects.LENGTH:
		for take in Effects.TAKES:
			var key := kind + str(take)
			var clip: AudioStreamWAV = fx._bank[key]
			bytes += clip.data.size()
			_check(clip.data == Effects.synthesize(kind, take).data, "block equivalence " + key)
	fx.prepare_contacts()
	_check(not fx.is_processing() and fx._bake == null and _voices() == 0, "prepared once and silent")
	_check(fx._bank.size() == 20 and bytes <= 230000, "bounded cache")
	costs.sort()
	print("Contact %d bytes in %d blocks, p95 %d us, max %d us" % [
		bytes, costs.size(), costs[int(0.95 * costs.size())], costs.back()])


func _timing() -> void:
	var heavy := _cue(4, 0, "power", 0.4)
	fx.confirmed_impact(heavy)
	fx.confirmed_impact(heavy)
	fx.confirmed_impact(_cue(3, 0, "quick", 0.0))
	fx.confirmed_impact(_cue(4, 1, "hurt", 0.0))
	_check(_voices() == 0 and fx._pending.size() == 2, "ordered once, not on arrival")
	fx._process(0.25)
	fx.confirmed_impact(_cue(5, 0, "ward", 0.0))
	_check(_voices() == 1 and fx._impacts[0].playing, "new tick has its own timing")
	fx._process(0.14)
	_check(_voices() == 1, "no early audio")
	fx._process(0.011)
	_check(_voices() == 3 and not fx.is_processing(), "pair at contact")
	fx.stop_all()
	for wait in [-0.1, NAN, INF, 60.0]:
		fx.confirmed_impact(_cue(4, 0, "spark", wait))
	_check(_voices() == 0 and fx._pending.is_empty(), "invalid times rejected")
	fx.confirmed_impact(heavy)
	fx.set_enabled(false, false)
	fx.set_enabled(true, false)
	fx._process(0.5)
	_check(_voices() == 0 and fx._pending.is_empty(), "mute discards pending contact")
	fx.confirmed_impact(heavy)
	_check(not fx.stop_all() and not fx.is_processing(), "pending-only disconnect needs no drain")
	fx._process(0.6)
	_check(_voices() == 0, "no delayed playback on reconnect")
	for i in 30:
		fx.confirmed_impact(_cue(4, i, "quick", 0.15, false))
	fx.confirmed_impact(_cue(4, 30, "power", 0.4))
	fx.confirmed_impact(_cue(4, 31, "hurt", 0.0))
	_check(fx._pending.size() == Effects.MAX_PENDING, "bounded pending batch")
	fx._process(0.41)
	_check(_voices() == 4 and fx._impacts[0].playing, "local response survives crowd")
	_check(fx._pending.is_empty() and not fx.is_processing(), "no deferred overflow")
	fx.stop_all()


func _packet(kind: String, final: bool, pair: bool) -> Dictionary:
	var row := {"name": "Fern", "x": 2, "y": 12, "action": "idle" if final else "duel"}
	if not final:
		row.monster_id = "glimmer"
		row.technique = kind
	var hit := {"tick": 21, "monster_id": "glimmer", "player": "Fern", "kind": kind,
		"amount": 3, "absorbed": 0, "healed": 0, "final": final, "x": 2, "y": 12}
	var packet := {"type": "state", "v": 1, "you": "Fern", "tick": 21, "players": [row],
		"nodes": [], "inventory": {}, "xp": {}, "impacts": [hit]}
	if pair:
		var reply := hit.duplicate()
		reply.kind = "hurt"
		packet.impacts.append(reply)
	return packet


func _distance() -> void:
	var levels := []
	for distance in [1, 4, 7, 8]:
		fx.stop_all()
		fx.set_listener(Vector2i(2 + distance, 12))
		fx.confirmed_impact(_cue(1, 0, "quick", 0.0, false))
		if distance == 8:
			_check(_voices() == 0, "silent at edge")
		else:
			_check(_voices() == 1 and fx._impacts[2].playing, "one observer voice")
			levels.append(fx._impacts[2].volume_db)
	_check(levels[0] < -22 and levels[0] > levels[1] and levels[1] > levels[2], "distance falloff")
	var cave := _cue(2, 0, "quick", 0.0, false)
	cave.x = 34
	cave.y = 23
	fx.set_listener(Grid.HOLLOW_GATE)
	fx.confirmed_impact(cave)
	_check(fx._impacts[2].playing and fx._impacts[2].volume_db < levels[0] - 8.0, "muffled at cave mouth")
	fx.stop_all()
	fx.confirmed_impact(cave)
	_check(_voices() == 0, "no old listener on reconnect")
	fx.set_listener(Vector2i(3, 12))
	fx.confirmed_impact(_cue(3, 0, "power", 0.4, false))
	_check(fx._pending.size() == 1, "audible observer windup")
	fx.set_listener(Vector2i(10, 12))
	fx._process(0.41)
	_check(_voices() == 0 and fx._pending.is_empty(), "ran out of earshot")
	var start := Time.get_ticks_usec()
	for tick in range(4, 36):
		for index in 32:
			fx.confirmed_impact(_cue(tick, index, "power", 0.4, false))
	var cost := Time.get_ticks_usec() - start
	_check(not fx.is_processing() and fx._pending.is_empty(), "no distant queue")
	fx.set_listener(Vector2i(3, 12))
	for index in 30:
		fx.confirmed_impact(_cue(36, index, "quick", 0.0, false))
	_check(_voices() == 2, "peer voice cap")
	fx.confirmed_impact(_cue(36, 30, "quick", 0.0))
	fx.confirmed_impact(_cue(36, 31, "hurt", 0.0))
	_check(_voices() == 4 and is_equal_approx(fx._impacts[1].volume_db, -17.5), "local pair at full level")
	fx.set_enabled(false, false)
	_check(_voices() == 0 and fx._ear == Effects.DETACHED, "mute releases listener and voices")
	fx.set_enabled(true, false)
	print("Distance 1/4/7 tiles %.2f %.2f %.2f dB, 1024 distant events %d us" % [
		levels[0], levels[1], levels[2], cost])


func _observer(panel: Control, splats: Control) -> void:
	var packet := _packet("power", false, true)
	packet.you = "Wren"
	packet.players.append({"name": "Wren", "x": 3, "y": 12, "action": "idle"})
	for distance in [1, 5, 8]:
		fx.stop_all()
		panel.call("reset_impacts")
		splats.call("clear")
		packet.players[1].x = 2 + distance
		var parsed := Protocol.parse(JSON.stringify(packet))
		_check(parsed.ok, "observer snapshot parses")
		var state := WorldState.new()
		state.apply(parsed.state)
		var me := state.local_player()
		fx.set_listener(Vector2i(me.x, me.y))
		panel.call("consume_impacts", state)
		var live: Array = splats.get("_live")
		_check(live.size() == 2 and _voices() == 0, "observer sees pair in windup")
		if splats.has_method("delay_of") and distance < 8:
			for i in 2:
				_check(is_equal_approx(splats.call("delay_of", live[i].info), fx._pending[i].left),
					"observer waits for the same splash")
		splats.call("_process", 0.41)
		fx._process(0.41)
		_check(_voices() == (2 if distance < 8 else 0), "peer pair follows confirmed position")
		_check(not fx._impacts[0].playing and not fx._impacts[1].playing, "observer preserves local voices")
	print("Observer real encounter at 1/5/8 tiles, splash delay API ", splats.has_method("delay_of"))


func _deliver(panel: Control, packet: Dictionary) -> void:
	var parsed := Protocol.parse(JSON.stringify(packet))
	_check(parsed.ok, "return packet parses")
	var state := WorldState.new()
	state.apply(parsed.state)
	fx.observe_listener(state)
	panel.call("consume_impacts", state)


func _return_home(panel: Control, splats: Control) -> void:
	var down := _packet("hurt", true, false)
	down.tick = 22
	down.impacts[0].tick = 22
	down.players[0].x = Grid.SPAWN.x
	down.players[0].y = Grid.SPAWN.y
	var returns := []
	var record := func() -> void: returns.append(fx._ear)
	fx.listener_returned.connect(record)
	fx.stop_all()
	panel.call("reset_impacts")
	splats.call("clear")
	var prior := _packet("power", false, false)
	_deliver(panel, prior)
	fx._process(0.25)
	fx.impact_cue("ward", 0, true)
	_check(_voices() == 1 and fx._pending.size() == 1, "old contact and windup active")
	_deliver(panel, down)
	_deliver(panel, down)
	_check(returns == [Grid.SPAWN], "one local return even on replay")
	_check(fx._pending.is_empty() and _voices() == 1, "only the final hurt survives")
	_check(fx._impacts[0].stream == fx._bank["hurt" + str(fx._previous.hurt)], "last hurt replaces old ward")
	fx._process(0.41)
	_check(_voices() == 1 and not fx.is_processing(), "no late power after return")
	# A stale state must not move the listener back into the duel.
	var stale := WorldState.new()
	stale.apply(Protocol.parse(JSON.stringify(prior)).state)
	fx.observe_listener(stale)
	_check(fx._ear == Grid.SPAWN, "older listener rejected")
	for tile in [Vector2i(3, 12), Grid.SPAWN]:
		fx.stop_all()
		panel.call("reset_impacts")
		splats.call("clear")
		down.you = "Wren"
		down.players = [down.players[0], {"name": "Wren", "x": tile.x, "y": tile.y, "action": "idle"}]
		_deliver(panel, down)
		_check(_voices() == (0 if tile == Grid.SPAWN else 1), "bystander hears the original duel tile")
		_check(returns.size() == 1, "peer defeat preserves listener")
	fx.stop_all()
	panel.call("reset_impacts")
	_deliver(panel, _packet("quick", true, false))
	_check(returns.size() == 1 and _voices() == 1, "victory keeps the listener")
	fx.observe_listener(WorldState.new())
	_check(_voices() == 0 and fx._ear == Effects.DETACHED, "disconnect clears contacts")
	fx.listener_returned.disconnect(record)
	print("Return final hurt once, prior windup cleared, two observers and victory checked")


func _mouth(panel: Control, splats: Control) -> void:
	var packet := _packet("power", false, true)
	packet.you = "Wren"
	packet.players[0].x = 40
	packet.players[0].y = 23
	packet.players[0].monster_id = "weaver"
	packet.players.append({"name": "Wren", "x": 34, "y": 23, "action": "walk"})
	for hit: Dictionary in packet.impacts:
		hit.x = 40
		hit.y = 23
		hit.monster_id = "weaver"
	var levels := []
	for destination in [34, 33, 32]:
		fx.stop_all()
		panel.call("reset_impacts")
		splats.call("clear")
		_deliver(panel, packet)
		_check(fx._pending.size() == 2, "both contacts waiting inside Hollow")
		fx._process(0.25)
		var move := packet.duplicate(true)
		move.tick += 1
		move.players[1].x = destination
		move.players[1].running = true
		move.erase("impacts")
		_deliver(panel, move)
		fx._process(0.16)
		_check(_voices() == (0 if destination == 32 else 2), "distance resampled at contact")
		if destination != 32:
			levels.append(fx._impacts[2].volume_db)
	_check(levels[1] < levels[0] - 10.0, "pair muffled through the mouth")
	print("Crossing delayed pair inside %.2f dB, mouth %.2f dB, outside silent" % levels)


func _combined() -> void:
	var path := "res://scripts/combat/hit_splats.gd"
	if not ResourceLoader.exists(path):
		_check(not OS.get_cmdline_user_args().has("--require-contact"), "integrated client required")
		return
	var panel: Control = EncounterView.new()
	var splats: Control = load(path).new()
	var actor := CharacterView.new()
	root.add_child(panel)
	root.add_child(splats)
	root.add_child(actor)
	actor.setup("Fern", true, Vector2i(2, 12))
	actor.gather_target = Grid.tile_to_world(Vector2i(3, 12))
	actor.set_process(false)
	splats.set_process(false)
	panel.connect("impact", Callable(actor, "react_to_impact"))
	panel.connect("impact", Callable(splats, "add_impact"))
	panel.connect("impact", fx.confirmed_impact)
	var runs := 0
	var slowest := 0
	for fps in [24, 60, 120]:
		var dt: float = 1.0 / fps
		for kind in ["quick", "power", "spark"]:
			for final in [false, true]:
				fx.stop_all()
				panel.call("reset_impacts")
				splats.call("clear")
				var parsed := Protocol.parse(JSON.stringify(_packet(kind, final, not final)))
				_check(parsed.ok, "packet parses")
				var state := WorldState.new()
				state.apply(parsed.state)
				var me := state.local_player()
				actor.set_server_state(actor.tile, me.action)
				actor.call("set_technique", me.technique, 0 if final else 3)
				panel.call("consume_impacts", state)
				panel.call("consume_impacts", state)
				fx.set_process(false)
				var live: Array = splats.get("_live")
				_check(live.size() == (1 if final else 2), "one splash per accepted hit")
				if final:
					_check(_voices() == 1 and live[0].age == 0.0, "immediate finisher without snapshot move")
				else:
					var delay: float = live[0].info.contact
					_check(delay > 0.0 and _voices() == 0, "silent windup")
					var frame := 0
					for i in ceili(0.5 * fps):
						actor._process(dt)
						splats.call("_process", dt)
						var start := Time.get_ticks_usec()
						fx._process(dt)
						slowest = maxi(slowest, Time.get_ticks_usec() - start)
						var due: bool = live[0].age >= 0.0
						_check(due == (live[1].age >= 0.0), "pulse follows strike")
						_check(_voices() == (2 if due else 0), "splash and sound share frame")
						if due:
							frame = i + 1
							var elapsed := float(actor.get("_technique_time"))
							_check(absf(elapsed - delay) <= dt + 0.00001, "aligned rig clock")
							break
					_check(frame > 0 and absf(frame * dt - delay) <= dt + 0.00001, "within one frame")
					_check(fx._impacts[0].playing, "hurt uses reserved voice")
				runs += 1
				actor._process(1.6)
				await process_frame
	print("Contact rig and splash %d cases, slowest dispatch %d us" % [runs, slowest])
	_observer(panel, splats)
	_return_home(panel, splats)
	_mouth(panel, splats)
	fx.stop_all()
	panel.free()
	splats.free()
	actor.free()


func _run() -> void:
	root.add_child(fx)
	fx.set_enabled(true, false)
	_prepare()
	_timing()
	await _combined()
	_distance()
	# A long synthesis frame can consume a SceneTree timer immediately.
	# Give the Dummy mixer real time to release its stopped playback refs.
	var deadline := Time.get_ticks_msec() + 200
	var finish := func() -> void:
		if Time.get_ticks_msec() >= deadline:
			drained.emit()
	process_frame.connect(finish)
	await drained
	process_frame.disconnect(finish)
	fx.free()
	await process_frame
	print("Contact failures: %d" % failures)
	quit(1 if failures else 0)
