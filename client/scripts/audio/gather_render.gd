extends "res://scripts/audio/pcm_render.gd"
## Original work sounds, rendered on demand or a block at a time.


func _init(id: String, duration: float) -> void:
	var sampler: Callable
	var smooth := 0.56
	match id:
		"wood", "split":
			var split := id == "split"
			sampler = func(t: float, n: float) -> float:
				var u := maxf(0.0, t - 0.043)
				var knock := sin(TAU * 174.0 * t) + 0.38 * sin(TAU * 461.0 * t)
				var fibre := (0.68 + 0.32 * sin(190.0 * t)) * n
				var crack := sin(TAU * 307.0 * u) * exp(-24.0 * u) if split else 0.0
				return (knock + fibre) * exp(-33.0 * t) + crack * 0.67
		"stone", "chips":
			var chips := id == "chips"
			sampler = func(t: float, n: float) -> float:
				var u := maxf(0.0, t - 0.077)
				var seam := (sin(TAU * 653.0 * t) + 0.34 * sin(TAU * 1472.0 * t)) * exp(-18.0 * t)
				var grit := sin(TAU * 945.0 * u) * exp(-25.0 * u) if chips else 0.0
				return 0.56 * seam + n * exp(-63.0 * t) + 0.39 * grit
		"pluck", "bundle", "release":
			var brush := id == "bundle"
			var snap := id == "pluck"
			smooth = 0.76 if id == "release" else 0.27
			sampler = func(t: float, n: float) -> float:
				var cloth := smoothstep(0.0, 0.018, t) * exp(-26.0 * t)
				if brush:
					cloth += smoothstep(0.06, 0.1, t) * exp(-24.0 * maxf(0.0, t - 0.1))
				var stem := 0.24 * sin(TAU * 612.0 * t) * exp(-45.0 * t) if snap else 0.0
				return n * cloth + stem
		"cast":
			# A line unspools, then the float touches the water.
			sampler = func(t: float, n: float) -> float:
				var u := maxf(0.0, t - 0.26)
				var line := n * smoothstep(0.0, 0.09, t) * (1.0 - smoothstep(0.13, 0.23, t))
				return line + 0.54 * sin(TAU * (483.0 + 1950.0 * u) * u) * exp(-46.0 * u)
		"taut":
			sampler = func(t: float, n: float) -> float:
				var thread := sin(TAU * (296.0 + 372.0 * t) * t)
				return (thread * 0.37 + n) * (0.66 + 0.34 * sin(139.0 * t)) * exp(-13.0 * t)
		"catch":
			smooth = 0.74
			sampler = func(t: float, n: float) -> float:
				var u := maxf(t - 0.094, 0.0)
				var splash := n * (exp(-15.0 * t) + 0.58 * smoothstep(0.0, 0.03, u) * exp(-11.0 * u))
				var bead := sin(TAU * (429.0 + 760.0 * u) * u) * exp(-19.0 * u)
				return splash + 0.26 * bead + 0.4 * sin(TAU * 152.0 * t) * exp(-28.0 * t)
	super(id, duration, sampler, smooth, hash(id))
