class_name Sfx
extends Node
## Original sound effects, synthesised in code at start-up (no sample files,
## nothing to license): an axe biting wood, a pick ringing on ore, a line
## splashing, leaves rustling, coins, a workbench strike and a level-up
## chime. World sounds play positionally at the source; the rest play flat.
## The on/off choice is kept in user://audio.cfg like the graphics level.

const RATE := 22050
const SOUNDS := ["chop", "mine", "splash", "rustle", "coin", "craft", "level"]
const WORLD_VOICES := 6
const UI_VOICES := 3
const SAVE_PATH := "user://audio.cfg"
const VOLUME_DB := {"chop": -9.0, "mine": -11.0, "splash": -10.0, "rustle": -13.0, "coin": -12.0, "craft": -11.0, "level": -9.0}

var enabled := true
var streams := {}               # name -> AudioStreamWAV, filled on first use
var played: PackedStringArray = []   # names in the order requested (tests, diagnostics)
var _world: Array[AudioStreamPlayer3D] = []
var _flat: Array[AudioStreamPlayer] = []
var _next_world := 0
var _next_flat := 0


func _init() -> void:
	name = "Sfx"


## The effect's stream, synthesised on first use.
func stream(id: String) -> AudioStreamWAV:
	if not streams.has(id) and id in SOUNDS:
		streams[id] = make(id)
	return streams.get(id)


func _ready() -> void:
	for i in WORLD_VOICES:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 6.0
		p.max_distance = 40.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p)
		_world.append(p)
	for i in UI_VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_flat.append(p)


## Plays a sound at a world position (or flat when at is null).
func play(id: String, at: Variant = null) -> void:
	if not enabled or not id in SOUNDS:
		return
	played.append(id)
	if played.size() > 64:
		played = played.slice(-32)
	if not is_inside_tree():
		return
	var pitch := randf_range(0.94, 1.06)   # a little variety on repeats
	if at is Vector3 and not _world.is_empty():
		var p := _world[_next_world]
		_next_world = (_next_world + 1) % _world.size()
		p.stream = stream(id)
		p.volume_db = VOLUME_DB.get(id, -10.0)
		p.pitch_scale = pitch
		p.global_position = at
		p.play()
	elif not _flat.is_empty():
		var f := _flat[_next_flat]
		_next_flat = (_next_flat + 1) % _flat.size()
		f.stream = stream(id)
		f.volume_db = VOLUME_DB.get(id, -10.0)
		f.pitch_scale = pitch
		f.play()


## Stops every voice; true when something was playing (quit waits a moment
## so the audio server can release the playbacks).
func stop_all() -> bool:
	var any := false
	for p: Node in _world + _flat:
		if p.playing:
			any = true
			p.stop()
	return any


func set_enabled(on: bool, remember: bool = true) -> void:
	enabled = on
	if not on:
		stop_all()
	if remember:
		var cfg := ConfigFile.new()
		cfg.set_value("audio", "effects", on)
		cfg.save(SAVE_PATH)


static func load_enabled() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return true
	return bool(cfg.get_value("audio", "effects", true))


# --- Synthesis ----------------------------------------------------------------

## Builds one effect as 16-bit mono PCM. Deterministic (fixed noise seed).
static func make(id: String) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var f: Callable
	var duration := 0.3
	var smooth := 0.5
	match id:
		"chop":
			# a dull bite: low thump plus a short burst of woody, low-passed noise
			duration = 0.22
			smooth = 0.18
			f = func(t: float, n: float) -> float:
				var thump := sin(TAU * (150.0 - 220.0 * t) * t) * exp(-t * 26.0)
				return 0.8 * thump + 0.55 * n * exp(-t * 38.0)
		"mine":
			# a pick on stone: bright inharmonic ring over a gritty click
			duration = 0.42
			smooth = 0.75
			f = func(t: float, n: float) -> float:
				var ring := 0.5 * sin(TAU * 1180.0 * t) + 0.32 * sin(TAU * 1873.0 * t) + 0.2 * sin(TAU * 2711.0 * t)
				return ring * exp(-t * 11.0) * 0.7 + n * exp(-t * 90.0) * 0.6
		"splash":
			# water: a soft rising then falling hiss
			duration = 0.5
			smooth = 0.35
			f = func(t: float, n: float) -> float:
				var env := smoothstep(0.0, 0.06, t) * exp(-t * 7.0)
				return n * env * 0.9 + 0.15 * sin(TAU * 310.0 * t * (1.0 - t)) * env
		"rustle":
			# leaves: band-limited noise with a fluttering envelope
			duration = 0.36
			smooth = 0.5
			f = func(t: float, n: float) -> float:
				var flutter := 0.55 + 0.45 * sin(TAU * 23.0 * t) * sin(TAU * 7.0 * t)
				return n * flutter * smoothstep(0.0, 0.04, t) * exp(-t * 6.0) * 0.8
		"coin":
			# two small metal pings, the second higher
			duration = 0.34
			smooth = 0.9
			f = func(t: float, n: float) -> float:
				var a := sin(TAU * 2093.0 * t) * exp(-t * 18.0)
				var t2 := maxf(t - 0.09, 0.0)
				var b := sin(TAU * 2637.0 * t2) * exp(-t2 * 16.0) if t >= 0.09 else 0.0
				return 0.45 * a + 0.45 * b + n * exp(-t * 200.0) * 0.2
		"craft":
			# a hammer on the bench: knock, then a warm metallic tail
			duration = 0.45
			smooth = 0.6
			f = func(t: float, n: float) -> float:
				var knock := sin(TAU * 220.0 * t) * exp(-t * 30.0)
				var tail := (0.4 * sin(TAU * 660.0 * t) + 0.25 * sin(TAU * 990.0 * t)) * exp(-t * 8.0)
				return 0.6 * knock + 0.6 * tail + n * exp(-t * 120.0) * 0.4
		"level":
			# a gentle rising chime: four bell tones
			duration = 1.1
			smooth = 0.0
			f = func(t: float, _n: float) -> float:
				var v := 0.0
				var notes := [523.25, 659.25, 783.99, 1046.5]
				for i in notes.size():
					var start := i * 0.12
					if t >= start:
						var u := t - start
						v += (sin(TAU * notes[i] * u) + 0.3 * sin(TAU * notes[i] * 2.01 * u)) * exp(-u * 4.5) * 0.28
				return v
		_:
			return null
	return _to_wav(_render(duration, f, rng, smooth))

## Renders duration seconds of f(t, noise). smooth in [0, 1) low-passes the
## noise (higher is darker) so each surface gets its own colour.
static func _render(duration: float, f: Callable, rng: RandomNumberGenerator, smooth: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(duration * RATE))
	var n := 0.0
	for i in out.size():
		n = lerpf(rng.randf_range(-1.0, 1.0), n, smooth)
		out[i] = f.call(float(i) / RATE, n)
	# a few milliseconds of fade at both ends: no clicks
	var edge := mini(int(0.004 * RATE), out.size() / 2)
	for i in edge:
		var k := float(i) / edge
		out[i] *= k
		out[out.size() - 1 - i] *= k
	return out


static func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var peak := 0.0001
	for s in samples:
		peak = maxf(peak, absf(s))
	var gain := minf(0.89 / peak, 4.0)   # normalise below full scale
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i] * gain, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	return wav
