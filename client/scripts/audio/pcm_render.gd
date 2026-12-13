extends RefCounted
## Incremental version of the Sfx mono renderer. One reusable work buffer
## per in-flight cue. The output is independent of the block size.

var cue: String
var _noise := RandomNumberGenerator.new()
var _smooth: float
var _sample: Callable
var _n := 0.0
var _at := 0
var _peak := 0.0001
var _values := PackedFloat32Array()
var _bytes := PackedByteArray()


func _init(id: String, duration: float, sampler: Callable, smooth: float, seed_value: int) -> void:
	cue = id
	_sample = sampler
	_smooth = smooth
	_noise.seed = seed_value
	_values.resize(int(duration * Sfx.RATE))
	_bytes.resize(_values.size() * 2)


func sampling() -> bool:
	return _at < _values.size()


func advance(count: int) -> AudioStreamWAV:
	var frames := _values.size()
	var edge := int(0.004 * Sfx.RATE)
	var end := mini(_at + count, frames * 2)
	while _at < mini(frames, end):
		_n = lerpf(_noise.randf_range(-1.0, 1.0), _n, _smooth)
		_values[_at] = _sample.call(float(_at) / Sfx.RATE, _n)
		var distance := mini(_at, frames - 1 - _at)
		if distance < edge:
			_values[_at] *= float(distance) / edge
		_peak = maxf(_peak, absf(_values[_at]))
		_at += 1
	var gain := minf(0.89 / _peak, 4.0)
	while _at < end:
		var i := _at - frames
		_bytes.encode_s16(i * 2, int(_values[i] * gain * 32767.0))
		_at += 1
	if _at < frames * 2:
		return null
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = Sfx.RATE
	wav.data = _bytes
	return wav
