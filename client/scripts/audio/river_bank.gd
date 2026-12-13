extends RefCounted
## Original mono PCM. Build a little at a time on the main thread. There is
## no per-sample scripting once the finite bank is ready, even during rain.

const RATE := 16000
const BLOCK := 256
const SEAM := 512
const LENGTH := {"water": 2.81, "rain": 3.17, "leaves": 3.83,
	"drop": 0.16, "ripple": 0.42, "wheel": 0.31, "rope": 0.58, "phrase": 16.0}
const LOOPS := ["water", "rain", "leaves"]
# The Slack Rope, 6/8 at 60 dotted quarters per minute.
# Each event gives start in eighths, MIDI note and length in eighths.
const STRING := [[0, 50, 5], [4, 57, 3], [9, 60, 3], [18, 55, 5], [22, 59, 2],
	[24, 53, 4], [27, 60, 3], [33, 52, 4], [37, 57, 3], [40, 50, 5]]
const REED := [[6, 65, 3], [10, 64, 2], [12, 69, 4], [17, 67, 3],
	[28, 71, 2], [30, 69, 3], [34, 64, 2], [37, 62, 5]]

var streams := {}
var _order := LENGTH.keys()
var _rng := RandomNumberGenerator.new()
var _pcm := PackedByteArray()
var _index := 0
var _low := 0.0
var _event := 0


func prepare(music: bool) -> void:
	var limit := Time.get_ticks_usec() + 550
	for block in 8:
		if streams.size() == _order.size():
			return
		var id: String = _order[streams.size()]
		if id == "phrase" and not music:
			return
		var frames := roundi(float(LENGTH[id]) * RATE)
		var loop := id in LOOPS
		if _pcm.is_empty():
			_pcm.resize(frames * 2)
			if id == "phrase":
				_pcm.fill(0)
			_rng.seed = hash(id)
			_low = 0.0
			_index = 0
		if id == "phrase":
			_note_block()
			if _event == STRING.size() + REED.size():
				_finish(id, frames, false)
		else:
			var end := frames + (SEAM if loop else 0)
			var until := mini(_index + BLOCK, end)
			if loop:
				_noise_block(id, until, frames)
			else:
				for i in range(_index, until):
					var value := _detail(id, float(i) / RATE)
					value *= smoothstep(0.0, 60.0, mini(i, frames - i - 1))
					_pcm.encode_s16(i * 2, int(value * 32767.0))
			_index += BLOCK
			if _index >= end:
				_finish(id, frames, loop)
		if Time.get_ticks_usec() >= limit:
			return


func _finish(id: String, frames: int, loop: bool) -> void:
	var wav := AudioStreamWAV.new()
	wav.mix_rate = RATE
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.data = _pcm
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = frames
	streams[id] = wav
	_pcm = PackedByteArray()


func _noise_block(id: String, until: int, frames: int) -> void:
	var leaves := id == "leaves"
	var pole := 0.38 if leaves else (0.105 if id == "water" else 0.55)
	var scale := 0.68 if leaves else (0.96 if id == "water" else 0.87)
	for i in range(_index, until):
		var grain := _rng.randf_range(-1.0, 1.0)
		_low = lerpf(_low, grain, pole)
		var value := (grain - _low if leaves else _low) * scale
		if i < frames:
			_pcm.encode_s16(i * 2, int(value * 32767.0))
		else:
			# Overlap the continuation with the beginning of the loop.
			var offset := (i - frames) * 2
			var start := _pcm.decode_s16(offset) / 32767.0
			value = lerpf(value, start, smoothstep(0.0, SEAM - 1, i - frames))
			_pcm.encode_s16(offset, int(value * 32767.0))


func _detail(id: String, t: float) -> float:
	var grain := _rng.randf_range(-1.0, 1.0)
	match id:
		"drop":
			# A short double resonance from a damp plank.
			return (0.62 * sin(TAU * 352.0 * t) + 0.24 * sin(TAU * 877.0 * t)) * exp(-54.0 * t)
		"ripple":
			var u := maxf(t - 0.127, 0.0)
			return 0.47 * sin(TAU * (536.0 + 800.0 * t) * t) * exp(-28.0 * t) \
				+ 0.31 * sin(TAU * (693.0 + 525.0 * u) * u) * exp(-22.0 * u)
		"wheel":
			return (0.56 * sin(TAU * 132.0 * t) + 0.26 * grain) * exp(-25.0 * t)
		"rope":
			var pull := sin(TAU * (237.0 + 90.0 * t) * t + 0.4 * sin(138.0 * t))
			var fibres := 0.55 + 0.34 * sin(194.0 * t + 1.3 * sin(40.0 * t))
			return (0.34 * pull + 0.36 * grain) * fibres * sin(PI * t / 0.58)
	return 0.0


func _note_block() -> void:
	var reed := _event >= STRING.size()
	var note: Array = REED[_event - STRING.size()] if reed else STRING[_event]
	var start := int(note[0]) * RATE / 3
	var duration := float(note[2]) / 3.0
	var frequency := 440.0 * pow(2.0, (float(note[1]) - 69.0) / 12.0)
	var end := int(duration * RATE)
	for i in range(_index, mini(_index + BLOCK, end)):
		var t := float(i) / RATE
		var phase := TAU * frequency * t
		var tail := smoothstep(0.0, 0.24, duration - t)
		var value: float
		if reed:
			phase += 0.09 * sin(28.0 * t) * smoothstep(0.0, 0.4, t)
			value = (sin(phase) + 0.13 * sin(phase * 3.0)) * smoothstep(0.0, 0.14, t) * 0.27
		else:
			var pluck := sin(phase) + 0.46 * sin(phase * 2.003) * exp(-4.0 * t)
			value = pluck * smoothstep(0.0, 0.014, t) * exp(-2.7 * t) * 0.44
		var offset := (start + i) * 2
		_pcm.encode_s16(offset, _pcm.decode_s16(offset) + int(value * tail * 32767.0))
	_index += BLOCK
	if _index >= end:
		_event += 1
		_index = 0
