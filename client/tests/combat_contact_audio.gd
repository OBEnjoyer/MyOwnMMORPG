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
