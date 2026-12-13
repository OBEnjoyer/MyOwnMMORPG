extends SceneTree
## In-memory mixer measurements. Input snapshots are covered by gather_audio.
const Gather := preload("res://scripts/audio/gather_sfx.gd")
const River := preload("res://scripts/audio/river_soundscape.gd")
const Score := preload("res://scripts/audio/gather_score.gd")
const Combat := preload("res://scripts/audio/combat_sfx.gd")
var capture := AudioEffectCapture.new()
var failures := 0


func _initialize() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		quit(1)
		return
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failures += 1


func _measure(label: String, duration: float) -> float:
	await create_timer(duration).timeout
	var samples := capture.get_buffer(capture.get_frames_available())
	var peak := 0.0
	var energy := 0.0
	for frame in samples:
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
		energy += frame.length_squared() * 0.5
	_check(samples.size() > 0 and capture.get_discarded_frames() == 0, "complete capture")
	if peak > 0:
		print("%s peak %.2f RMS %.2f dBFS" % [
			label, linear_to_db(peak), linear_to_db(sqrt(energy / samples.size()))])
	return peak


func _run() -> void:
	var work := Gather.new()
	var river := River.new()
	var combat := Combat.new()
	var score := Score.new()
	root.add_child(score)
	root.add_child(work)
	root.add_child(river)
	root.add_child(combat)
	work.set_enabled(true)
	work._rng.seed = 274
	river._rng.seed = 391
	combat._rng.seed = 716
	var slot := AudioServer.get_bus_effect_count(0)
	capture.buffer_length = 1.5
	AudioServer.add_bus_effect(0, capture)
	capture.clear_buffer()
	work._item = "tin"
	work._play(work._work, "stone", -23.0)
	var strike := await _measure("tin contact", 0.4)
	work._item = "fish"
	capture.clear_buffer()
	work._play(work._result, "catch", -22.0)
	var result := await _measure("catch", 0.52)
	_check(strike > 0.025 and strike < 0.07 and result > 0.03 and result < 0.08, "gather levels")

	river.set_enabled(true)
	river.set_music_enabled(true)
	river.set_listener(Grid.BRIDGE, 360, "rain")
	for i in 1600:
		river._process(1.0 / 60.0)
		if river._voices[River.MUSIC].playing:
			break
	await create_timer(0.3).timeout
	capture.clear_buffer()
	var ambient := await _measure("wet landing", 0.35)
	_check(ambient > 0.003 and ambient < 0.13, "weather and score")
	capture.clear_buffer()
	work._play(work._work, "cast", -24.0)
	var casting := await _measure("cast over river", 0.52)
	_check(casting > 0.02 and casting < 0.23, "cast headroom")

	# Intentionally denser than gameplay. Stack both work voices, four
	# simultaneous impacts, three outdoor loops, one detail and music.
	river._voices[River.DETAIL].stop()
	river._detail_wait = 0.0
	river._process(1.0 / 60.0)
	capture.clear_buffer()
	work._play(work._result, "catch", -22.0)
	work._play(work._work, "wood", -23.0)
	for kind: String in ["power", "quick", "spark", "hurt"]:
		river.impact_cue(kind, 12, kind == "hurt")
		combat.impact_cue(kind, 12, kind == "hurt")
	var active := 0
	for voice in river._voices + combat._impacts + [work._work, work._result]:
		if voice.playing:
			active += 1
	_check(active == 11, "exact voice ceiling")
	var mix := await _measure("eleven voices", 0.55)
	_check(mix > strike and mix < 0.95, "mix headroom")
	# Replace the optional river melody with the biome score. A second
	# music path must not leave its phrase playing over the new one.
	river.set_music_enabled(false)
	score.set_music_enabled(true)
	score.set_scene("bellwater", 360.0, "rain")
	for i in 100:
		score._process(1.0 / 60.0)
	score._wait = 0.0
	score._process(1.0 / 60.0)
	river._voices[River.DETAIL].stop()
	river._detail_wait = 0.0
	river._process(1.0 / 60.0)
	_check(not river._voices[River.MUSIC].playing, "single music path")
	capture.clear_buffer()
	work._play(work._result, "chips", -22.0)
	work._play(work._work, "stone", -23.0)
	for kind: String in ["power", "quick", "spark", "hurt"]:
		river.impact_cue(kind, 12, kind == "hurt")
		score.impact_cue(kind, 12, kind == "hurt")
		combat.impact_cue(kind, 12, kind == "hurt")
	active = 0
	for voice in river._voices + combat._impacts + score._parts + [work._work, work._result]:
		if voice.playing:
			active += 1
	_check(active == 12, "twelve active with separate score")
	var with_score := await _measure("two-part score and ten other voices", 0.55)
	_check(with_score > strike and with_score < 0.95, "score headroom")
	score.set_music_enabled(false)
	work.set_enabled(false)
	combat.set_enabled(false, false)
	river.set_enabled(false)
	await create_timer(0.15).timeout
	capture.clear_buffer()
	work._play(work._result, "catch", -22.0)
	_check(await _measure("muted", 0.16) == 0.0, "mute")
	AudioServer.remove_bus_effect(0, slot)
	score.free()
	work.free()
	combat.free()
	river.free()
	await process_frame
	print("Gather mix: %d failures" % failures)
	quit(1 if failures else 0)
