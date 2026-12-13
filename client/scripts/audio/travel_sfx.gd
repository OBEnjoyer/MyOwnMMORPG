extends Node
## Observe accepted snapshots after _sync_characters(). The view owns stride
## and interpolation. An intent, idle pose or teleport never makes a step.
const RANGE := 8.0
const RATE := 12000
const FRAMES := 1800
const BLOCK := 600
const MATERIALS := ["earth", "timber", "sedge", "stone", "hollow"]
const MAX_PEERS := 6

class Track:
	var view: CharacterView
	var tile: Vector2i
	var phase: float
	var position: Vector2
	var moving := false
	var take := 0

	func reset(actor: CharacterView) -> void:
		view = actor
		tile = actor.tile
		phase = actor._stride
		position = Vector2(actor.position.x, actor.position.z)
		moving = false


# A soft heel, a shorter toe scuff and a material response. Preserve filter
# and noise state between blocks so the waveform is independent of frame rate.
class Bake:
	var material: String
	var noise := RandomNumberGenerator.new()
	var pcm := PackedByteArray()
	var low := 0.0
	var cursor := 0

	func _init(key: String) -> void:
		material = key
		noise.seed = hash(material)
		pcm.resize(FRAMES * 2)

	func advance() -> AudioStreamWAV:
		var limit := mini(cursor + BLOCK, FRAMES)
		for i in range(cursor, limit):
			var t := float(i) / RATE
			var n := noise.randf_range(-1.0, 1.0)
			low = lerpf(low, n, 0.32)
			var toe := maxf(0.0, t - 0.042)
			var scuff := smoothstep(0.0, 0.013, toe) * exp(-38.0 * toe)
			var heel := sin(TAU * (115.0 - 290.0 * t) * t) * exp(-54.0 * t)
			var sample := 0.42 * heel + 0.28 * low * exp(-33.0 * t)
			match material:
				"timber":
					sample += (0.48 * sin(TAU * 212.0 * t) + 0.18 * sin(TAU * 511.0 * t)) * exp(-32.0 * t)
				"sedge":
					sample += (0.65 * low + 0.16 * sin(TAU * (340.0 + 940.0 * toe) * toe)) * scuff
				"stone", "hollow":
					sample += (0.4 * n + 0.29 * sin(TAU * 743.0 * t)) * exp(-84.0 * t)
					if material == "hollow":
						sample += 0.19 * sin(TAU * 363.0 * toe) * scuff
				_:
					sample += (0.2 * n + 0.34 * low) * scuff
			var taper := smoothstep(0.0, 0.004, t) * smoothstep(0.0, 220.0, FRAMES - 1 - i)
			pcm.encode_s16(2 * i, int(21000.0 * sample * taper))
		cursor = limit
		if cursor < FRAMES:
			return null
		var clip := AudioStreamWAV.new()
		clip.format = AudioStreamWAV.FORMAT_16_BITS
		clip.mix_rate = RATE
		clip.data = pcm
		return clip


var _bake: Bake
var _enabled := false
var _tracks := {}
var _listener: CharacterView
var _tick := -1
var _weather := "clear"
var _voices: Array[AudioStreamPlayer] = []
var _bank := {}
var _rng := RandomNumberGenerator.new()
var _duck := 0.0


func _ready() -> void:
	process_priority = 10 # after CharacterView
	for i in 3:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	set_process(false)


func set_enabled(on: bool) -> void:
	_enabled = on
	if not on:
		stop_all()


func observe(state: WorldState, characters: Dictionary) -> void:
	if not _enabled:
		return
	var local: CharacterView = characters.get(state.you)
	if not state.has_state or not is_instance_valid(local) or state.local_player().is_empty():
		stop_all()
		return
	if local != _listener:
		stop_all()
		_listener = local
	if state.tick <= _tick:
		return
	_tick = state.tick
	_weather = state.world.get("weather", "clear")
	# Keep only the nearest few actors, with two tiles of interpolation margin.
	var nearby: Array[CharacterView] = [local]
	for key: String in state.players:
		var actor: CharacterView = characters.get(key)
		if not is_instance_valid(actor) or actor == local:
			continue
		var d := actor.tile.distance_squared_to(local.tile)
		if d > (RANGE + 2.0) * (RANGE + 2.0):
			continue
		var at := 1
		while at < nearby.size() and nearby[at].tile.distance_squared_to(local.tile) <= d:
			at += 1
		if at <= MAX_PEERS:
			nearby.insert(at, actor)
			if nearby.size() > MAX_PEERS + 1:
				nearby.pop_back()
	var current := {}
	for actor in nearby:
		var p: Dictionary = state.players.get(actor.player_name, {})
		if p.is_empty() or actor.tile != Vector2i(p.x, p.y):
			continue
		var track: Track = _tracks.get(actor.player_name)
		if track == null or track.view != actor:
			track = Track.new()
			track.reset(actor)
		elif actor.tile != track.tile:
			# A run can advance two cardinal tiles, also around a corner.
			var shift := (actor.tile - track.tile).abs()
			track.reset(actor)
			track.moving = shift.x + shift.y <= (2 if p.get("running", false) else 1)
		current[actor.player_name] = track
	_tracks = current
	set_process(true)


func impact_cue(_kind: String, _amount: int, _local_target: bool) -> void:
	combat_focus(1.0)


## Keep the listener's gait readable through other villagers' encounters.
func combat_focus(strength: float) -> void:
	if strength == 1.0 and _enabled and _tick >= 0:
		_duck = 0.45
		set_process(true)
		for voice in _voices:
			if voice.playing:
				voice.volume_db = minf(voice.volume_db, -38.0)


func _process(delta: float) -> void:
	if not _enabled or not is_instance_valid(_listener):
		stop_all()
		return
	_duck = maxf(0.0, _duck - delta)
	var ear := Vector2(_listener.position.x, _listener.position.z)
	if _bank.size() < MATERIALS.size():
		_prepare(ear)
	var moving := false
	for key: String in _tracks:
		var track: Track = _tracks[key]
		if track.moving:
			_follow(track, ear)
			moving = moving or track.moving
	if _bank.size() == MATERIALS.size() and not moving and _duck <= 0.0:
		set_process(false)


func _prepare(ear: Vector2) -> void:
	# The next sole can land on a different surface before the current
	# material finishes. Use only the accepted segment for preparation.
	# Actual playback still requires a measured stride crossing in _follow.
	var track: Track = _tracks.get(_listener.player_name)
	if track != null and track.moving:
		var cycle := 3.38 if _listener.running else 2.45
		var distance := fposmod(PI * 0.5 - track.phase, PI) * cycle / TAU
		var next := track.position.move_toward(Vector2(track.tile), distance)
		var needed := surface(next, _weather)
		if not _bank.has(needed) and (_bake == null or _bake.material != needed):
			_bake = Bake.new(needed)
	if _bake == null:
		var key := surface(ear, _weather)
		if _bank.has(key):
			for material: String in MATERIALS:
				if not _bank.has(material):
					key = material
					break
		_bake = Bake.new(key)
	var clip := _bake.advance()
	if clip != null:
		_bank[_bake.material] = clip
		_bake = null


func _follow(track: Track, ear: Vector2) -> void:
	var view := track.view
	if not is_instance_valid(view) or view.tile != track.tile:
		track.moving = false
		return
	var here := Vector2(view.position.x, view.position.z)
	var advance := here.distance_to(track.position)
	var phase := view._stride
	var before := track.phase
	track.phase = phase
	track.position = here
	track.moving = here.distance_squared_to(Vector2(track.tile)) > 0.000001
	# The returning foot lifts with positive cos(phase), opposite on the
	# left. Each sign change is one plant, including the wrap through zero.
	if advance < 0.00001 or advance > 1.0 or fposmod(phase - before, TAU) > PI:
		return
	if (cos(before) > 0.0) == (cos(phase) > 0.0):
		return
	var distance := here.distance_to(ear)
	if distance >= RANGE:
		return
	_contact(track, here, distance, cos(phase) < 0.0)


func _contact(track: Track, here: Vector2, distance: float, right: bool) -> void:
	var local := track.view == _listener
	var voice := _voices[0]
	if not local:
		voice = _voices[1] if not _voices[1].playing else _voices[2]
		if voice.playing:
			return # leave both decays alone in a crowd
	var material := surface(here, _weather)
	if not _bank.has(material):
		return # cold arrival on another surface: never queue a late step
	track.take = (track.take + _rng.randi_range(1, 3)) % 4
	voice.stream = _bank[material]
	var wet := _weather == "rain" and material != "hollow"
	voice.pitch_scale = (0.955 + track.take * 0.03) * (0.94 if wet else 1.0)
	var db := -25.5 if track.view.running else -27.5
	if not local:
		db -= 5.0 + 0.85 * distance * distance
	db -= 8.0 * smoothstep(0.0, 0.35, _duck)
	db -= 0.8 if right else 0.0
	voice.volume_db = db - _rng.randf_range(0.0, 1.1)
	voice.play()


static func surface(at: Vector2, weather: String) -> String:
	# Buildings.bridge has a 2.9 by 1.4 m deck, wider than the river tile.
	if absf(at.x - Grid.RIVER_X) <= 1.45 and minf(absf(at.y - Grid.BRIDGE.y),
			absf(at.y - Grid.SOUTH_BRIDGE.y)) <= 0.7:
		return "timber"
	var region := Grid.region_of(Vector2i(at.round()))
	if region == "hollow":
		return "hollow"
	if region in ["larkcross", "starwell"]:
		return "stone"
	return "sedge" if region == "lowmere" or weather == "rain" else "earth"


func stop_all() -> bool:
	var active := false
	for voice in _voices:
		active = active or voice.playing
		voice.stop()
	_bake = null
	_listener = null
	_tick = -1
	_tracks.clear()
	_duck = 0.0
	set_process(false)
	return active


func _exit_tree() -> void:
	stop_all()
