extends Sfx
## Replace the scene's Sfx with this subclass and connect the encounter's
## confirmed impact_cue signal. Inherits Sound, the Master bus and quit path.

const TAKES := 4
const VOICES := 4
const LENGTH := {"quick": 0.14, "power": 0.26, "ward": 0.32, "spark": 0.36, "hurt": 0.22}
# Even four coincident peaks at maximum gain sum to less than 0.64.
const TRIM_DB := {"quick": -18.0, "power": -16.0, "ward": -18.0, "spark": -19.0, "hurt": -17.0}

var _impacts: Array[AudioStreamPlayer] = []
var _bank := {}
var _previous := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	super()
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_impacts.append(voice)


func impact_cue(kind: String, amount: int, local_target: bool) -> void:
	if not enabled or not is_inside_tree() or not LENGTH.has(kind):
		return
	# A confirmed guard is a block with no HP lost.
	if amount < 0 or (amount == 0) != (kind == "ward"):
		return

	# Keep the first voice free for a local guard or hurt in a crowded tick.
	# Discard overflow instead of cutting a tail or queuing stale impacts.
	for i in range(0 if local_target else 1, VOICES):
		var voice := _impacts[i]
		if voice.playing:
			continue
		var take: int
		if _previous.has(kind):
			take = (int(_previous[kind]) + _rng.randi_range(1, TAKES - 1)) % TAKES
		else:
			take = _rng.randi_range(0, TAKES - 1)
		_previous[kind] = take
		var key := kind + str(take)
		if not _bank.has(key):
			_bank[key] = synthesize(kind, take)
		var weight := clampf(float(amount) / 12.0, 0.0, 1.0)
		voice.stream = _bank[key]
		voice.pitch_scale = _rng.randf_range(0.985, 1.015) - 0.04 * weight
		var gain: float = TRIM_DB[kind] + weight * 2.0
		voice.volume_db = minf(-15.0, gain + (1.0 if local_target else 0.0))
		voice.play()
		return


func stop_all() -> bool:
	var sounding := super()
	for voice in _impacts:
		if voice.playing:
			sounding = true
			voice.stop()
	return sounding


func _exit_tree() -> void:
	stop_all()


## Four original articulations per material. Vary contact point, resonance,
## grain and the time between layers. The shared renderer fades both edges.
static func synthesize(kind: String, take: int) -> AudioStreamWAV:
	if not LENGTH.has(kind) or take < 0 or take >= TAKES:
		return null
	var noise := RandomNumberGenerator.new()
	noise.seed = hash(kind) + take
	var tune: float = [0.963, 1.014, 0.992, 1.041][take]
	var gap := 0.012 + 0.003 * take
	var damp := 0.35
	var sample: Callable
	match kind:
		"quick":
			# Dry split reed, with a short brush after the contact.
			sample = func(t: float, n: float) -> float:
				var reed := sin(TAU * tune * (440.0 - 790.0 * t) * t)
				var rim := sin(TAU * tune * (1170.0 + take * 29.0) * t)
				var brush := smoothstep(0.0, gap, t) * n * exp(-31.0 * t)
				return (reed + 0.48 * rim) * exp(-59.0 * t) + 0.87 * brush
		"power":
			# Hollow timber. A lower resonance follows the first knock.
			damp = 0.72
			sample = func(t: float, n: float) -> float:
				var knock := sin(TAU * tune * 281.0 * t) * exp(-44.0 * t)
				var u := maxf(0.0, t - gap)
				var body := sin(TAU * tune * (118.0 - 88.0 * u) * u)
				return knock + body * exp(-17.0 * u) + 1.2 * n * exp(-39.0 * t)
		"ward":
			# A muted bronze fifth settles against a low wooden stop.
			damp = 0.63
			sample = func(t: float, n: float) -> float:
				var phase := TAU * tune * 293.66 * t
				var bronze := sin(phase) + 0.56 * sin(phase * (1.498 + take * 0.003))
				var stop := (sin(phase * 0.56) + n) * exp(-48.0 * t)
				return 0.7 * bronze * exp(-12.0 * t) + stop
		"spark":
			# Two beads of bellglass, the upper one blooming after the flash.
			sample = func(t: float, n: float) -> float:
				var flash := sin(TAU * tune * (780.0 + 545.0 * t) * t)
				var u := maxf(0.0, t - 2.6 * gap)
				var glass := sin(TAU * tune * 1318.5 * u) + 0.34 * sin(TAU * 2017.0 * u)
				var bloom := glass * smoothstep(0.0, 0.009, u) * exp(-13.0 * u)
				return (flash + 0.55 * n) * exp(-27.0 * t) + bloom
		"hurt":
			# Cloth and breath folding inward around a falling double pulse.
			damp = 0.84
			sample = func(t: float, n: float) -> float:
				var u := maxf(0.0, t - 3.5 * gap)
				var pulse := sin(TAU * tune * (196.0 - 305.0 * t) * t)
				var echo := sin(TAU * tune * 143.0 * u) * exp(-28.0 * u)
				return pulse * exp(-27.0 * t) + 0.46 * echo + 1.45 * n * exp(-18.0 * t)
	return Sfx._to_wav(Sfx._render(LENGTH[kind], sample, noise, damp))
