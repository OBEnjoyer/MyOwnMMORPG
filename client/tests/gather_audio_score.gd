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
func _tails(score: Score, dt: float) -> void:
	var notes := 0
	for region: String in Score.AIRS:
		for weather: String in Atmosphere.WEATHERS:
			score.stop_all()
			score.set_scene(region, 720, weather)
			score.set_process(false)
			score._answer = false
			for beat in 16:
				score._wait = 0.0
				score._process(dt)
				for part in score._parts:
					if part.playing:
						var length := part.stream.get_length() / part.pitch_scale
						_check(length + 0.03 < score._wait, "%s %s beat %d tail lacks 30 ms before next beat" % [region, weather, beat])
						part.stop()
						notes += 1
			await process_frame
	_check(notes == 462, "both openings and every transposed tail were exercised")
	print("Score checked %d pitched note tails, %.1f ms frame" % [notes, dt * 1000.0])


# Throttle the main thread only in simulation. The mixer still has its
# usual two voices and cannot play through a backlog of missed beats.
func _slow_start() -> void:
	var cold := Score.new()
	root.add_child(cold)
	cold.set_music_enabled(true)
	cold.set_scene("bellwater", 720, "rain")
	cold.set_process(false)
	var frames := 0
	for i in 100:
		cold._process(1.0 / 12.0)
		frames += 1
		if cold._beat == 1:
			break
	var gap := cold._wait
	_check(cold._beat == 1 and cold._parts[0].playing, "late preparation produces an opening")
	_check(gap > 1.5, "preparation cannot consume the next beat")
	for i in 4:
		cold._process(0.25)
	_check(cold._beat == 1, "no catch-up after cold start")
	print("Score cold start %d slow frames, first gap %.3f s, beat after 1 s %d" % [frames, gap, cold._beat])
	cold.stop_all()
	cold.free()


func _sky(score: Score, region: String, weather: String, minute: int) -> void:
	var tile: Vector2i = {"bellwater": Vector2i(15, 8), "lowmere": Vector2i(15, 23),
		"bracken": Vector2i(23, 8), "larkcross": Vector2i(34, 8)}[region]
	if region == "larkcross" and Grid.region_of(tile) != region:
		# The standalone legacy checkout predates the town.
		score.set_scene(region, minute, weather)
		score.set_process(false)
		return
	var packet := {"type": "state", "v": 1, "tick": 8, "you": "Fern",
		"players": [{"name": "Fern", "x": tile.x, "y": tile.y, "action": "idle"}],
		"world": {"minute": minute, "weather": weather}, "nodes": [], "inventory": {}, "xp": {}}
	var parsed := Protocol.parse(JSON.stringify(packet))
	_check(parsed.ok, "weather packet parses")
	var state := WorldState.new()
	state.apply(parsed.state)
	var me := state.local_player()
	score.set_scene(Grid.region_of(Vector2i(me.x, me.y)), state.world.minute, state.world.weather)
	score.set_process(false)


func _clearing(score: Score) -> void:
	var bank := score._samples.duplicate()
	var openings := {}
	var notes := 0
	for region: String in ["bellwater", "lowmere"]:
		for sky: String in ["mist", "cloudy"]:
			for minute: int in [720, 0]:
				score.stop_all()
				_sky(score, region, "rain", minute)
				score._wait = 0.0
				score._answer = false
				score._process(1.0 / 24.0)
				var first := score._parts[0]
				var stream := first.stream
				var wait := score._wait
				for repeat in 3:
					_sky(score, region, sky, minute)
				_check(score._beat == 1 and score._wait == wait and first.playing and first.stream == stream,
					"changing forecast preserves the current note")
				for i in 7:
					for part in score._parts:
						part.stop()
					score._wait = 0.0
					score._process(1.0 / 24.0)
				_check(score._opening == Score.Opening.WAITING and score._wait >= 52.0, "respect phrase rest")
				score._wait = 0.5
				score.combat_focus(1.0)
				_check(score._wait >= 2.0 and score._beat == 0, "local combat postpones opening")
				var phrase := []
				for beat in 4:
					for part in score._parts:
						part.stop()
					_sky(score, region, sky, minute)
					score._wait = 0.0
					score._process(1.0 / 24.0)
					var low := sky == "mist" and beat % 2 == 1
					var player := score._parts[int(low)]
					_check(player.playing and not score._parts[1 - int(low)].playing, "one answering part")
					var instrument := bank.find(player.stream)
					var expected := 0 if low else (2 if beat % 2 == 0 and minute == 720 else 1)
					_check(instrument == expected, "glass by day, reed by night, string in mist")
					var pitch := roundi(Score.ROOT[instrument] + 12.0 * log(player.pitch_scale) / log(2.0))
					phrase.append([pitch, instrument])
					_check(player.stream.get_length() / player.pitch_scale + 0.03 < score._wait, "answer tail clears")
					notes += 1
				openings[hash(phrase)] = true
				_sky(score, region, sky, minute)
				_check(score._opening == Score.Opening.IDLE and score._beat == 4, "opening spent once")
				await process_frame
	_check(openings.size() == 8 and score._samples == bank and score.get_child_count() == 2, "shared bank and voices")
	score.stop_all()
	score.set_scene("bellwater", 720, "rain")
	score.set_scene("lowmere", 720, "mist")
	_check(score._opening == Score.Opening.IDLE, "no borrowed opening across a boundary")
	score.set_scene("lowmere", 720, "rain")
	score.set_scene("lowmere", 720, "cloudy")
	score.set_music_enabled(false)
	score.set_music_enabled(true)
	_check(score._opening == Score.Opening.IDLE, "mute discards the opening")
	score.set_scene("lowmere", 720, "rain")
	score.stop_all()
	score.set_scene("lowmere", 720, "cloudy")
	_check(score._opening == Score.Opening.IDLE, "no old forecast on rejoin")
	print("Score after rain %d variants, %d notes, same three instruments" % [openings.size(), notes])


func _mist_lifts(score: Score) -> void:
	var bank := score._samples.duplicate()
	var town := Grid.region_of(Vector2i(34, 8)) == "larkcross"
	_check(town or not OS.get_cmdline_user_args().has("--require-town"), "Larkcross map required")
	var openings := {}
	for region: String in ["bracken", "larkcross"]:
		for minute: int in [720, 0]:
			score.stop_all()
			score._answer = minute == 0
			_sky(score, region, "clear", minute)
			_check(score._opening == Score.Opening.IDLE, "no opening on clear arrival")
			_sky(score, region, "mist", minute)
			_sky(score, region, "clear", minute)
			_check(score._opening == Score.Opening.WAITING and score._wait == 3.0, "mist lifts during rest")
			score._wait = 0.1
			score.combat_focus(1.0)
			_check(score._wait >= 2.0, "combat holds the opening")
			var phrase := []
			for i in 4:
				_sky(score, region, "clear", minute)
				score._wait = 0.0
				score._process(1.0 / 24.0)
				var count := 0
				for voice in score._parts:
					if not voice.playing:
						continue
					count += 1
					var instrument := bank.find(voice.stream)
					var pitch := roundi(Score.ROOT[instrument] + 12.0 * log(voice.pitch_scale) / log(2.0))
					phrase.append([instrument, pitch])
					_check(voice.stream.get_length() / voice.pitch_scale + 0.03 < score._wait, "mist tail clears")
					voice.stop()
				_check(count == (0 if i == 2 else 1), "one voice with a full third-beat rest")
			if region == "bracken":
				var root_pitch := 62 if minute == 720 else 57
				_check(phrase == [[1, root_pitch], [1, root_pitch + 7], [0, 55]], "reed fifth behind stone")
			else:
				_check(phrase == [[2, 84 if minute == 720 else 79], [0, 55], [1, 64]], "bell, string and reed")
			openings[hash(phrase)] = true
			_sky(score, region, "clear", minute)
			_check(score._opening == Score.Opening.IDLE and score._beat == 4, "clear does not rearm")
			await process_frame
	_check(openings.size() == 4 and score._samples == bank and score.get_child_count() == 2, "four openings reuse bank")
	for cancel in ["mute", "leave", "disconnect", "cloudy"]:
		score.stop_all()
		_sky(score, "bracken", "mist", 720)
		_sky(score, "bracken", "clear", 720)
		match cancel:
			"mute":
				score.set_music_enabled(false)
				score.set_music_enabled(true)
			"leave": _sky(score, "larkcross", "clear", 720)
			"disconnect": score.stop_all()
			"cloudy": _sky(score, "bracken", "cloudy", 720)
		_sky(score, "bracken", "clear", 720)
		_check(score._opening == Score.Opening.IDLE, "no deferred opening after " + cancel)
	print("Score mist lifts %d openings, four cancellations, town map %s" % [openings.size(), town])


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
	_slow_start()
	await _tails(score, 1.0 / 24.0)
	await _tails(score, 0.25)
	await _clearing(score)
	await _mist_lifts(score)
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
