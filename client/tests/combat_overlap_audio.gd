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


func _deliver(fx: Combat, attack: String, reply: String, local_first: bool) -> void:
	var panel: Control = EncounterView.new()
	root.add_child(panel)
	var hits := []
	var rows := []
	for who in (["Fern", "Wren"] if local_first else ["Wren", "Fern"]):
		if attack.is_empty() and who == "Wren":
			continue
		var monster := "glimmer" if who == "Fern" else "mire"
		var x := 9 if who == "Fern" else 12
		rows.append({"name": who, "x": x, "y": 8, "action": "duel", "monster_id": monster,
			"technique": attack})
		for kind in ([reply] if attack.is_empty() else [attack, reply]):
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


func _run() -> void:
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
