extends Sfx
## Inherits Sound, the Master bus and quit path. The detailed impact
## path aligns with the rig. impact_cue remains available for direct use.

## Full local emphasis during the windup and on contact. Observers only
## lower the soundscape when a voice actually plays, scaled by proximity.
signal combat_focus(strength: float)
## Connect location-dependent layers' stop_all before their next observation.
signal listener_returned

const Render := preload("res://scripts/audio/pcm_render.gd")
const TAKES := 4
const VOICES := 4
const MAX_PENDING := 16
const EARSHOT := 8.0
const DETACHED := Vector2i(-1, -1)
# First pass starts with the two replies that can arrive without a windup.
const LENGTH := {"ward": 0.32, "hurt": 0.22, "quick": 0.14, "power": 0.26, "spark": 0.36}
# Sampling in blocks of 640 frames, then packing 2048 at a time.
# The overlap test checks all five counts against actual render deadlines.
const BLOCKS := {"quick": 7, "hurt": 11, "ward": 16, "power": 12, "spark": 17}
# Even four coincident peaks at maximum gain sum to less than 0.64.
const TRIM_DB := {"quick": -18.0, "power": -16.0, "ward": -18.0, "spark": -19.0, "hurt": -17.0}

var _spatial := false
var _ear := DETACHED
var _listener_tick := -1
var _bake: Render
var _priority: Render
var _warming := false
var _next := 0
var _tick := -1
var _index := -1
var _barrier := 0.0
var _pending: Array[Dictionary] = []
var _impacts: Array[AudioStreamPlayer] = []
var _bank := {}
var _previous := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	super()
	set_process(false)
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_impacts.append(voice)


## Opt in by feeding the accepted local tile before Encounter.consume_impacts.
## Keep direct and pre-integration callers at their original levels.
func set_listener(tile: Vector2i) -> void:
	_spatial = true
	_ear = tile if Grid.in_bounds(tile) else DETACHED


## Call after WorldState.apply, before refreshing ambience or consuming hits.
## On defeat the player is already home, but the last hit is still at the duel.
## Clear only older contacts. The current packet still plays in server order.
func observe_listener(state: WorldState) -> void:
	var me := state.local_player()
	if not state.has_state or me.is_empty():
		stop_all()
		return
	if state.tick <= _listener_tick:
		return
	_listener_tick = state.tick
	set_listener(Vector2i(me.x, me.y))
	# The isolated pre-encounter client has no impacts property.
	var hits: Variant = state.get("impacts")
	if not hits is Array:
		return
	for hit: Dictionary in hits:
		if hit.tick == state.tick and hit.player == state.you and hit.kind == "hurt" and hit.final:
			_clear_impacts()
			listener_returned.emit()
			return


func _reach(source: Vector2i) -> float:
	if _ear == DETACHED or not Grid.in_bounds(source):
		return 0.0
	var distance := _ear.distance_to(source)
	if distance >= EARSHOT:
		return 0.0
	# The cave mouth muffles the outside world in either direction.
	var crossing := (Grid.region_of(_ear) == "hollow") != (Grid.region_of(source) == "hollow")
	return (0.19 if crossing else 0.56) * (1.0 - smoothstep(1.0, EARSHOT, distance))


## Connect Encounter.impact here instead of also connecting impact_cue.
## The server resolves the hit. Encounter supplies any animation delay.
## Keep ticks independent, but preserve splash order within a tick.
func confirmed_impact(info: Dictionary) -> void:
	if not enabled or not is_inside_tree():
		return
	var tick: int = info.get("tick", -1)
	var index: int = info.get("index", -1)
	var kind: String = info.get("kind", "")
	var amount: int = info.get("amount", -1)
	var wait: float = info.get("contact", 0.0)
	if tick < 0 or tick < _listener_tick or tick < _tick or index < 0 or index >= 32 or not LENGTH.has(kind):
		return
	if not is_finite(wait) or wait < 0.0 or wait > 0.5 or amount < 0 or (amount == 0) != (kind == "ward"):
		return
	if tick != _tick:
		_tick = tick
		_index = -1
		_barrier = 0.0
	if index <= _index:
		return
	_index = index
	_barrier = maxf(_barrier, wait)
	var mine: bool = info.get("mine", false)
	var local_target := mine and kind in ["hurt", "ward"]
	# Keep splash order even when the preceding contact was out of range.
	var source := DETACHED
	var reach := 1.0
	if _spatial and not mine:
		source = Vector2i(info.get("x", -1), info.get("y", -1))
		reach = _reach(source)
		if reach == 0.0:
			return
	if _barrier == 0.0:
		_play_impact(kind, amount, local_target, reach)
		return
	# Two server batches can overlap. Keep room for a local pair.
	if _pending.size() >= (MAX_PENDING if mine else MAX_PENDING - 2):
		return
	_pending.append({"left": _barrier, "kind": kind, "amount": amount, "local": local_target,
		"source": source, "windup": _barrier})
	set_process(true)
	if mine:
		combat_focus.emit(1.0)


## Optional, idempotent on each accepted state. Build one of each cue
## before the next set of variations. No work before Sound is enabled.
func prepare_contacts() -> void:
	if enabled and not _warming and _bank.size() < LENGTH.size() * TAKES:
		_warming = true
		set_process(true)


func _prepare_block() -> void:
	var kinds := LENGTH.keys()
	if _bake == null:
		while _next < TAKES * kinds.size():
			var kind: String = kinds[_next % kinds.size()]
			var take := floori(float(_next) / kinds.size())
			_next += 1
			if not _bank.has(kind + str(take)):
				_bake = _renderer(kind, take)
				break
	if _bake != null and (_bank.has(_bake.cue) or _advance_clip(_bake)):
		_bake = null
	_warming = _bake != null or _next < TAKES * kinds.size()


func _advance_clip(clip: Render) -> bool:
	var wav := clip.advance(640 if clip.sampling() else 2048)
	if wav == null:
		return false
	_bank[clip.cue] = wav
	return true


# Only accepted contacts can interrupt the background order. Keep at
# most one additional renderer, and resume an in-progress take if possible.
func _next_contact(contacts: Array[Dictionary]) -> Render:
	# Consecutive voices of the same kind cannot share an articulation.
	# Two suffice even if a third source comes into range mid-frame.
	var seen := {}
	for hit in contacts:
		var kind: String = hit.kind
		var take := 1 if _previous.get(kind, -1) == 0 else 0
		if seen.has(kind):
			take = 1 - take
		seen[kind] = true
		var key := kind + str(take)
		if not _bank.has(key):
			return _bake if _bake != null and _bake.cue == key else _renderer(kind, take)
	return null


# Mirror the two observer slots in _play_impact. Extra observers stay
# queued in case someone leaves earshot, but cannot displace local work.
func _preparation_order() -> Array[Dictionary]:
	if _pending.size() <= VOICES:
		return _pending
	var contacts: Array[Dictionary] = []
	var observers := 0
	for hit in _pending:
		if hit.source != DETACHED:
			if observers >= VOICES - 2 or _reach(hit.source) == 0.0:
				continue
			observers += 1
		contacts.append(hit)
		if contacts.size() == VOICES:
			break
	return contacts


func _prepare_windup(delta: float) -> void:
	var contacts := _preparation_order()
	if contacts.is_empty():
		_prepare_block()
		return
	var blocks := 0
	for hit in contacts:
		blocks += int(BLOCKS[hit.kind])
	# Leave room for the next frame to drop to 24 fps. Never spend more
	# than one guard's worth of work, even after a stalled frame.
	var windup: float = contacts[0].windup
	var dt := maxf(delta, 0.001)
	var frames := maxf(1.0, ceilf((windup - maxf(dt, 1.0 / 24.0)) / dt - 0.00001))
	var budget := clampi(ceili(blocks / frames), 1, 16)
	for block in budget:
		if _priority == null:
			_priority = _next_contact(contacts)
		if _priority == null:
			if block == 0:
				_prepare_block()
			return
		if _advance_clip(_priority):
			if _priority == _bake:
				_bake = null
			_priority = null


func _process(delta: float) -> void:
	_barrier = maxf(0.0, _barrier - delta)
	var keep := 0
	for hit: Dictionary in _pending:
		hit.left -= delta
		if hit.left <= 0.0:
			# A runner may have left earshot during the windup.
			var reach := 1.0 if hit.source == DETACHED else _reach(hit.source)
			if reach > 0.0:
				_play_impact(hit.kind, hit.amount, hit.local, reach)
		else:
			_pending[keep] = hit
			keep += 1
	var dispatched := keep < _pending.size()
	_pending.resize(keep)
	if keep == 0:
		_priority = null
	if _warming:
		if keep > 0:
			_prepare_windup(delta)
		elif not dispatched:
			# Aim for both immediate replies within one server tick. Return
			# to one block per frame as soon as the two samples are ready.
			var budget := clampi(ceili(delta * 110.0), 1, 5)
			for block in budget:
				_prepare_block()
				if not _warming or (_bank.has("ward0") and _bank.has("hurt0")):
					break
	if keep == 0 and not _warming:
		set_process(false)


func impact_cue(kind: String, amount: int, local_target: bool) -> void:
	if not enabled or not is_inside_tree() or not LENGTH.has(kind):
		return
	# A confirmed guard is a block with no HP lost.
	if amount < 0 or (amount == 0) != (kind == "ward"):
		return

	_play_impact(kind, amount, local_target, 1.0)


func _play_impact(kind: String, amount: int, local_target: bool, reach: float) -> void:
	# A crowd can use the last two voices. Keep a local strike and reply free.
	# Discard overflow instead of cutting a tail or queuing stale impacts.
	var first := 0 if local_target else (2 if reach < 1.0 else 1)
	for i in range(first, VOICES):
		var voice := _impacts[i]
		if voice.playing:
			continue
		var take: int
		if _previous.has(kind):
			take = (int(_previous[kind]) + _rng.randi_range(1, TAKES - 1)) % TAKES
		else:
			take = _rng.randi_range(0, TAKES - 1)
		if _warming:
			# Prefer an available articulation to a synchronous cache miss.
			for offset in TAKES:
				var ready := (take + offset) % TAKES
				if _bank.has(kind + str(ready)) and ready != _previous.get(kind, -1):
					take = ready
					break
		_previous[kind] = take
		var key := kind + str(take)
		if not _bank.has(key):
			_bank[key] = synthesize(kind, take)
		var weight := clampf(float(amount) / 12.0, 0.0, 1.0)
		voice.stream = _bank[key]
		voice.pitch_scale = _rng.randf_range(0.985, 1.015) - 0.04 * weight
		var gain: float = TRIM_DB[kind] + weight * 2.0
		voice.volume_db = minf(-15.0, gain + (1.0 if local_target else 0.0)) + linear_to_db(reach)
		voice.play()
		combat_focus.emit(reach)
		return


func _clear_impacts() -> bool:
	_pending.clear()
	_priority = null
	_barrier = 0.0
	set_process(_warming)
	var sounding := false
	for voice in _impacts:
		if voice.playing:
			sounding = true
			voice.stop()
	return sounding


func stop_all() -> bool:
	_ear = DETACHED
	_listener_tick = -1
	_bake = null
	_next = 0
	_warming = false
	_tick = -1
	_index = -1
	var sounding := super()
	return _clear_impacts() or sounding


func _exit_tree() -> void:
	stop_all()


## Four original articulations per material. Vary contact point, resonance,
## grain and the time between layers. The shared renderer fades both edges.
static func synthesize(kind: String, take: int) -> AudioStreamWAV:
	if not LENGTH.has(kind) or take < 0 or take >= TAKES:
		return null
	return _renderer(kind, take).advance(Sfx.RATE * 2)


static func _renderer(kind: String, take: int) -> Render:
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
	return Render.new(kind + str(take), LENGTH[kind], sample, damp, hash(kind) + take)
