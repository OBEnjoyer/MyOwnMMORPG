extends Node
## Local gathering only. observe() follows accepted snapshots. Motion can
## mark work, never a reward. No timers or playback loops survive a job.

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


func set_enabled(on: bool) -> void:
	_enabled = on
	if not on:
		_quiet()


func _quiet() -> bool:
	var active := _work.playing or _result.playing
	_work.stop()
	_result.stop()
	return active


func stop_all() -> bool:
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
		var success: bool = me.action == "idle" and _elapsed + gap >= _steps and _confirmed(events)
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
		_last_contact = -1.0
		# Skip past markers on a late join, even if the scene redraws.
		_last_motion = elapsed * 0.25 if elapsed > 1 else -1.0
		_tugged = _last_motion >= steps * 0.25 * 0.675
		if _skill == "foraging" and elapsed > 1:
			_contacts = floori((_last_motion - 0.36) / (TAU / 4.4)) + 1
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
	sync_motion(view._work_id, view._activity_time, contact, tension)


func sync_motion(target: String, seconds: float, contact := false, tension := -1.0) -> void:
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
		var index := floori((seconds - 0.36) / (TAU / 4.4))
		if index >= _contacts and index < 3:
			_contacts = index + 1
			_play(_work, "pluck", -25.0 - index)


func _play(voice: AudioStreamPlayer, cue: String, db: float, squeeze := 1.0) -> void:
	if not _enabled or not is_inside_tree():
		return
	if not _bank.has(cue):
		_bank[cue] = synthesize(cue)
	var take := (int(_last.get(cue, 0)) + _rng.randi_range(1, 3)) % 4
	_last[cue] = take
	voice.stream = _bank[cue]
	voice.pitch_scale = float(PITCH.get(_item, 1.0)) * (0.964 + take * 0.024)
	if cue == "cast":
		# The bead lands at 0.62 seconds, regardless of the fish species.
		voice.pitch_scale = (0.988 + take * 0.008) / squeeze
	voice.volume_db = db - _rng.randf_range(0.0, 1.35)
	voice.play()


static func synthesize(cue: String) -> AudioStreamWAV:
	if not LENGTH.has(cue):
		return null
	var noise := RandomNumberGenerator.new()
	noise.seed = hash(cue)
	var smooth := 0.56
	var sample: Callable
	match cue:
		"wood", "split":
			var split := cue == "split"
			sample = func(t: float, n: float) -> float:
				var u := maxf(0.0, t - 0.043)
				var knock := sin(TAU * 174.0 * t) + 0.38 * sin(TAU * 461.0 * t)
				var fibre := (0.68 + 0.32 * sin(190.0 * t)) * n
				var crack := sin(TAU * 307.0 * u) * exp(-24.0 * u) if split else 0.0
				return (knock + fibre) * exp(-33.0 * t) + crack * 0.67
		"stone", "chips":
			var chips := cue == "chips"
			sample = func(t: float, n: float) -> float:
				var u := maxf(0.0, t - 0.077)
				var seam := (sin(TAU * 653.0 * t) + 0.34 * sin(TAU * 1472.0 * t)) * exp(-18.0 * t)
				var grit := sin(TAU * 945.0 * u) * exp(-25.0 * u) if chips else 0.0
				return 0.56 * seam + n * exp(-63.0 * t) + 0.39 * grit
		"pluck", "bundle", "release":
			var brush := cue == "bundle"
			var snap := cue == "pluck"
			smooth = 0.76 if cue == "release" else 0.27
			sample = func(t: float, n: float) -> float:
				var cloth := smoothstep(0.0, 0.018, t) * exp(-26.0 * t)
				if brush:
					cloth += smoothstep(0.06, 0.1, t) * exp(-24.0 * maxf(0.0, t - 0.1))
				var stem := 0.24 * sin(TAU * 612.0 * t) * exp(-45.0 * t) if snap else 0.0
				return n * cloth + stem
		"cast":
			# A line unspools, then the float touches the water.
			sample = func(t: float, n: float) -> float:
				var u := maxf(0.0, t - 0.26)
				var line := n * smoothstep(0.0, 0.09, t) * (1.0 - smoothstep(0.13, 0.23, t))
				return line + 0.54 * sin(TAU * (483.0 + 1950.0 * u) * u) * exp(-46.0 * u)
		"taut":
			sample = func(t: float, n: float) -> float:
				var thread := sin(TAU * (296.0 + 372.0 * t) * t)
				return (thread * 0.37 + n) * (0.66 + 0.34 * sin(139.0 * t)) * exp(-13.0 * t)
		"catch":
			smooth = 0.74
			sample = func(t: float, n: float) -> float:
				var u := maxf(t - 0.094, 0.0)
				var splash := n * (exp(-15.0 * t) + 0.58 * smoothstep(0.0, 0.03, u) * exp(-11.0 * u))
				var bead := sin(TAU * (429.0 + 760.0 * u) * u) * exp(-19.0 * u)
				return splash + 0.26 * bead + 0.4 * sin(TAU * 152.0 * t) * exp(-28.0 * t)
	return Sfx._to_wav(Sfx._render(LENGTH[cue], sample, noise, smooth))
