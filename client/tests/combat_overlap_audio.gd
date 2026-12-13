extends SceneTree
## First encounters, before all articulations are ready. Use the real
## decoder and signal where available, or its contract on older clients.
const Combat := preload("res://scripts/audio/combat_sfx.gd")
const EncounterView := preload("res://scripts/ui/encounter.gd")
const CONTACT := {"quick": 0.15, "power": 0.40, "spark": 0.34}
signal drained
var failures := 0
var dispatch_us := 0


func _initialize() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		quit(1)
		return
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _deliver(fx: Combat, attack: String, reply: String, local_first: bool,
		peer := "", splats: Control = null, crowd := false) -> void:
	var panel: Control = EncounterView.new()
	root.add_child(panel)
	var hits := []
	var rows := []
	var names := ["Fern", "Wren"] if local_first else ["Wren", "Fern"]
	if crowd:
		names.insert(1, "Pip")
	for who: String in names:
		if attack.is_empty() and who == "Wren":
			continue
		var monster: String = {"Fern": "glimmer", "Wren": "mire", "Pip": "veil"}[who]
		var remote := who == "Wren" and not peer.is_empty()
		var x := 9 if who == "Fern" else (16 if remote else 12)
		if who == "Pip":
			x = 13
		var move := peer if remote else attack
		var response := "ward" if remote else reply
		if crowd and who != "Fern":
			response = "hurt"
		rows.append({"name": who, "x": x, "y": 8, "action": "duel", "monster_id": monster,
			"technique": move})
		for kind in ([reply] if attack.is_empty() else [move, response]):
			hits.append({"tick": 7, "monster_id": monster, "player": who, "kind": kind,
				"amount": 0 if kind == "ward" else 3, "absorbed": 5 if kind == "ward" else 0,
				"healed": 0, "final": false, "x": x, "y": 8})
	var packet := {"type": "state", "v": 1, "tick": 7, "players": rows, "you": "Fern",
		"nodes": [], "inventory": {}, "xp": {}, "impacts": hits}
	var parsed := Protocol.parse(JSON.stringify(packet))
	_check(parsed.ok, "parse confirmed impacts")
	var state := WorldState.new()
	state.apply(parsed.state)
	fx.observe_listener(state)
	var start := Time.get_ticks_usec()
	if panel.has_signal("impact"):
		if splats != null:
			panel.connect("impact", Callable(splats, "add_impact"))
		panel.connect("impact", fx.confirmed_impact)
		panel.call("consume_impacts", state)
		panel.call("consume_impacts", state)
	else:
		_check(not OS.get_cmdline_user_args().has("--require-encounter"), "Encounter required")
		for i in hits.size():
			var hit: Dictionary = hits[i]
			hit.merge({"index": i, "mine": hit.player == "Fern", "contact": CONTACT.get(hit.kind, 0.0)})
			fx.confirmed_impact(hit)
	dispatch_us = Time.get_ticks_usec() - start
	panel.free()


func _fresh() -> Combat:
	var fx := Combat.new()
	root.add_child(fx)
	fx.set_enabled(true, false)
	fx.prepare_contacts()
	return fx


func _close(fx: Combat) -> void:
	fx.set_enabled(false, false)
	_check(not fx.is_processing() and fx._pending.is_empty(), "mute clears preparation")
	for voice in fx._impacts:
		_check(not voice.playing, "mute clears voices")
	fx.free()


func _overlap(fps: int, attack: String, reply: String) -> void:
	var delay: float = CONTACT[attack]
	var dt := 1.0 / fps
	var worst := 0
	var prep := 0
	var misses := 0
	for before: int in [1, int(fps / 4.0), 70]:
		for local_first: bool in [true, false]:
			var fx := _fresh()
			for frame in before:
				fx._process(dt)
			_deliver(fx, attack, reply, local_first)
			_check(fx._pending.size() == 4, "two pairs once")
			for frame in ceili(delay * fps) + 1:
				var ready := fx._bank.values()
				var start := Time.get_ticks_usec()
				fx._process(dt)
				var cost := Time.get_ticks_usec() - start
				if not fx._pending.is_empty():
					prep = maxi(prep, cost)
					for voice in fx._impacts:
						_check(not voice.playing, "silent windup")
					continue
				worst = maxi(worst, cost)
				_check(absf((frame + 1) * dt - delay) <= dt + 0.00001, "contact timing")
				for voice in fx._impacts:
					_check(voice.playing, "four voices")
					misses += int(not ready.has(voice.stream))
				for i in 2:
					var near := fx._impacts[i]
					var far := fx._impacts[3 - i]
					_check(near.volume_db > far.volume_db + 5.0, "listener in front of observer")
					_check(near.stream != far.stream, "distinct articulations")
				break
			_check(fx._pending.is_empty(), "no deferred crowd")
			_close(fx)
	_check(misses == 0, "all four streams ready before dispatch at %d fps " % fps + attack + " " + reply)
	print("Cold overlap %d fps %s %s, %d/24 misses, prep max %d us, dispatch max %d us" % [fps, attack, reply, misses, prep, worst])


func _immediate(fps: int, reply: String) -> void:
	for frames: int in [0, int(fps / 4.0), int(fps / 2.0)]:
		var fx := _fresh()
		for frame in frames:
			fx._process(1.0 / fps)
		var ready := fx._bank.values()
		_deliver(fx, "", reply, true)
		var voice := fx._impacts[0]
		_check(voice.playing and fx._pending.is_empty(), "immediate " + reply)
		_check(frames == 0 or ready.has(voice.stream), "ready in one tick " + reply)
		print("Cold %s %d fps, %d frames, ready %s, %d us" % [reply, fps, frames, ready.has(voice.stream), dispatch_us])
		_close(fx)


# Main schedules each reply from HitSplats.delay_of. A quicker second
# attack can be held by an earlier, slower strike from a different duel.
func _mixed() -> void:
	var path := "res://scripts/combat/hit_splats.gd"
	if not ResourceLoader.exists(path):
		_check(not OS.get_cmdline_user_args().has("--require-splats"), "HitSplats required")
		return
	var splats: Control = load(path).new()
	root.add_child(splats)
	splats.set_process(false)
	if not splats.has_method("delay_of"):
		_check(not OS.get_cmdline_user_args().has("--require-splats"), "splash timing required")
		splats.free()
		return
	var cases := 0
	var played := 0
	for fps: int in [24, 60, 120]:
		var dt := 1.0 / fps
		for peer: String in ["power", "spark"]:
			for local_first: bool in [true, false]:
				for leave: bool in [false, true]:
					splats.call("clear")
					var fx := _fresh()
					var levels := []
					fx.combat_focus.connect(func(gain: float) -> void: levels.append(gain))
					_deliver(fx, "quick", "hurt", local_first, peer, splats)
					var live: Array = splats.get("_live")
					_check(live.size() == 4 and fx._pending.size() == 4, "both duels accepted once")
					for i in live.size():
						var wait: float = splats.call("delay_of", live[i].info)
						_check(is_equal_approx(wait, fx._pending[i].left), "shared reaction delay")
					levels.clear() # Exclude the two local windup focus signals.
					for frame in ceili(0.5 * fps):
						# Exercise the listener boundary at the next tick, before the slower pair lands.
						if leave and frame == int(fps / 4.0):
							fx.set_listener(Vector2i(8, 8))
						splats.call("_process", dt)
						var ready := fx._bank.values()
						fx._process(dt)
						for entry: Dictionary in live:
							var info: Dictionary = entry.info
							var slot := 1 if info.mine else 2
							if info.target == "player":
								slot = 0 if info.mine else 3
							var audible: bool = entry.age >= 0.0 and (info.mine or not leave)
							var voice := fx._impacts[slot]
							_check(voice.playing == audible, "mixed splash and listener frame")
							if audible:
								_check(ready.has(voice.stream), "precomputed mixed voice")
								var key: String = info.kind + str(fx._previous[info.kind])
								_check(voice.stream == fx._bank[key], "matched mixed sound")
						if fx._pending.is_empty():
							break
					_check(fx._pending.is_empty(), "mixed pair drained")
					_check(levels.size() == (2 if leave else 4), "no duck from departed observer")
					played += levels.size()
					cases += 1
					_close(fx)
				await process_frame
	splats.free()
	_check(cases == 24 and played == 72, "mixed contact coverage")
	print("Contact mixed %d cases, %d audible, 24 beyond earshot" % [cases, played])


# A region change can lower the frame rate partway through a windup.
# All traces leave at least three update frames before the first contact.
class MeteredCombat extends Combat:
	var blocks := 0

	func _advance_clip(clip: Render) -> bool:
		blocks += 1
		return super(clip)


func _variable_frames() -> void:
	var traces := [
		[120, 120, 120, 120, 120, 120, 120, 120, 120, 24],
		[24, 24, 120],
		[120, 120, 120, 120, 120, 120, 16, 60],
		[60, 60, 60, 60, 60, 24],
		[24],
		[120],
	]
	for crowd: bool in [false, true]:
		var misses := 0
		var local_misses := 0
		var max_blocks := 0
		var prep_us := 0
		var dispatch := 0
		var contacts := 0
		for attack: String in CONTACT:
			for rates: Array in traces:
				var fx := MeteredCombat.new()
				root.add_child(fx)
				fx.set_enabled(true, false)
				fx.prepare_contacts()
				_deliver(fx, attack, "ward", false, "", null, crowd)
				_check(fx._pending.size() == (6 if crowd else 4), "all accepted before contact")
				var elapsed := 0.0
				for frame in 60:
					var dt := 1.0 / float(rates[mini(frame, rates.size() - 1)])
					var ready := fx._bank.values()
					fx.blocks = 0
					var start := Time.get_ticks_usec()
					fx._process(dt)
					var cost := Time.get_ticks_usec() - start
					max_blocks = maxi(max_blocks, fx.blocks)
					elapsed += dt
					if not fx._pending.is_empty():
						prep_us = maxi(prep_us, cost)
						continue
					dispatch = maxi(dispatch, cost)
					_check(absf(elapsed - CONTACT[attack]) <= dt + 0.00001, "no late dispatch")
					for i in Combat.VOICES:
						var voice := fx._impacts[i]
						_check(voice.playing, "local pair and two nearby voices")
						if not ready.has(voice.stream):
							misses += 1
							local_misses += int(i < 2)
						contacts += 1
					break
				_close(fx)
			await process_frame
		print("Contact variable crowd %s, %d streams, %d misses (%d local), %d blocks, prep %d us, dispatch %d us" %
			[crowd, contacts, misses, local_misses, max_blocks, prep_us, dispatch])
		_check(contacts == 72 and max_blocks <= 16, "bounded preparation under changing frame rate")
		_check(misses == 0, "no synchronous synthesis on variable contact")


func _run() -> void:
	await _variable_frames()
	await _mixed()
	for kind: String in Combat.LENGTH:
		var clip := Combat._renderer(kind, 0)
		var count := 1
		while clip.advance(640 if clip.sampling() else 2048) == null:
			count += 1
		_check(count == Combat.BLOCKS[kind], "preparation budget " + kind)
	for fps: int in [24, 60, 120]:
		for response: String in ["hurt", "ward"]:
			_immediate(fps, response)
			for attack: String in CONTACT:
				_overlap(fps, attack, response)
				await process_frame
	var deadline := Time.get_ticks_msec() + 200
	var finish := func() -> void:
		if Time.get_ticks_msec() >= deadline:
			drained.emit()
	process_frame.connect(finish)
	await drained
	process_frame.disconnect(finish)
	print("Contact overlap failures ", failures)
	quit(1 if failures else 0)
