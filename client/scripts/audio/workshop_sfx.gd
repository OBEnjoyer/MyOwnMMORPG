extends Node
## Gesture sounds for the local trades. Completion remains in the existing
## authoritative inventory path. No keys, inventory or XP drive these cues.
const RATE := 12000
const FRAMES := 2400
const BLOCK := 400
const CYCLE := TAU / 5.1 # CharacterView's shared work oscillator
const GRIP := {"board": 0.334, "rivets": 0.39, "cloth": 0.334, "flax": 0.334, "stew": 0.32,
	"plate": 0.35, "skiff": 0.36, "chart": 0.58, "bellwork": 0.50, "stitch": 0.39}

var _voice := AudioStreamPlayer.new()
var _enabled := false
var _actor: CharacterView
var _recipe := ""
var _material := ""
var _families := {}
var _tick := -1
var _confirmed := 0.0
var _previous := 0.0
var _taps := 0
var _takes := {}
var _rng := RandomNumberGenerator.new()
var _bank := {}
var _pcm := PackedByteArray()
var _cursor := 0
var _noise := RandomNumberGenerator.new()
var _soft := 0.0


func _ready() -> void:
	# Older rigs lack gear poses. Read the same family table as the
	# animated hands once, and leave gear silent until it is available.
	const MOTION := "res://scripts/world/gather_motion.gd"
	if ResourceLoader.exists(MOTION):
		var motion: Script = load(MOTION)
		_families = motion.get_script_constant_map().get("CRAFT_FAMILY", {})
	process_priority = 10
	add_child(_voice)
	set_process(false)


func set_enabled(on: bool) -> void:
	_enabled = on
	if not on:
		_quiet()


func _quiet() -> void:
	set_process(false)
	_voice.stop()
	_actor = null
	_recipe = ""
	_material = ""
	_cursor = 0
	_pcm = PackedByteArray()


func stop_all() -> bool:
	var active := _voice.playing
	_quiet()
	_tick = -1
	return active


func _exit_tree() -> void:
	stop_all()


## After _sync_characters, pass the view from characters.get(state.you).
func observe(state: WorldState, actor: CharacterView) -> void:
	if not state.has_state or not is_instance_valid(actor) or not actor.is_local or actor.player_name != state.you:
		stop_all()
		return
	if state.tick <= _tick:
		return
	_tick = state.tick
	var me := state.local_player()
	var id: String = me.get("craft_id", "")
	var material: String = _families.get(id, id)
	if not _enabled or me.get("action") != "craft" or id == "stitch" or not GRIP.has(material) \
			or actor.action != "craft" or actor._recipe != id:
		if _actor != null:
			_quiet()
		return
	_confirmed = actor._activity_time
	if _actor == actor and _recipe == id:
		return
	_quiet()
	_actor = actor
	_recipe = id
	_previous = _confirmed
	_taps = 0
	_material = material
	if not _bank.has(material):
		_pcm.resize(2 * FRAMES)
		_noise.seed = hash(material)
		_soft = 0.0
	set_process(true)


func _process(_delta: float) -> void:
	if not is_instance_valid(_actor) or _actor.action != "craft" or _actor._recipe != _recipe:
		_quiet()
		return
	var time := _actor._activity_time
	# Stop on an unconfirmed clock reset or a gap in accepted snapshots.
	if time < _previous or time - _confirmed > 0.40:
		_quiet()
		return
	if not _pcm.is_empty():
		_bake()
	var before := _previous
	_previous = time
	var period := CYCLE * 0.5 if _material == "cloth" else CYCLE
	var first: float = GRIP[_material]
	var beat := floori((time - first) / period)
	var marker := first + beat * period
	if beat < 0 or before >= marker or time - marker > 0.10 or _actor.is_moving() or not _bank.has(_material):
		return
	# The chart unfolds once, then stays open through the reading pose.
	if _material == "chart" and beat > 0:
		return
	# The left hand takes the shuttle on the alternate pass.
	var left := _material == "cloth" and beat % 2 == 1
	var take := (int(_takes.get(_material, 0)) + _rng.randi_range(1, 3)) % 4
	_takes[_material] = take
	_voice.stream = _bank[_material]
	_voice.pitch_scale = (0.955 + 0.03 * take) * (0.90 if left else 1.0)
	_voice.volume_db = -23.0 - minf(_taps * 0.9, 3.0) - _rng.randf_range(0.0, 1.0)
	_voice.play()
	_taps += 1


# Only the active material is prepared. At 24 fps all six blocks finish
# before the earliest gesture. A cold missed contact stays silent.
func _bake() -> void:
	var end := mini(_cursor + BLOCK, FRAMES)
	for i in range(_cursor, end):
		var t := float(i) / RATE
		var n := _noise.randf_range(-1.0, 1.0)
		_soft = lerpf(_soft, n, 0.28)
		var sample := 0.0
		var attack := 0.012
		match _material:
			"rivets":
				attack = 0.003
				var copper := sin(TAU * 782.0 * t) + 0.44 * sin(TAU * 1873.0 * t)
				sample = 0.57 * copper * exp(-21.0 * t) + 0.28 * n * exp(-104.0 * t)
			"board":
				var grain := 0.63 + 0.37 * cos(TAU * t * (61.0 - 96.0 * t))
				sample = (0.64 * _soft + 0.29 * n + 0.14 * sin(TAU * 174.0 * t)) * grain
			"cloth":
				var shuttle := 0.52 * sin(TAU * 415.0 * t) * exp(-46.0 * t)
				sample = shuttle + 0.40 * (n - _soft) * exp(-12.0 * t)
			"flax":
				var crinkle := 0.62 + 0.38 * sin(TAU * 27.0 * t)
				sample = 0.63 * _soft + 0.28 * n * crinkle + 0.29 * sin(TAU * 98.0 * t) * exp(-30.0 * t)
			"stitch":
				# Thread drawn through folded cloth, catching briefly as it tightens.
				attack = 0.018
				var drag := 0.50 + 0.36 * sin(TAU * (58.0 - 130.0 * t) * t)
				var taut := smoothstep(0.055, 0.09, t) * exp(-36.0 * maxf(0, t - 0.09))
				sample = (0.47 * _soft + 0.26 * n) * drag + taut * 0.24 * sin(TAU * (366.0 + 410.0 * t) * t)
			"stew":
				var pot := 0.38 * sin(TAU * 304.0 * t) * exp(-22.0 * t)
				var bubble := 0.20 * sin(TAU * (235.0 + t * 630.0) * t)
				sample = pot + bubble + 0.39 * _soft
			"plate":
				# Fine graver chatter with a short trace of metal underneath.
				var burr := 0.68 + 0.32 * sin(TAU * (83.0 + 145.0 * t) * t)
				var edge := 0.18 * sin(TAU * 1267.0 * t) * exp(-14.0 * t)
				sample = (0.44 * (n - _soft) + edge) * burr
			"skiff":
				attack = 0.005
				var hull := sin(TAU * 147.0 * t) + 0.41 * sin(TAU * 348.0 * t)
				sample = 0.54 * hull * exp(-16.0 * t) + 0.45 * _soft * exp(-35.0 * t)
			"chart":
				attack = 0.028
				var fold := 0.34 + 0.66 * pow(cos(TAU * 5.6 * (t - 0.035)), 2.0)
				sample = (0.31 * n + 0.47 * _soft) * fold
			"bellwork":
				# A seated bronze fitting, damped under the other hand.
				attack = 0.006
				var rim := sin(TAU * 485.0 * t) + 0.36 * sin(TAU * 1364.0 * t)
				sample = 0.51 * rim * exp(-13.0 * t) + 0.42 * _soft * exp(-67.0 * t)
		var gate := smoothstep(0.0, attack, t) * smoothstep(0.0, 0.1, (FRAMES - 1 - i) / float(RATE))
		_pcm.encode_s16(i * 2, int(24500.0 * sample * gate))
	_cursor = end
	if end == FRAMES:
		var clip := AudioStreamWAV.new()
		clip.format = AudioStreamWAV.FORMAT_16_BITS
		clip.mix_rate = RATE
		clip.data = _pcm
		_bank[_material] = clip
		_pcm = PackedByteArray()
