extends SceneTree
## Silent checks for the crossing. Use --headless --audio-driver Dummy.

const River := preload("res://scripts/audio/river_soundscape.gd")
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


func _advance(r: River, seconds: float) -> void:
	for i in roundi(seconds * 20):
		r._process(1.0 / 20.0)


func _active(r: River) -> int:
	var count := 0
	for voice in r._voices:
		if voice.playing:
			count += 1
	return count


func _prepare(r: River) -> void:
	var costs: Array[int] = []
	var ready := {}
	while r._bank.streams.size() < River.Bank.LENGTH.size() and costs.size() < 2000:
		var start := Time.get_ticks_usec()
		r._process(1.0 / 60.0)
		costs.append(Time.get_ticks_usec() - start)
		for id: String in r._bank.streams:
			if not ready.has(id):
				ready[id] = costs.size()
				if id == "water":
					_check(r._voices[0].playing and r._voices[0].volume_linear < 0.001, "quiet loop onset")
	print("First ready frame: ", ready)
	costs.sort()
	print("Bank build frames %d, p95 %d us, max %d us" % [
		costs.size(), costs[int(costs.size() * 0.95)], costs.back()])
	_check(costs.size() < 2000 and costs[int(costs.size() * 0.95)] < 2500, "bounded build cost")
	var size := 0
	for id: String in r._bank.streams:
		var wav: AudioStreamWAV = r._bank.streams[id]
		var pcm := wav.data
		size += pcm.size()
		var peak := 0
		for i in pcm.size() / 2:
			peak = maxi(peak, absi(pcm.decode_s16(2 * i)))
		_check(peak > 1000 and peak < 31000, "PCM range " + id)
		if id in River.Bank.LOOPS:
			_check(wav.loop_end == pcm.size() / 2 and wav.loop_mode == AudioStreamWAV.LOOP_FORWARD, "loop " + id)
		else:
			_check(pcm.decode_s16(0) == 0 and pcm.decode_s16(pcm.size() - 2) == 0, "taper " + id)
	print("PCM %d bytes in %d streams" % [size, r._bank.streams.size()])
	_check(size <= 900000, "PCM budget")


func _walk(r: River) -> void:
	var costs: Array[int] = []
	var maximum := 0
	var climates := ["clear", "rain", "cloudy", "mist"]
	for i in 3600:
		if i % 45 == 0:
			await process_frame
		var start := Time.get_ticks_usec()
		r.set_listener(Vector2(15.0 + 7.0 * sin(i / 90.0), 8), 360.0 + i / 60.0, climates[(i / 600) % 4])
		r._process(1.0 / 60.0)
		costs.append(Time.get_ticks_usec() - start)
		maximum = maxi(maximum, _active(r))
	costs.sort()
	print("3600 updates p50/p95/p99/max %d/%d/%d/%d us, active high %d" % [
		costs[1800], costs[3420], costs[3564], costs.back(), maximum])
	_check(costs[3420] < 250, "steady p95 under 250 us")
	_check(maximum <= 5 and r.get_child_count() == 5, "bounded players")
	for voice in r._voices:
		_check(voice.max_polyphony == 1, "no overlapping playbacks on a player")


func _crossings(r: River) -> void:
	var first := r._bank.streams.water as AudioStreamWAV
	for i in 24:
		r.set_listener(Grid.SOUTH_BRIDGE if i % 2 else Grid.BRIDGE, 720, "rain")
		_advance(r, 1.5)
		_check(r._voices[0].playing and r._voices[0].stream == first, "reuse crossing loop")
		r.set_listener(Grid.HOLLOW_GATE + Vector2i.RIGHT, 720, "rain")
		_advance(r, 1.5)
		_check(_active(r) == 0, "no exterior tail in Hollow")
		r.set_listener(Grid.HOLLOW_GATE, 720, "rain")
		_advance(r, 1.5)
		_check(r._voices[1].playing and not r._voices[0].playing, "rain at gate")
		if i % 3 == 0:
			r.stop_all()
			r.impact_cue("hurt", 2, true)
			_check(_active(r) == 0 and r._hold == 0.0, "disconnected")
		await process_frame
	_check(r._bank.streams.size() == 8 and r.get_child_count() == 5, "fixed bank after 24 return trips")


func _run() -> void:
	var r := River.new()
	root.add_child(r)
	r.set_listener(Grid.BRIDGE, 360, "clear")
	_advance(r, 1.0)
	_check(_active(r) == 0 and r._bank.streams.is_empty(), "silent until enabled")
	r.set_enabled(true)
	r.set_music_enabled(true)
	r.set_process(false)
	_prepare(r)
	_advance(r, 4.5)
	_check(r._voices[River.MUSIC].playing, "dawn phrase")
	r.set_music_enabled(false)
	_check(not r._voices[River.MUSIC].playing and r._voices[0].playing, "music separately gated")
	r.set_listener(Grid.BRIDGE, 720, "clear")
	_advance(r, 22)
	var near := r._voices[0].volume_linear
	_check(r._day > 0.98 and r._deck > 0.99, "noon near deck")
	r.set_listener(Vector2(10, 8), 0, "mist")
	_advance(r, 22)
	_check(r._day < 0.02 and r._mist > 0.98 and r._deck < 0.001, "midnight mist off deck")
	_check(r._voices[0].volume_linear < near * 0.4, "water falls with distance")
	_check(r._voices[0].pitch_scale < 0.84, "mist darkens current")
	r.set_listener(Grid.SOUTH_BRIDGE, 720, "rain")
	_advance(r, 24)
	_check(r._rain > 0.99 and r._wet > 0.99 and r._deck > 0.99 and r._landing < 0.01, "wet Lowmere")
	r.set_listener(Grid.BRIDGE, 720, "clear")
	_advance(r, 10)
	_check(r._rain < 0.1 and r._wet > 0.7, "damp after rain")
	r._rng.seed = 37
	var drops := 0
	for i in 16:
		r._voices[River.DETAIL].stop()
		r._detail_wait = 0.0
		r._process(1.0 / 60.0)
		if r._detail == "drop":
			drops += 1
			_check(r._voices[River.DETAIL].pitch_scale < 0.91, "damped pitch")
	_check(drops > 0 and drops < 16, "damp deck variety")
	_advance(r, 40)
	_check(r._wet < 0.01, "dries")
	r._voices[River.DETAIL].stop()
	r._detail_wait = 0.0
	r._process(1.0 / 60.0)
	_check(r._detail != "drop", "no drops on dry boards")
	r.set_listener(Grid.HOLLOW_GATE, 720, "rain")
	_advance(r, 18)
	_check(not r._voices[0].playing and r._voices[1].playing, "outside Hollow in rain")
	r.set_listener(Grid.HOLLOW_GATE + Vector2i.RIGHT, 720, "rain")
	_advance(r, 2)
	_check(_active(r) == 0, "Hollow quiet")
	r.set_listener(Grid.HOLLOW_GATE, 720, "rain")
	_advance(r, 2)
	_check(r._voices[1].playing, "rain returns at mouth")
	var before := r._voices[1].volume_linear
	r.impact_cue("hurt", 0, true)
	_check(r._duck == 1.0, "zero hurt ignored")
	for i in 120:
		r.impact_cue("ward", 0, true)
	_check(absf(r._voices[1].volume_linear - before * River.DUCK) < 0.00005, "guard ducks once")
	_advance(r, 0.3)
	_check(r._duck == River.DUCK, "hold")
	_advance(r, 0.85)
	_check(r._duck == 1.0, "release")
	r.set_enabled(false)
	_check(_active(r) == 0 and not r.is_processing(), "mute")
	r.set_enabled(true)
	r.set_process(false)
	await _walk(r)
	await _crossings(r)
	r.set_listener(Grid.BRIDGE, 400, "rain")
	_advance(r, 1)
	var stop_time := Time.get_ticks_msec()
	_check(r.stop_all() and not r.stop_all(), "quit drain requested once")
	_advance(r, 2)
	_check(_active(r) == 0, "stopped until next listener")
	await create_timer(0.15, true, false, true).timeout
	r.free()
	await process_frame
	print("Stop, 150 ms drain and free: %d ms" % (Time.get_ticks_msec() - stop_time))
	print("River audio: %d failures" % failures)
	quit(1 if failures else 0)
