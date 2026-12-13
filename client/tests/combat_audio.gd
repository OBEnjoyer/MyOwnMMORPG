extends SceneTree
## Standalone, silent. Run with --headless --audio-driver Dummy --path client
## --script res://tests/combat_audio.gd after importing the project.

const Effects := preload("res://scripts/audio/combat_sfx.gd")
signal impact_cue(kind: String, amount: int, local_target: bool)
var failures := 0


func _initialize() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		push_error("Combat audio tests require Dummy audio.")
		quit(1)
		return
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _measure() -> void:
	var hashes := {}
	var total_bytes := 0
	var highest_peak := 0.0
	var started := Time.get_ticks_usec()
	for kind: String in ["quick", "power", "ward", "spark", "hurt"]:
		var peak := 0.0
		var quiet := 1.0
		var loud := 0.0
		var frames := 0
		for take in Effects.TAKES:
			var wav := Effects.synthesize(kind, take)
			_check(wav.mix_rate == 22050 and not wav.stereo and wav.format == AudioStreamWAV.FORMAT_16_BITS, kind + " format")
			var pcm := wav.data
			_check(pcm == Effects.synthesize(kind, take).data, kind + " stable PCM")
			_check(not hashes.has(hash(pcm)), kind + " unique take")
			hashes[hash(pcm)] = true
			total_bytes += pcm.size()
			frames = pcm.size() / 2
			_check(frames >= 2205 and frames <= 8820, kind + " duration")
			_check(pcm.decode_s16(0) == 0 and pcm.decode_s16(pcm.size() - 2) == 0, kind + " edges")
			var energy := 0.0
			var crossings := 0
			var previous := 0.0
			for i in frames:
				var x := pcm.decode_s16(i * 2) / 32768.0
				peak = maxf(peak, absf(x))
				energy += x * x
				if i >= 2205 and x > 0.0 and previous <= 0.0:
					crossings += 1
				previous = x
			var rms := sqrt(energy / frames)
			quiet = minf(quiet, rms)
			loud = maxf(loud, rms)
			# After 100 ms, the spell must ring higher than the guard.
			var frequency := crossings * 22050.0 / (frames - 2205)
			if kind == "ward":
				_check(frequency < 500.0, "ward settles low")
			if kind == "spark":
				_check(frequency > 900.0, "spark rings high")
		_check(peak <= 0.891 and quiet > 0.04 and loud < 0.3, kind + " level")
		highest_peak = maxf(highest_peak, peak)
		print("%s %d frames, peak %.2f dBFS, RMS %.2f to %.2f dBFS" % [
			kind, frames, linear_to_db(peak), linear_to_db(quiet), linear_to_db(loud)])
	var bound := highest_peak * Effects.VOICES * db_to_linear(-15.0)
	_check(bound < 0.64, "coincident peak bound")
	print("%d takes, %d bytes, peak bound %.3f (%.2f dBFS), measurement %d ms" % [
		hashes.size(), total_bytes, bound, linear_to_db(bound), (Time.get_ticks_usec() - started) / 1000])


func _active(fx: Effects) -> int:
	var count := 0
	for voice in fx._impacts:
		if voice.playing:
			count += 1
			_check(voice.max_polyphony == 1 and voice.volume_db <= -15.0, "voice limit and gain")
	return count


# Observe only this isolated Dummy mixer. No microphone or system output.
func _check_mix(fx: Effects) -> void:
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 2.0
	var slot := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0, capture)
	impact_cue.emit("quick", 12, false)
	impact_cue.emit("power", 12, false)
	impact_cue.emit("spark", 12, false)
	impact_cue.emit("hurt", 12, true)
	_check(_active(fx) == 4, "four concurrent impacts")
	await create_timer(0.6).timeout
	var frames := capture.get_buffer(capture.get_frames_available())
	var peak := 0.0
	for frame in frames:
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
	_check(peak > 0.02 and peak < 0.64, "audible PCM with headroom")
	_check(capture.get_discarded_frames() == 0, "capture kept all frames")
	print("Dummy mix: %d stereo frames, four-impact peak %.2f dBFS" % [frames.size(), linear_to_db(peak)])
	fx.set_enabled(false, false)
	capture.clear_buffer()
	impact_cue.emit("ward", 0, true)
	await create_timer(0.15).timeout
	frames = capture.get_buffer(capture.get_frames_available())
	_check(not frames.is_empty() and frames.count(Vector2.ZERO) == frames.size(), "muted mix silent")
	AudioServer.remove_bus_effect(0, slot)
	fx.set_enabled(true, false)


func _run() -> void:
	_measure()
	var fx := Effects.new()
	var sfx: Sfx = fx
	root.add_child(sfx)
	impact_cue.connect(fx.impact_cue)
	var nodes := sfx.get_child_count()
	impact_cue.emit("other", 1, false)
	impact_cue.emit("quick", 0, false)
	impact_cue.emit("hurt", -1, true)
	impact_cue.emit("ward", 3, true)
	_check(_active(fx) == 0 and fx._bank.is_empty(), "malformed events silent")
	impact_cue.emit("ward", 0, true)
	_check(_active(fx) == 1, "zero damage guard")
	await create_timer(0.55).timeout
	_check(_active(fx) == 0, "natural release")
	for i in 128:
		impact_cue.emit("spark", 6, false)
	_check(_active(fx) == 3, "reserve local voice")
	impact_cue.emit("hurt", 2, true)
	_check(_active(fx) == 4 and fx._previous.has("hurt"), "local hurt on crowded tick")
	for i in 128:
		impact_cue.emit("power", 12, true)
	_check(_active(fx) == 4 and sfx.get_child_count() == nodes, "bounded burst")
	sfx.set_enabled(false, false)
	impact_cue.emit("quick", 2, false)
	_check(_active(fx) == 0 and not fx._previous.has("quick"), "shared mute stops and prevents")
	sfx.set_enabled(true, false)
	await _check_mix(fx)
	for kind: String in Effects.LENGTH:
		var previous: AudioStream
		var gain := -100.0
		for i in 12:
			impact_cue.emit(kind, 0 if kind == "ward" else 1 + i, false)
			var voice := fx._impacts[1]
			_check(voice.playing and voice.stream != previous, kind + " varied")
			_check(voice.volume_db >= gain, kind + " damage gain")
			previous = voice.stream
			gain = voice.volume_db
			_check(sfx.stop_all(), "quit sees combat alone")
	_check(fx._bank.size() <= 20, "bounded cache")
	sfx.play("coin")
	impact_cue.emit("power", 999999, false)
	impact_cue.emit("hurt", 12, true)
	_check(_active(fx) == 2 and sfx.played.has("coin"), "ordinary effects coexist")
	_check(sfx.stop_all() and _active(fx) == 0 and not sfx.stop_all(), "stop releases both pools once")
	await create_timer(0.15, true, false, true).timeout
	sfx.free()
	await process_frame
	_check(impact_cue.get_connections().is_empty(), "receiver released")
	print("Combat audio: 256 burst requests, four voices, mute and shutdown, %d failures" % failures)
	quit(1 if failures else 0)
