extends Node
## Local gathering only. observe() follows accepted snapshots. Motion can
## mark work, never a reward. No timers or playback loops survive a job.

const Render := preload("res://scripts/audio/gather_render.gd")
const LEAF_CYCLE := TAU / 4.4
const FIRST := {"woodcutting": "wood", "mining": "stone", "foraging": "pluck", "fishing": "cast"}
const FINISH := {"woodcutting": "split", "mining": "chips", "foraging": "bundle", "fishing": "catch"}
const PITCH := {"wood": 1.0, "willow": 0.92, "rowan": 1.08, "yew": 0.84,
	"ore": 1.0, "tin": 1.12, "sunstone": 1.19, "shale": 0.81,
	"fish": 1.0, "perch": 0.97, "dace": 1.08, "eel": 0.9,
	"herbs": 1.0, "sage": 0.95, "heather": 1.08, "myrtle": 0.91}
const LENGTH := {"wood": 0.18, "stone": 0.26, "pluck": 0.17, "cast": 0.33, "taut": 0.23,
	"split": 0.21, "chips": 0.28, "bundle": 0.24, "catch": 0.36, "release": 0.14}

var _work := AudioStreamPlayer.new()
var _result := AudioStreamPlayer.new()
var _enabled := false
var _bank := {}
var _remaining := LENGTH.keys()
var _render: Render
var _rng := RandomNumberGenerator.new()
var _last := {}
var _tick := -1
var _owner := ""
var _id := ""
var _skill := ""
var _item := ""
var _steps := 0
var _elapsed := 0
var _last_motion := -1.0
var _last_contact := -1.0
var _contacts := 0
var _tugged := false


func _ready() -> void:
	add_child(_work)
	add_child(_result)
	set_process(false)


func set_enabled(on: bool) -> void:
	_enabled = on
	set_process(on and _tick >= 0 and not _remaining.is_empty())
	if not on:
		_quiet()


func _quiet() -> bool:
	var active := _work.playing or _result.playing
	_work.stop()
	_result.stop()
	return active


func stop_all() -> bool:
	set_process(false)
	_render = null
	_tick = -1
	_owner = ""
	_id = ""
	return _quiet()


func _exit_tree() -> void:
	stop_all()


## Call immediately after WorldState.apply. Return the confirmed item so
## the existing gain loop can omit its generic splash/rustle for this tick.
func observe(state: WorldState, events: Array) -> String:
	if not state.has_state or state.local_player().is_empty():
		stop_all()
		return ""
	var first := events.any(func(e: Dictionary) -> bool: return e.type == "first_state")
	if first or state.you != _owner:
		stop_all()
		_owner = state.you
	if state.tick <= _tick:
		return ""
	var gap := state.tick - _tick
	_tick = state.tick
	set_process(_enabled and not _remaining.is_empty())
	var me := state.local_player()
	var job: Dictionary = me.get("gather", {})
	var target: String = job.get("id", "")
	var skill: String = job.get("skill", "")
	var resource: Dictionary = state.nodes.get(target, state.activities.get(target, {}))
	var item: String = resource.get("item", "")
	var steps := int(job.get("steps", 0))
	var elapsed := int(job.get("elapsed", 0))
	var working: bool = me.action == "gather" and not target.is_empty() and FINISH.has(skill) \
		and resource.get("skill") == skill and not item.is_empty() and resource.get("ready", false) \
		and steps > 0 and elapsed >= 0 and elapsed <= steps
	if _id != "":
		if working and target == _id and skill == _skill and item == _item \
				and steps == _steps and elapsed >= _elapsed:
			_elapsed = elapsed
			return ""
		_work.stop()
		# New WorldState rows always carry the winning resource or an empty
		# string. A different worker can deplete the same site on this tick.
		# Only clients predating that field rely on the three deltas alone.
		var winner: bool = not me.has("harvest_id") or me.harvest_id == _id
		var success: bool = winner and me.action == "idle" and _elapsed + gap >= _steps and _confirmed(events)
		_id = ""
		if success:
			_play(_result, FINISH[_skill], -22.0)
			return _item
		if not working and _last_motion > 0.0:
			_play(_work, "release", -29.0)
	if working:
		_id = target
		_skill = skill
		_item = item
		_elapsed = elapsed
		_steps = steps
		_contacts = 0
		# Render the first contact before less urgent sounds.
		if _enabled and not _bank.has(FIRST[skill]):
			_render = Render.new(FIRST[skill], LENGTH[FIRST[skill]])
		_last_contact = -1.0
		# Skip past markers on a late join, even if the scene redraws.
		_last_motion = elapsed * 0.25 if elapsed > 1 else -1.0
		_tugged = _last_motion >= steps * 0.25 * 0.675
	return ""


func _confirmed(events: Array) -> bool:
	var spent := false
	var gain := false
	var progress := false
	for e: Dictionary in events:
		match e.type:
			"node_depleted", "activity_spent": spent = spent or e.id == _id
			"inventory_changed": gain = gain or (e.item == _item and e.delta > 0)
			"xp_changed": progress = progress or (e.skill == _skill and e.delta > 0)
	return spent and gain and progress


## Pass the same contact flag used to nudge the resource. Do not consume twice.
func sync_view(view: CharacterView, contact := false) -> void:
	if not view.is_local or view.player_name != _owner or view.action != "gather" or view.is_moving():
		return
	var tension := -1.0
	if _skill == "fishing" and view.has_method("line_tension"):
		tension = float(view.call("line_tension"))
	# The older standing reach and the kneel have the same cycle, but
	# the kneeling wrist closes later, just before the 45% pull.
	var kneeling := false
	if _skill == "foraging":
		var pose: Variant = view.get("_stance")
		kneeling = pose is Dictionary and pose.get("sink", 0.0) > 0.30
	sync_motion(view._work_id, view._activity_time, contact, tension, kneeling)


func sync_motion(target: String, seconds: float, contact := false, tension := -1.0,
		kneeling := false) -> void:
	if _id == "" or _id != target or not is_finite(seconds) or seconds < 0.0 or seconds < _last_motion:
		return
	var previous := _last_motion
	_last_motion = seconds
	var duration := _steps * 0.25
	if seconds >= duration:
		return
	if _skill in ["woodcutting", "mining"]:
		if contact and seconds - _last_contact >= 0.42:
			_last_contact = seconds
			_contacts += 1
			var trim := minf(2.5, (_contacts - 1) * 0.8)
			_play(_work, "wood" if _skill == "woodcutting" else "stone", -23.0 - trim)
	elif _skill == "fishing":
		# MOTION-02: the line also straightens during the cast. The bite
		# begins at 66% and rises through half tension by 67.5%.
		var progress := seconds / duration
		var loaded := tension >= 0.5 if tension >= 0.0 else progress >= 0.675
		var squeeze := clampf(duration / 1.6, 0.35, 1.0)
		if not _tugged and loaded and progress >= 0.66 and progress < 0.78:
			_tugged = true
			_play(_work, "taut", -26.0)
		elif previous < 0.36 * squeeze and seconds >= 0.36 * squeeze and seconds < 0.62 * squeeze:
			_play(_work, "cast", -24.0, squeeze)
	elif _skill == "foraging":
		var grasp := 0.43 * LEAF_CYCLE if kneeling else 0.36
		var index := floori((seconds - grasp) / LEAF_CYCLE)
		var marker := index * LEAF_CYCLE + grasp
		if index >= _contacts and index < 3 and previous < marker and seconds - marker < 0.15:
			_contacts = index + 1
			_play(_work, "pluck", -25.0 - index)


func _play(voice: AudioStreamPlayer, cue: String, db: float, squeeze := 1.0) -> void:
	if not _enabled or not is_inside_tree():
		return
	if not _bank.has(cue):
		# A late join or very early interruption may beat preparation.
		var render := _render if _render != null and _render.cue == cue else Render.new(cue, LENGTH[cue])
		_cache(render, render.advance(Sfx.RATE * 2))
	var take := (int(_last.get(cue, 0)) + _rng.randi_range(1, 3)) % 4
	_last[cue] = take
	voice.stream = _bank[cue]
	voice.pitch_scale = float(PITCH.get(_item, 1.0)) * (0.964 + take * 0.024)
	if cue == "cast":
		# The bead lands at 0.62 seconds, regardless of the fish species.
		voice.pitch_scale = (0.988 + take * 0.008) / squeeze
	voice.volume_db = db - _rng.randf_range(0.0, 1.35)
	voice.play()


func _process(_delta: float) -> void:
	if not _enabled or _tick < 0 or _remaining.is_empty():
		set_process(false)
		return
	if _render == null:
		var cue: String = _remaining.front()
		_render = Render.new(cue, LENGTH[cue])
	# Encoding is cheaper than the oscillator pass.
	var wav := _render.advance(1216 if _render.sampling() else 4096)
	if wav != null:
		_cache(_render, wav)


func _cache(render: Render, wav: AudioStreamWAV) -> void:
	_bank[render.cue] = wav
	_remaining.erase(render.cue)
	if render == _render:
		_render = null
	if _remaining.is_empty():
		set_process(false)


static func synthesize(cue: String) -> AudioStreamWAV:
	if not LENGTH.has(cue):
		return null
	return Render.new(cue, LENGTH[cue]).advance(Sfx.RATE * 2)
