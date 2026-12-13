extends SceneTree
## The Slack Rope. Offline mix study for Bellwater's two crossings.
## No player, file output or live world. Render the same walk in four weathers.

const RATE := 22050
const FRAMES := RATE * 16
# Eight bars of 6/8, dotted quarter = 60. Triplets are start in eighths,
# MIDI note and length in eighths. The two banks answer across empty bars.
const STRING := [[0, 50, 5], [4, 57, 3], [9, 60, 3], [18, 55, 5], [22, 59, 2],
	[24, 53, 4], [27, 60, 3], [33, 52, 4], [37, 57, 3], [40, 50, 5]]
const REED := [[6, 65, 3], [10, 64, 2], [12, 69, 4], [17, 67, 3],
	[28, 71, 2], [30, 69, 3], [34, 64, 2], [37, 62, 5]]


func _phrase() -> PackedFloat32Array:
	var pcm := PackedFloat32Array()
	pcm.resize(FRAMES)
	for reed in [false, true]:
		for event: Array in (REED if reed else STRING):
			var start := int(event[0]) * RATE / 3
			var duration := float(event[2]) / 3.0
			var hz := 440.0 * pow(2.0, (float(event[1]) - 69.0) / 12.0)
			for i in int(duration * RATE):
				var t := i / float(RATE)
				var phase := TAU * hz * t
				var tail := smoothstep(0.0, 0.24, duration - t)
				if reed:
					phase += 0.09 * sin(28.0 * t) * smoothstep(0.0, 0.4, t)
					var air := sin(phase) + 0.13 * sin(phase * 3.0)
					pcm[start + i] += air * smoothstep(0.0, 0.14, t) * tail * 0.021
				else:
					var string := sin(phase) + 0.46 * sin(phase * 2.003) * exp(-4.0 * t)
					pcm[start + i] += string * smoothstep(0.0, 0.014, t) * exp(-2.7 * t) * tail * 0.036
	return pcm


# A bubble rises in pitch. Rain on the deck decays faster with a dull
# timber resonance. Spacing is deliberately irregular and off the beat.
func _details(deck: bool) -> PackedFloat32Array:
	var pcm := PackedFloat32Array()
	pcm.resize(FRAMES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 331 if deck else 677
	var start := 0
	while start < FRAMES:
		var hz := rng.randf_range(300, 510) if deck else rng.randf_range(435, 825)
		var amp := rng.randf_range(0.005, 0.019)
		for i in mini(FRAMES - start, RATE / 6):
			var t := float(i) / RATE
			var phase := TAU * hz * t * (1.0 if deck else 1.0 + 1.8 * t)
			var decay := exp(-t * (85.0 if deck else 42.0))
			var body := sin(phase) + (0.35 * sin(2.61 * phase) if deck else 0.0)
			pcm[start + i] += amp * smoothstep(0.0, 0.003, t) * decay * body
		var gap := rng.randf_range(0.04, 0.33) if deck else rng.randf_range(0.17, 1.35)
		start += int(gap * RATE)
	return pcm


func _river(x: float) -> float:
	return 1.0 - smoothstep(1.3, 7.0, absf(x - Grid.RIVER_X))


func _initialize() -> void:
	var music := _phrase()
	var bubbles := _details(false)
	var timber := _details(true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 19583
	var current := 0.0
	var canopy := 0.0
	var drops := 0.0
	var muffled := 0.0
	var energy := Vector4.ZERO
	var peak := Vector4.ZERO
	var levels := Vector4.ZERO
	var names := ["clear", "cloudy", "rain", "mist"]
	var leaf_mix := Vector4.ZERO
	var rain_mix := Vector4.ZERO
	for j in names.size():
		var climate: Dictionary = Atmosphere.WEATHERS[names[j]]
		leaf_mix[j] = clampf(climate.drift / 0.007, 0.0, 1.0) * (1.0 - 0.6 * climate.rain)
		rain_mix[j] = climate.rain

	# A slow walk from the village toward the bridge, then past it.
	# Each layer has an independent noise source. Four mixes share the walk.
	for i in FRAMES:
		var t := i / float(RATE)
		var x := lerpf(Grid.SPAWN.x, Grid.BRIDGE.x + 5, t / 16.0)
		var bank := _river(x)
		current = lerpf(current, rng.randf_range(-1.0, 1.0), 0.085)
		var flow := current * bank * (0.055 + 0.013 * sin(1.78 * t + sin(t)))
		flow += bubbles[i] * bank * bank
		var grain := rng.randf_range(-1.0, 1.0)
		canopy = lerpf(canopy, grain, 0.36)
		var gust := smoothstep(0.12, 0.92, sin(1.17 * t + 0.7 * sin(2.33 * t)))
		var leaves := (grain - canopy) * gust * (1.0 - 0.78 * bank) * 0.022
		drops = lerpf(drops, rng.randf_range(-1.0, 1.0), 0.53)
		var rain := drops * (0.028 + 0.004 * sin(3.7 * t))
		rain += timber[i] * (1.0 - smoothstep(0.6, 2.2, absf(x - Grid.BRIDGE.x)))
		var fade := smoothstep(0.0, 0.24, minf(t, (FRAMES - i - 1) / float(RATE)))
		levels = (Vector4.ONE * (music[i] + flow) + leaf_mix * leaves + rain_mix * rain) * fade
		# Mist carries the near current but softens distant notes and leaves.
		muffled = lerpf(muffled, levels.w, 0.14)
		levels.w = lerpf(muffled, levels.w, 0.25 * bank) * (0.65 + bank * 0.25) * fade
		energy += levels * levels
		peak = peak.max(levels.abs())

	var ok := levels == Vector4.ZERO and music[0] == 0.0 and music[-1] == 0.0
	ok = ok and _river(Grid.SOUTH_BRIDGE.x) == 1.0 and _river(Grid.EAST_POND.x) == 0.0
	ok = ok and energy.z > energy.y and energy.y > energy.x and energy.x > 1.3 * energy.w
	for j in names.size():
		var rms := sqrt(energy[j] / FRAMES)
		print("%s: %.2f dBFS peak, %.2f dBFS RMS" % [names[j], linear_to_db(peak[j]), linear_to_db(rms)])
		ok = ok and peak[j] < 0.14 and rms > 0.004 and rms < 0.025
	if not ok:
		push_error("Check the crossing, weather balance, fades and combat headroom")
	quit(0 if ok else 1)
