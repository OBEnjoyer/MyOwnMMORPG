extends Node
## A local creature's warning, separate from the confirmed impact voices.
## Observe the accepted, parsed snapshot immediately after WorldState.apply.
## Nothing here estimates a future attack or plays a result sound.

const RATE := 12000
const FRAMES := 2400
const BLOCK := 400
# DEV-040 millrace countdown. No counting pattern on any other creature.
const PADDLE_SPANS := {"knock3": 12, "knock2": 9, "knock1": 6}
const COLORS := {
	"reed": {"": 1.0},
	"glimmer": {"": 1.0},
	"mire": {"": 1.0},
	"veil": {"swell": 0.89, "rush": 1.15},
	"weaver": {"toll": 0.88, "echo": 1.0, "aftertone": 1.18},
}

var _voice := AudioStreamPlayer.new()
var _enabled := false
var _tick := -1
var _owner := ""
var _foe := ""
var _in_window := false
var _previous_left := -1
var _takes := {}
var _rng := RandomNumberGenerator.new()
var _bank := {}
var _building := ""
var _pcm := PackedByteArray()
var _cursor := 0
var _noise := RandomNumberGenerator.new()
var _air := 0.0


func _ready() -> void:
	add_child(_voice)
	set_process(false)


func set_enabled(on: bool) -> void:
	_enabled = on
	if not on:
		_quiet()


func _quiet() -> void:
	_voice.stop()
	set_process(false)
	_building = ""
	_pcm = PackedByteArray()
	_cursor = 0


func stop_all() -> bool:
	var active := _voice.playing
	_quiet()
	_owner = ""
	_tick = -1
	_foe = ""
	_in_window = false
	return active


func _exit_tree() -> void:
	stop_all()


## The raw encounter field is optional. Require it on this snapshot to
## avoid reading a retained reed sprite after the player has walked away.
func observe(state: WorldState, snapshot: Dictionary) -> bool:
	if not state.has_state or state.local_player().is_empty():
		stop_all()
		return false
	if snapshot.get("tick") != state.tick or snapshot.get("you") != state.you:
		return false
	if _owner != state.you:
		stop_all()
		_owner = state.you
	if state.tick <= _tick:
		return false
	_tick = state.tick
	var me := state.local_player()
	var id: String = me.get("monster_id", "")
	var creature: Dictionary = state.monsters.get(id, {})
	if id.is_empty():
		id = "reed"
		creature = snapshot.get("encounter", {})
	if me.action != "duel" or creature.get("opponent") != _owner or creature.get("phase") != "duel" \
			or creature.get("id") != id or creature.get("locked", false) or (not COLORS.has(id) and id != "racehob"):
		if not _foe.is_empty():
			_quiet()
			_foe = ""
		return false
	if _foe != id:
		_quiet()
		_foe = id
		_in_window = false
		_previous_left = -1
	var left: int = creature.pulse_in
	var window: int = creature.guard_steps
	var span: int = creature.pulse_steps
	var rhythm: String = creature.get("rhythm", "")
	var opening := not _in_window and left == window
	var tune := 1.0
	var valid := false
	if id == "racehob":
		# Three ticks apart. The next beat belongs to the actual contact.
		valid = PADDLE_SPANS.get(rhythm, 0) == span
		opening = left != _previous_left and left < span and left % 3 == 0
		tune = 1.07 if left == 3 else 0.96
	else:
		valid = COLORS[id].has(rhythm)
		tune = COLORS[id].get(rhythm, 1.0)
	_previous_left = left
	_in_window = left <= window
	if not _enabled or not valid or creature.guarding or left <= 0 or left > span \
			or window <= 0 or window >= span:
		_voice.stop()
		return false
	if not _bank.has(id) and _building.is_empty():
		_begin(id)
	# Never fill in missed contacts or queue a late warning.
	if not opening:
		return false
	_play(id, tune)
	return true


func _play(id: String, tune: float) -> void:
	# A join exactly on the opening can precede the normal six-frame bake.
	if not _bank.has(id):
		_advance(FRAMES)
	var take := (int(_takes.get(id, 0)) + _rng.randi_range(1, 3)) % 4
	_takes[id] = take
	_voice.stream = _bank[id]
	_voice.pitch_scale = tune * (0.97 + 0.02 * take)
	_voice.volume_db = -21.0 - _rng.randf_range(0.0, 1.0)
	_voice.play()


func _begin(id: String) -> void:
	_building = id
	_pcm.resize(2 * FRAMES)
	_cursor = 0
	_air = 0.0
	_noise.seed = hash(id)
	set_process(true)


# Single-play mono. Soft rising envelopes leave space for the separate
# ward/hurt sounds. Cache only creatures actually encountered.
func _process(_delta: float) -> void:
	_advance(BLOCK)


func _advance(frames: int) -> void:
	if _building.is_empty():
		return
	var end := mini(FRAMES, _cursor + frames)
	for i in range(_cursor, end):
		var t := float(i) / RATE
		var n := _noise.randf_range(-1.0, 1.0)
		_air = lerpf(_air, n, 0.24)
		var sample := 0.0
		var attack := 0.034
		match _building:
			"reed":
				var flute := TAU * t * (438.0 + 310.0 * t)
				sample = 0.52 * sin(flute) + 0.12 * sin(2.015 * flute) + 0.32 * _air
			"glimmer":
				var wings := 0.58 + 0.42 * cos(TAU * t * (21.0 - 28.0 * t))
				sample = (0.46 * sin(TAU * 685.0 * t) + 0.48 * n) * wings
			"mire":
				var throat := TAU * t * (208.0 - 220.0 * t)
				sample = 0.47 * sin(throat) + 0.23 * sin(2.04 * throat) + 0.29 * _air
			"veil":
				var curve := TAU * t * (242.0 + 660.0 * t)
				sample = 0.33 * sin(curve) + 0.49 * _air + 0.16 * sin(curve * 1.54)
			"weaver":
				var ring := TAU * 338.0 * t
				sample = 0.45 * sin(ring) + 0.23 * sin(ring * 2.36) + 0.12 * sin(ring * 3.11)
			"racehob":
				# The paddle starts moving on the snapshot and bottoms out
				# around 54 ms later. A soft swish leads into the wet slap.
				var hit := maxf(0.0, t - 0.050)
				var paddle := sin(TAU * 234.0 * hit) + 0.48 * sin(TAU * 527.0 * hit)
				var swish := 0.14 * _air * smoothstep(0.0, 0.05, t) * exp(-76.0 * hit)
				var wet := smoothstep(0.017, 0.045, hit) * exp(-18.0 * hit)
				var slap := 0.62 * paddle * exp(-29.0 * hit) + 0.32 * n * exp(-96.0 * hit)
				sample = swish + smoothstep(0.0, 0.005, hit) * slap + 0.8 * _air * wet
		var gate := smoothstep(0.0, attack, t) * smoothstep(0.0, 0.12, (FRAMES - 1 - i) / float(RATE))
		_pcm.encode_s16(2 * i, int(sample * gate * 24500.0))
	_cursor = end
	if end == FRAMES:
		var clip := AudioStreamWAV.new()
		clip.format = AudioStreamWAV.FORMAT_16_BITS
		clip.mix_rate = RATE
		clip.data = _pcm
		_bank[_building] = clip
		_pcm = PackedByteArray()
		_building = ""
		set_process(false)
