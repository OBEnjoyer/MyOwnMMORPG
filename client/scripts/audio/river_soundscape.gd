extends Node
## Feed accepted local positions and server clock/weather to set_listener().
## Sound gates the whole scene. The optional score also requires Music.
## stop_all() detaches the listener until a fresh world update.

const Bank := preload("res://scripts/audio/river_bank.gd")
const MILL := Vector2(15.55, -3.6)
const DUCK := 0.63
const VOICES := 5
const DETAIL := 3
const MUSIC := 4

var _bank := Bank.new()
var _voices: Array[AudioStreamPlayer] = []
var _rng := RandomNumberGenerator.new()
var _enabled := false
var _music := false
var _joined := false
var _location := Vector2.ZERO
var _minute := 0.0
var _weather := "clear"
var _outside := 0.0
var _river := 0.0
var _deck := 0.0
var _landing := 0.0
var _mill := 0.0
var _day := 0.0
var _mist := 0.0
var _rain := 0.0
var _wet := 0.0
var _wind := 0.0
var _hold := 0.0
var _duck := 1.0
var _attack := Vector3.ZERO
var _elapsed := 0.0
var _detail_wait := 1.4
var _phrase_wait := 4.0
var _detail := ""
var _phrase_gain := 0.0


func _ready() -> void:
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	set_process(_enabled and _joined)


func set_listener(tile: Vector2, minute: float, weather: String) -> void:
	if not tile.is_finite() or not is_finite(minute):
		stop_all()
		return
	_location = tile
	_minute = fposmod(minute, Atmosphere.DAY_MINUTES)
	if Atmosphere.WEATHERS.has(weather):
		_weather = weather
	if not _joined:
		_joined = true
		_climate(1.0)
		_wet = _rain
	set_process(_enabled)


func set_enabled(on: bool) -> void:
	_enabled = on
	if not on:
		_silence()
	set_process(on and _joined)


func set_music_enabled(on: bool) -> void:
	_music = on
	if not on and not _voices.is_empty():
		_voices[MUSIC].stop()
		_phrase_gain = 0.0


func impact_cue(kind: String, amount: int, _local_target: bool) -> void:
	if kind not in ["quick", "power", "spark", "ward", "hurt"]:
		return
	if amount < 0 or (amount == 0) != (kind == "ward"):
		return
	combat_focus(1.0)


## Use CombatSfx.combat_focus instead of the flat legacy impact_cue.
## A quieter observer cannot deepen or prolong a local duck.
func combat_focus(strength: float) -> void:
	if not _enabled or not _joined or _voices.is_empty():
		return
	if not is_finite(strength) or strength <= 0.0 or strength > 1.0:
		return
	var target := 1.0 - (1.0 - DUCK) * strength
	if target > _duck:
		return
	_duck = target
	_hold = 0.36 * strength
	if strength == 1.0:
		_phrase_wait = maxf(_phrase_wait, 5.0)
	_mix(0.0)


func _climate(k: float) -> void:
	var w: Dictionary = Atmosphere.WEATHERS[_weather]
	_rain = lerpf(_rain, w.rain, k)
	_mist = lerpf(_mist, 1.0 if _weather == "mist" else 0.0, k)
	_wind = lerpf(_wind, clampf(w.drift / 0.007, 0.0, 1.0), k)
	_day = lerpf(_day, smoothstep(-0.18, 0.12, Atmosphere.sun_direction(_minute).y), k)


func _process(delta: float) -> void:
	if not _enabled or not _joined:
		return
	var dt := minf(delta, 0.1)
	_elapsed += dt
	_climate(1.0 - exp(-dt * 0.25))
	# The patter dies before the wood dries.
	_wet = maxf(_rain, _wet - dt / 42.0)
	_hold = maxf(0.0, _hold - dt)
	if _hold == 0.0:
		_duck = move_toward(_duck, 1.0, (1.0 - DUCK) * dt / 0.7)
	var tile := Vector2i(_location.round())
	var outside := Grid.in_bounds(tile) and Grid.region_of(tile) != "hollow"
	var channel := 1.0 - smoothstep(1.3, 7.0, absf(_location.x - Grid.RIVER_X))
	var north := _location.distance_to(Vector2(Grid.BRIDGE))
	var south := _location.distance_to(Vector2(Grid.SOUTH_BRIDGE))
	var k := 1.0 - exp(-dt * 8.0)
	_outside = lerpf(_outside, 1.0 if outside else 0.0, k)
	_river = lerpf(_river, channel if outside else 0.0, k)
	_deck = lerpf(_deck, 1.0 - smoothstep(0.65, 2.4, minf(north, south)), k)
	_landing = lerpf(_landing, 1.0 - smoothstep(1.5, 5.5, north), k)
	_mill = lerpf(_mill, 1.0 - smoothstep(4.0, 13.0, _location.distance_to(MILL)), k)
	if outside:
		_bank.prepare(_music and north < 6.0)
	_detail_wait -= dt
	_phrase_wait -= dt
	_mix(dt)


func _mix(dt: float) -> void:
	# Wind breaks at the channel. Keep movement and weather independent
	# of camera rotation, client FPS and the number of nearby villagers.
	var gust := 0.55 + 0.29 * sin(_elapsed * 1.17) + 0.15 * sin(_elapsed * 2.33)
	var current := 0.89 + 0.10 * sin(_elapsed * 1.78 + sin(_elapsed))
	var air := (0.56 + 0.44 * _day) * (1.0 - 0.65 * _mist)
	_bed(0, dt, 0.047 * _river * current * (1.0 - 0.22 * _mist))
	_bed(1, dt, 0.03 * _outside * _rain)
	_bed(2, dt, 0.034 * _outside * (1.0 - 0.8 * _deck) * gust * air * _wind * (1.0 - 0.6 * _rain))
	if _river < 0.001:
		_voices[DETAIL].stop()
		_voices[MUSIC].stop()
		_phrase_gain = 0.0
		return
	_play_detail()
	_play_phrase(dt)


# Avoid redundant calls into the audio thread for tiny envelope changes.
func _gain(voice: AudioStreamPlayer, gain: float) -> void:
	if not voice.playing or absf(voice.volume_linear - gain) > 0.00004:
		voice.volume_linear = gain


func _bed(index: int, dt: float, gain: float) -> void:
	var voice := _voices[index]
	if gain < 0.00003:
		if voice.playing:
			voice.stop()
		_attack[index] = 0.0
		return
	var id: String = Bank.LOOPS[index]
	if not _bank.streams.has(id):
		return
	# A stream can finish baking after its spatial gain has already risen.
	if not voice.playing:
		voice.stream = _bank.streams[id]
		voice.volume_linear = 0.0
		voice.play(_rng.randf() * voice.stream.get_length())
	_attack[index] = minf(1.0, _attack[index] + dt * 4.0)
	_gain(voice, gain * _duck * smoothstep(0.0, 1.0, _attack[index]))
	if index == 0:
		var pitch := 0.92 + 0.08 * _river - 0.16 * _mist
		if absf(voice.pitch_scale - pitch) > 0.002:
			voice.pitch_scale = pitch


func _play_detail() -> void:
	var voice := _voices[DETAIL]
	if not voice.playing and _detail_wait <= 0.0 and _hold == 0.0 and _bank.streams.has("rope"):
		if _rng.randf() < _deck * _wet * 0.85:
			_detail = "drop"
		elif _rng.randf() < _mill * 0.7:
			_detail = "wheel"
		elif _rng.randf() < _landing * 0.55:
			_detail = "rope"
		else:
			_detail = "ripple"
		_detail_wait = _rng.randf_range(1.9, 6.5)
		if _detail == "drop":
			_detail_wait = _rng.randf_range(0.26, 1.6)
		voice.stream = _bank.streams[_detail]
		voice.pitch_scale = _rng.randf_range(0.91, 1.08)
		if _detail == "drop":
			voice.pitch_scale *= 1.0 - 0.24 * _wet
		voice.volume_linear = 0.0
		voice.play()
	if voice.playing:
		var reach := _river
		match _detail:
			"drop": reach = _deck * _wet
			"rope": reach = _landing
			"wheel": reach = _mill
		_gain(voice, 0.041 * reach * _duck * (1.0 - 0.42 * _mist))


func _play_phrase(dt: float) -> void:
	var voice := _voices[MUSIC]
	if not _music or not _bank.streams.has("phrase"):
		return
	var twilight := minf(absf(_minute - Atmosphere.SUNRISE), absf(_minute - Atmosphere.SUNSET))
	if not voice.playing and twilight <= 45.0 and _landing > 0.5 and _phrase_wait <= 0.0:
		_phrase_wait = 110.0
		_phrase_gain = 0.0
		voice.stream = _bank.streams.phrase
		voice.volume_linear = 0.0
		voice.play()
	if voice.playing:
		_phrase_gain = move_toward(_phrase_gain, _landing, dt * 1.5)
		_gain(voice, 0.052 * _phrase_gain * _duck * _duck * (1.0 - 0.38 * _mist))
		if _phrase_gain == 0.0 and _landing < 0.01:
			voice.stop()


func _silence() -> bool:
	var active := false
	for voice in _voices:
		if voice.playing:
			active = true
			voice.stop()
	_hold = 0.0
	_duck = 1.0
	_attack = Vector3.ZERO
	_outside = 0.0
	_river = 0.0
	_landing = 0.0
	_deck = 0.0
	_mill = 0.0
	_phrase_gain = 0.0
	_detail_wait = 1.4
	return active


func stop_all() -> bool:
	_joined = false
	set_process(false)
	return _silence()


func _exit_tree() -> void:
	stop_all()
