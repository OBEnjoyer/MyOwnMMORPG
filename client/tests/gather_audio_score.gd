extends SceneTree
## Offline checks for original biome melodies, weather and the Music gate.
const Score := preload("res://scripts/audio/gather_score.gd")
const Gather := preload("res://scripts/audio/gather_sfx.gd")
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


func _render(score: Score) -> void:
	var timings: Array[int] = []
	for frame in 100:
		var start := Time.get_ticks_usec()
		score._process(1.0 / 60.0)
		timings.append(Time.get_ticks_usec() - start)
		if score._samples.size() == 3:
			break
	var bytes := 0
	var hashes := {}
	for wav in score._samples:
		var pcm := wav.data
		bytes += pcm.size()
		hashes[hash(pcm)] = true
		var peak := 0
		for i in pcm.size() / 2:
			peak = maxi(peak, absi(pcm.decode_s16(i * 2)))
		_check(peak > 10000 and peak < 30000, "instrument peak")
		_check(pcm.decode_s16(0) == 0 and pcm.decode_s16(pcm.size() - 2) == 0, "instrument taper")
		_check(wav.loop_mode == AudioStreamWAV.LOOP_DISABLED, "no infinite score")
	_check(hashes.size() == 3 and bytes <= Score.BUDGET and score._pcm.is_empty(), "three shared instruments")
	timings.sort()
	print("Score PCM %d/%d bytes, build %d calls, p95 %d us" % [
		bytes, Score.BUDGET, timings.size(), timings[int(timings.size() * 0.95)]])


func _arrangements(score: Score) -> void:
	var bank := score._samples.duplicate()
	var melodies := {}
	for region: String in Score.AIRS:
		var climates := {}
		for weather: String in Atmosphere.WEATHERS:
			score.stop_all()
			score.set_scene(region, 720, weather)
			score.set_process(false)
			score._answer = false
			var phrase := []
			var high := []
			for beat in 8:
				score._wait = 0.0
				score._process(1.0 / 60.0)
				var lead := score._parts[0]
				phrase.append([bank.find(lead.stream) if lead.playing else -1,
					lead.pitch_scale if lead.playing else 0.0, score._wait])
				if lead.playing:
					high.append(score._level.x)
				for part in score._parts:
					part.stop() # Advance past its natural end in this compressed score check.
			_check(score._wait >= 52 and score._answer, "long phrase rest")
			_check(high.size() > 1, "audible phrase " + region)
			if region == "hollow" and weather == "clear":
				_check(high.size() == 6 and high[0] > high[1] and high[1] > high[2], "three diminishing echoes")
			if weather == "clear":
				melodies[hash(phrase)] = true
			climates[hash(phrase)] = true
			await process_frame
		_check(climates.size() == 4, "weather arrangement " + region)
	_check(melodies.size() == 6 and score._samples == bank and score.get_child_count() == 2, "six airs reuse bank")
	print("Score arrangements: %d regions, %d climates each, two players" % [melodies.size(), Atmosphere.WEATHERS.size()])


# A compressed phrase test that stops each note can hide a skipped beat.
# Check playback length after transposition, including the alternate opening.
func _tails(score: Score) -> void:
	var notes := 0
	for region: String in Score.AIRS:
		for weather: String in Atmosphere.WEATHERS:
			score.stop_all()
			score.set_scene(region, 720, weather)
			score.set_process(false)
			score._answer = false
			for beat in 16:
				score._wait = 0.0
				score._process(1.0 / 24.0)
				for part in score._parts:
					if part.playing:
						var length := part.stream.get_length() / part.pitch_scale
						_check(length + 0.03 < score._wait, "%s %s beat %d tail lacks 30 ms before next beat" % [region, weather, beat])
						part.stop()
						notes += 1
			await process_frame
	print("Score checked %d pitched note tails at 24 fps" % notes)


func _run() -> void:
	var score := Score.new()
	var work := Gather.new()
	root.add_child(score)
	root.add_child(work)
	score.set_scene("bellwater", 720, "clear")
	score._process(0.1)
	_check(not score.is_processing() and score._samples.is_empty(), "music defaults off")
	score.set_music_enabled(true)
	score.set_process(false)
	_render(score)
	await _arrangements(score)
	await _tails(score)
	score.stop_all()
	score.set_scene("lowmere", 720, "clear")
	score.set_process(false)
	score._answer = false
	score._wait = 0.0
	score._process(0.02)
	var part := score._parts[0]
	_check(part.playing, "reed begins")
	var prior := part.volume_linear
	score.impact_cue("hurt", 2, true)
	_check(part.volume_linear < prior * 0.4, "combat ducks music")
	for i in 195:
		score.set_scene("lowmere", 0, "mist")
		score._process(1.0 / 60.0)
	_check(score._color < 0.5 and score._duck == 1.0, "mist at night and duck release")
	work.set_enabled(true)
	work._play(work._work, "wood", -23.0)
	score.set_music_enabled(false)
	_check(not part.playing and not score._parts[1].playing and work._work.playing, "Music mute keeps Sound")
	score.set_music_enabled(true)
	score.set_scene("starwell", 720, "clear")
	score._wait = 0.0
	score._process(0.02)
	work.set_enabled(false)
	_check(part.playing and not work._work.playing, "Sound mute keeps Music")
	score.set_scene("unknown", 0, "rain")
	_check(not part.playing and not score.is_processing(), "outside known regions")
	score.set_scene("larkcross", 720, "rain")
	for i in 30:
		score.set_scene("larkcross" if i % 2 else "bracken", 720, "rain")
		score._process(0.2)
	_check(not part.playing, "no retriggers at boundary")
	score._wait = 0.0
	score._process(0.02)
	_check(score.stop_all() and not score.stop_all(), "drain active players once")
	await create_timer(0.15).timeout
	work.free()
	score.free()
	await process_frame
	print("Score: %d failures" % failures)
	quit(1 if failures else 0)
