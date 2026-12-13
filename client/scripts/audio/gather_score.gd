extends Node
## Six river-country airs. Two players
## share three original, pitched one-shots. A long rest follows each phrase.
## Enable this OR the river's optional score, keeping its outdoor beds.

const RATE := 16000
const BUDGET := 128 * 1024
const INSTRUMENTS := ["string", "reed", "glass"]
const ROOT := [55, 62, 72]
# At the lowest string pitch (48), 0.94 s becomes 1.41 s.
# Leave room before the shortest rain beat (1.55 s) on either player.
const LENGTH := [0.94, 1.1, 1.37]
# Lead, low string. Zero is a rest. The second half answers first
# on alternate visits. Hollow's three notes recede into the rock.
const AIRS := {
	"bellwater": [[65, 64, 69, 67, 0, 71, 69, 62], [50, 0, 57, 0, 55, 0, 53, 50]],
	"bracken": [[67, 71, 74, 0, 69, 67, 64, 67], [55, 0, 62, 0, 57, 0, 52, 0]],
	"lowmere": [[62, 0, 65, 64, 60, 0, 62, 0], [50, 57, 0, 0, 53, 0, 50, 0]],
	"starwell": [[76, 79, 0, 74, 71, 0, 76, 74], [52, 0, 55, 0, 59, 0, 50, 0]],
	"hollow": [[74, 69, 65, 0, 72, 67, 62, 0], [0, 0, 0, 50, 0, 0, 0, 48]],
	"larkcross": [[72, 76, 79, 74, 0, 77, 76, 72], [48, 55, 0, 50, 0, 53, 0, 48]],
}

# The first four beats after rain replace the next opening, never an
# extra phrase. A glass drop and its reed answer at the landing, a lower
# descent at the southern crossing. In mist, strings answer from below.
const AFTER_RAIN := {
	"bellwater": [76, 69, 74, 65],
	"lowmere": [72, 67, 69, 62],
}
# Bracken's reed clears a fifth, drops behind the ridge, then resolves
# on string. Larkcross answers a short high bell first on wood, then air.
# Each pair selects a shared instrument and MIDI pitch. Zero is a rest.
const AFTER_MIST := {
	"bracken": [[1, 62], [1, 69], [0, 0], [0, 55]],
	"larkcross": [[2, 84], [0, 55], [0, 0], [1, 64]],
}
enum Opening { IDLE, ARMED, WAITING, PLAYING }
var _opening := Opening.IDLE

var _parts: Array[AudioStreamPlayer] = []
var _samples: Array[AudioStreamWAV] = []
var _pcm := PackedByteArray()
var _index := 0
var _music := false
var _region := ""
var _weather := "clear"
var _night := false
var _wait := 3.0
var _beat := 0
var _answer := false
var _duck := 1.0
var _hold := 0.0
var _level := Vector2.ZERO
var _color := 1.0


func _ready() -> void:
	for i in 2:
		var part := AudioStreamPlayer.new()
		add_child(part)
		_parts.append(part)
	set_process(_music and not _region.is_empty())


func set_music_enabled(on: bool) -> void:
	_music = on
	if not on:
		_silence()
	set_process(on and not _region.is_empty())


func set_scene(region: String, minute: float, weather: String) -> void:
	if not AIRS.has(region) or not is_finite(minute):
		stop_all()
		return
	if region != _region:
		# Let an outgoing note decay naturally. Repeated boundary crossings
		# cannot pile up downbeats or restart the score on each snapshot.
		_opening = Opening.IDLE
		_region = region
		_beat = 0
		_wait = maxf(3.0, _wait)
	if Atmosphere.WEATHERS.has(weather):
		_weather = weather
		if _music and (AFTER_RAIN.has(region) or AFTER_MIST.has(region)):
			var hills := AFTER_MIST.has(region)
			if weather == ("mist" if hills else "rain"):
				_opening = Opening.ARMED
			elif hills and weather != "clear":
				_opening = Opening.IDLE
			elif _opening == Opening.ARMED:
				_opening = Opening.WAITING
	_night = Atmosphere.sun_direction(fposmod(minute, 1440.0)).y < -0.1
	set_process(_music)


func impact_cue(_kind: String, _amount: int, _local_target: bool) -> void:
	combat_focus(1.0)


## Local combat gets a rest before the next note. Nearby voices can
## soften a phrase briefly without pushing its next beat off time.
func combat_focus(strength: float) -> void:
	if not _music or _region.is_empty() or not is_finite(strength) or strength <= 0.0 or strength > 1.0:
		return
	var target := 1.0 - 0.64 * strength * strength
	if target > _duck:
		return
	_hold = 0.45 * strength
	_duck = target
	if strength == 1.0:
		_wait = maxf(_wait, 2.0)
	_volume()


func _process(delta: float) -> void:
	if not _music or _region.is_empty():
		return
	if _samples.size() < INSTRUMENTS.size():
		_bake()
	var dt := minf(0.25, delta)
	_hold = maxf(_hold - dt, 0.0)
	if _hold == 0.0:
		_duck = move_toward(_duck, 1.0, dt * 0.65)
	var target := 0.74 if _night else 1.0
	match _weather:
		"mist": target *= 0.66
		"rain": target *= 0.82
		"cloudy": target *= 0.9
	_color = move_toward(_color, target, dt * 0.25)
	# Keep fractional timing at normal frame rates. A stalled frame or a
	# late instrument bank must not rush the next note into a playing tail.
	_wait = maxf(-1.0 / 24.0, _wait - dt)
	if _wait <= 0.0 and _samples.size() == INSTRUMENTS.size():
		_step()
	_volume()


func _step() -> void:
	var air: Array = AIRS[_region]
	var slot := (_beat + (4 if _answer else 0)) % 8
	var lead: int = air[0][slot]
	var bass: int = air[1][slot]
	var glass := _region in ["starwell", "hollow", "larkcross"]
	var instrument := 2 if glass else 1
	var span := 1.72
	match _weather:
		"cloudy":
			span = 1.93
			if not glass and _beat % 2 == 1:
				instrument = 0
		"mist":
			span = 2.24
			if _beat % 2 == 1:
				lead = 0
		"rain":
			span = 1.55 if _beat % 2 == 0 else 1.86
			if not glass:
				instrument = 0
	if _beat == 0 and _opening == Opening.WAITING:
		_opening = Opening.PLAYING
	var gain := 0.026
	if _opening == Opening.PLAYING:
		bass = 0
		gain = 0.018
		if AFTER_MIST.has(_region):
			var pair: Array = AFTER_MIST[_region][_beat]
			instrument = pair[0]
			lead = pair[1]
			if _night and _beat < 2 and lead > 0 and instrument != 0:
				lead -= 5
			if instrument == 0:
				bass = lead
				lead = 0
		else:
			var note: int = AFTER_RAIN[_region][_beat]
			if _beat % 2 == 0:
				lead = note
				instrument = 1 if _night else 2
			elif _weather == "mist":
				lead = 0
				bass = note - 12
			else:
				lead = note
				instrument = 1
		if _beat == 3:
			_opening = Opening.IDLE
	if _region == "hollow":
		gain *= pow(0.64, slot % 4)
		if lead > 0:
			span = maxf(span, 0.08 + LENGTH[2] * pow(2.0, (ROOT[2] - lead) / 12.0))
	_note(0, instrument, lead, gain)
	_note(1, 0, bass, 0.022)
	_beat += 1
	if _beat == 8:
		_beat = 0
		_answer = not _answer
		_wait = 74.0 if _night else 52.0
	else:
		_wait += span


func _note(part: int, instrument: int, midi: int, gain: float) -> void:
	var player := _parts[part]
	if midi == 0 or player.playing:
		return
	_level[part] = gain
	player.stream = _samples[instrument]
	player.pitch_scale = pow(2.0, (midi - ROOT[instrument]) / 12.0)
	player.volume_linear = gain * _color * _duck
	player.play()


func _volume() -> void:
	for i in _parts.size():
		var gain := _level[i] * _color * _duck
		if _parts[i].playing and absf(_parts[i].volume_linear - gain) > 0.00004:
			_parts[i].volume_linear = gain


# Render no more than one small block per frame. A shift of biome or
# weather only changes note selection, never allocates a new instrument.
func _bake() -> void:
	var voice := _samples.size()
	var frames := int(RATE * LENGTH[voice])
	if _index == 0:
		_pcm.resize(2 * frames)
	var hz := 440.0 * pow(2.0, (ROOT[voice] - 69.0) / 12.0)
	var end := mini(frames, _index + 768)
	for i in range(_index, end):
		var t := float(i) / RATE
		var phase := TAU * hz * t
		var sample: float
		match voice:
			0:
				var edge := 0.32 * sin(2.003 * phase) + 0.16 * sin(3.009 * phase)
				sample = (sin(phase) + edge * exp(-5.3 * t)) * exp(-3.6 * t) * smoothstep(0.0, 0.012, t)
			1:
				phase += 0.15 * sin(28.7 * t) * smoothstep(0.0, 0.53, t)
				var air := sin(phase) + 0.16 * sin(3.0 * phase) + 0.08 * sin(2.0 * phase)
				sample = air * smoothstep(0.0, 0.17, t) * (1.0 - smoothstep(0.46, 1.10, t))
			_:
				var ring := sin(phase) + 0.29 * sin(2.012 * phase) + 0.12 * sin(3.17 * phase)
				sample = ring * exp(-2.85 * t) * smoothstep(0.0, 0.036, t)
		var edge_out := smoothstep(0.0, 0.1, (frames - i - 1) / float(RATE))
		_pcm.encode_s16(i * 2, int(sample * edge_out * 20000.0))
	_index = end
	if end == frames:
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = RATE
		wav.data = _pcm
		_samples.append(wav)
		_pcm = PackedByteArray()
		_index = 0


func _silence() -> bool:
	var active := false
	for part in _parts:
		if part.playing:
			active = true
			part.stop()
	_wait = 3.0
	_opening = Opening.IDLE
	_beat = 0
	_duck = 1.0
	_hold = 0.0
	return active


func stop_all() -> bool:
	_region = ""
	set_process(false)
	return _silence()


func _exit_tree() -> void:
	stop_all()
