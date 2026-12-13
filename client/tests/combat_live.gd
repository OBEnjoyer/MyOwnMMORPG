extends SceneTree
## Real server check that a duel is fought from the playfield alone: the
## creature is engaged and struck with pointer clicks (Shift for Power,
## Ctrl for Spark) and warded with Space. No panel button is pressed.
## Every confirmed contact must reach impact_cue exactly once, in order,
## and raise a splash. Needs a DEV-039 server on a new loopback save:
##   godot --headless --path client --script res://tests/combat_live.gd -- --url=ws://127.0.0.1:8797/ws --name=Fern

const MovePlan := preload("res://scripts/combat/move_plan.gd")

var scene
var state: WorldState
var stage := "join"
var tick := -1
var deadline := 0
var seen := []        # [kind, amount, local] for every server contact, by tick|index
var seen_keys := {}
var cues := []
var splashed := 0
var clicks := {"quick": 0, "power": 0, "spark": 0, "ward": 0}
var finals := 0
var wards := 0
var walking := false


func _initialize() -> void:
	var config := ClientConfig.from_args(OS.get_cmdline_user_args())
	if not config.url.begins_with("ws://127.0.0.1:") or config.url == ClientConfig.DEFAULT_URL:
		_fail("use an isolated loopback village with a new database")
		return
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = config
	root.add_child(scene)
	current_scene = scene
	state = scene.state
	deadline = Time.get_ticks_msec() + 180000
	await process_frame
	scene.net.server_error.connect(func(code: String, detail: String) -> void: print("server says: ", code, " ", detail))
	scene.combat.impact_cue.connect(func(kind: String, amount: int, local: bool) -> void: cues.append([kind, amount, local]))
	scene.combat.impact.connect(func(_i: Dictionary) -> void: splashed += 1)
	for id: String in scene.combat.buttons:
		scene.combat.buttons[id].pressed.connect(func() -> void: _fail("a panel button was pressed"))


func _fail(message: String) -> void:
	printerr("FAIL ", stage, " ", message)
	quit(1)


func _click(at: Vector2, shift := false, ctrl := false) -> void:
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.shift_pressed = shift
		e.ctrl_pressed = ctrl
		scene._unhandled_input(e)


func _space() -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_SPACE
	e.pressed = true
	scene._unhandled_input(e)


## Screen point of the creature, or null when it is not in view.
func _creature_point(id: String) -> Variant:
	var model = scene.monster_views.get(id)
	if model == null:
		return null
	var cam: Camera3D = scene.rig.camera
	var p: Vector3 = model.aim_point()
	if cam.is_position_behind(p):
		return null
	var at := cam.unproject_position(p)
	return at if root.get_visible_rect().grow(-20).has_point(at) and scene._pick_monster(at) == id else null


func _record() -> void:
	for hit: Dictionary in state.impacts:
		var key := "%d|%d" % [hit.tick, hit.index]
		if seen_keys.has(key):
			continue
		seen_keys[key] = true
		seen.append([hit.kind, 0 if hit.kind == "ward" else hit.amount, hit.player == state.you and hit.kind in ["hurt", "ward"]])
		if hit.final:
			finals += 1
		if hit.kind == "ward":
			wards += 1


func _process(_delta: float) -> bool:
	if scene == null:
		return false
	if Time.get_ticks_msec() >= deadline:
		_fail("timed out")
		return false
	if not state.has_state or tick == state.tick:
		return false
	tick = state.tick
	_record()
	if cues != seen:
		_fail("cues %s differ from server contacts %s" % [cues, seen])
		return false
	if stage == "join":
		if not state.monsters.has("glimmer") or state.xp.get("attack", -1) != 0:
			_fail("requires a fresh character and a DEV-039 server")
			return false
		stage = "glimmer"
		return false
	var m: Dictionary = state.monsters[stage]
	if m.phase == "rest":
		if finals < 1 or wards < 1:
			_fail("victory without a confirmed final strike and a ward (%d finals, %d wards)" % [finals, wards])
			return false
		print("Victory %s by clicks %s, %d contacts, %d splashes, xp %s" % [stage, clicks, seen.size(), splashed, state.xp])
		if stage == "glimmer":
			stage = "mire"
			finals = 0
			wards = 0
			walking = false
			return false
		if splashed != seen.size() or scene.splats.live_count() == 0 and splashed == 0:
			_fail("splashes %d for %d contacts" % [splashed, seen.size()])
			return false
		print("PASS two fights from the playfield, %d contacts matched cues and splashes" % seen.size())
		quit(0)
		return false
	if m.phase == "ready":
		var at: Variant = _creature_point(stage)
		if at != null:
			_click(at)   # click the creature to approach and engage it
		elif not walking:
			walking = true
			scene._request_move(Vector2i(m.x - 1, m.y))   # as a ground click would
		return false
	if m.phase != "duel" or m.opponent != state.you:
		return false
	var at: Variant = _creature_point(stage)
	if at == null:
		return false
	if m.recovery > 0:
		return false
	if MovePlan.ward_open(m):
		_space()
		clicks.ward += 1
		return false
	# Pick the strongest move that still leaves time to Ward, as the icons show.
	var icons: Dictionary = scene.combat.buttons
	for id: String in ["power", "spark", "quick"]:
		if not icons[id].risky and not icons[id].disabled:
			_click(at, id == "power", id == "spark")
			clicks[id] += 1
			break
	return false
