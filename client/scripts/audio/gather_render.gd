extends RefCounted
## Incremental version of the Sfx mono renderer. One reusable work buffer
## per in-flight cue. The output is independent of the block size.

var cue: String
var _noise := RandomNumberGenerator.new()
var _smooth := 0.56
var _sample: Callable
var _n := 0.0
var _at := 0
var _peak := 0.0001
var _values := PackedFloat32Array()
var _bytes := PackedByteArray()


func _init(id: String, duration: float) -> void:
	cue = id
	_noise.seed = hash(cue)
	_values.resize(int(duration * Sfx.RATE))
	_bytes.resize(_values.size() * 2)
	match cue:
		"wood", "split":
			var split := cue == "split"
			_sample = func(t: float, n: float) -> float:
				var u := maxf(0.0, t - 0.043)
				var knock := sin(TAU * 174.0 * t) + 0.38 * sin(TAU * 461.0 * t)
				var fibre := (0.68 + 0.32 * sin(190.0 * t)) * n
				var crack := sin(TAU * 307.0 * u) * exp(-24.0 * u) if split else 0.0
				return (knock + fibre) * exp(-33.0 * t) + crack * 0.67
		"stone", "chips":
			var chips := cue == "chips"
			_sample = func(t: float, n: float) -> float:
				var u := maxf(0.0, t - 0.077)
				var seam := (sin(TAU * 653.0 * t) + 0.34 * sin(TAU * 1472.0 * t)) * exp(-18.0 * t)
				var grit := sin(TAU * 945.0 * u) * exp(-25.0 * u) if chips else 0.0
				return 0.56 * seam + n * exp(-63.0 * t) + 0.39 * grit
		"pluck", "bundle", "release":
			var brush := cue == "bundle"
			var snap := cue == "pluck"
			_smooth = 0.76 if cue == "release" else 0.27
			_sample = func(t: float, n: float) -> float:
				var cloth := smoothstep(0.0, 0.018, t) * exp(-26.0 * t)
				if brush:
					cloth += smoothstep(0.06, 0.1, t) * exp(-24.0 * maxf(0.0, t - 0.1))
				var stem := 0.24 * sin(TAU * 612.0 * t) * exp(-45.0 * t) if snap else 0.0
				return n * cloth + stem
		"cast":
			# A line unspools, then the float touches the water.
			_sample = func(t: float, n: float) -> float:
				var u := maxf(0.0, t - 0.26)
				var line := n * smoothstep(0.0, 0.09, t) * (1.0 - smoothstep(0.13, 0.23, t))
				return line + 0.54 * sin(TAU * (483.0 + 1950.0 * u) * u) * exp(-46.0 * u)
		"taut":
			_sample = func(t: float, n: float) -> float:
				var thread := sin(TAU * (296.0 + 372.0 * t) * t)
				return (thread * 0.37 + n) * (0.66 + 0.34 * sin(139.0 * t)) * exp(-13.0 * t)
		"catch":
			_smooth = 0.74
			_sample = func(t: float, n: float) -> float:
				var u := maxf(t - 0.094, 0.0)
				var splash := n * (exp(-15.0 * t) + 0.58 * smoothstep(0.0, 0.03, u) * exp(-11.0 * u))
				var bead := sin(TAU * (429.0 + 760.0 * u) * u) * exp(-19.0 * u)
				return splash + 0.26 * bead + 0.4 * sin(TAU * 152.0 * t) * exp(-28.0 * t)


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
