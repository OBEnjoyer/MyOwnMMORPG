extends SceneTree
## MOTION-02 standalone pose check for chopping, mining and fishing.
##   godot --headless --audio-driver Dummy --path client --script res://tests/gather_check.gd
## Drives CharacterView as main.gd does (set_server_state, set_work with the
## server's steps and elapsed ticks) and measures joints in the villager's
## own space, +Z facing the work. No server, no rewards.

const DT := 1.0 / 60.0
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		push_error("FAIL " + detail)
		failures += 1
	else:
		print("  ok  ", detail)


func _worker(name: String, tile: Vector2i, kind: String) -> CharacterView:
	var v := CharacterView.new()
	root.add_child(v)
	v.setup(name, false, tile)
	v.set_process(false)
	v.gather_target = v.position + Vector3(0, 0, 1.0)
	v.gather_kind = kind
	for i in 30:
		v._process(DT)   # standing idle first
	return v


func _start(v: CharacterView, id: String, steps: int, elapsed := 0) -> void:
	v.set_server_state(v.tile, "gather")
	v.set_work({"id": id, "steps": steps, "elapsed": elapsed}, "")


func _at(v: CharacterView, bone: String) -> Vector3:
	var rig := v._rig
	return v.to_local(rig.global_transform * rig.get_bone_global_pose(rig.find_bone(bone)).origin)


## The tool head (axe blade or pick point) in the villager's space.
func _head(v: CharacterView) -> Vector3:
	var rig := v._rig
	var prop: Node3D = v._props[v.gather_kind]
	var tip: Node3D = prop.get_child(1)
	return v.to_local(rig.global_transform * rig.get_bone_global_pose(rig.find_bone("WristR")) * prop.transform * tip.transform.origin)


func _yaw(v: CharacterView, bone: String) -> float:
	return v._rig.get_bone_pose_rotation(v._rig.find_bone(bone)).get_euler().y


## Advance to a phase of the current swing.
func _to_phase(v: CharacterView, phase: float) -> void:
	var guard := 0
	while v._stroke_phase(v._activity_time) < phase - 0.001 or v._stroke_phase(v._activity_time) > phase + 0.03:
		v._process(DT)
		guard += 1
		if guard > 600:
			return


func _run() -> void:
	_strokes("tree")
	_strokes("rock")
	_timing()
	_completion_and_repeat()
	_gear_finish()
	_interruption()
	_fishing()
	_observers()
	if failures == 0:
		print("PASS gathering motion: chop, mine, fish, timing, finish, repeat, interrupt, observers (%d checks)" % checks)
	else:
		print("FAIL gathering motion: %d of %d checks" % [failures, checks])
	quit(0 if failures == 0 else 1)


func _strokes(kind: String) -> void:
	var v := _worker("Fern", Grid.SPAWN, kind)
	var idle_hand := _at(v, "WristR")
	_start(v, "n1", 16)
	var jump := 0.0
	var last := idle_hand
	for i in 24:
		v._process(DT)
		jump = maxf(jump, _at(v, "WristR").distance_to(last))
		last = _at(v, "WristR")
	_check(v._props[kind].visible, "%s: the tool comes out" % kind)
	_check(jump < 0.08, "%s: idle settles into the work without a snap (%.3f m a frame)" % [kind, jump])
	_check(_at(v, "AnkleL").z - _at(v, "AnkleR").z > 0.2, "%s: a working stance with the lead foot forward" % kind)

	# Anticipation, lift, contact, recoil, pull free.
	_to_phase(v, 0.0)
	var rest_pelvis := _at(v, "Pelvis")
	_to_phase(v, 0.10)
	_check(_at(v, "Pelvis").y < rest_pelvis.y - 0.005, "%s: a small dip before the lift" % kind)
	_to_phase(v, 0.46)
	var top := _head(v)
	var top_pelvis := _at(v, "Pelvis")
	var top_hip := _yaw(v, "Pelvis")
	var top_chest := _yaw(v, "Chest")
	_check(top.y > _at(v, "ArmR").y, "%s: the tool rises above the shoulder (%.2f)" % [kind, top.y])
	_check(top_pelvis.z < rest_pelvis.z - 0.02, "%s: weight rocks onto the back foot at the top" % kind)
	_to_phase(v, 0.56)
	var lead_hip := absf(_yaw(v, "Pelvis") - top_hip)
	var lead_chest := absf(_yaw(v, "Chest") - top_chest)
	if kind == "tree":
		_check(lead_hip > 0.08 and lead_hip > lead_chest * 0.5, "tree: the hips turn into the cut ahead of the shoulders (%.2f hips, %.2f chest)" % [lead_hip, lead_chest])
	var impacts := 0
	v.consume_impact()
	for i in 12:
		v._process(DT)
		impacts += 1 if v.consume_impact() else 0
	_check(impacts == 1, "%s: one contact reported at %.2f of the cycle" % [kind, GatherMotion.CONTACT])
	_to_phase(v, 0.66)
	var hit := _head(v)
	var hit_pelvis := _at(v, "Pelvis")
	_check(hit.y < top.y - 0.4 and hit.z > 0.3, "%s: the head drives down and forward to the work (y %.2f -> %.2f, z %.2f)" % [kind, top.y, hit.y, hit.z])
	_check(hit_pelvis.z > top_pelvis.z + 0.06, "%s: weight transfers forward into contact (%.3f m)" % [kind, hit_pelvis.z - top_pelvis.z])
	_to_phase(v, 0.74)
	_check(_head(v).y > hit.y + 0.005, "%s: the tool rebounds off the work" % kind)
	if kind == "rock":
		_check(hit_pelvis.y < rest_pelvis.y - 0.06, "rock: the knees fold into the blow (%.3f m)" % (rest_pelvis.y - hit_pelvis.y))

	# Feet stay put across whole cycles; the wrap from one stroke to the next is seamless.
	var lowest := 9.0
	var rear := 0.0
	jump = 0.0
	last = _at(v, "WristR")
	for i in roundi(v._stroke_period() * 2.0 / DT):
		v._process(DT)
		lowest = minf(lowest, minf(_at(v, "AnkleL").y, _at(v, "AnkleR").y))
		rear = maxf(rear, _at(v, "AnkleR").y)
		var ph := v._stroke_phase(v._activity_time)
		if ph > 0.9 or ph < 0.1:   # around the join between one swing and the next
			jump = maxf(jump, _at(v, "WristR").distance_to(last))
		last = _at(v, "WristR")
	_check(lowest > 0.065 and rear < 0.12, "%s: both feet stay planted (lowest %.3f, rear highest %.3f)" % [kind, lowest, rear])
	_check(jump < 0.12, "%s: strokes join without a snap (%.3f m a frame)" % [kind, jump])
	for i in v._rig.get_bone_count():
		if not v._rig.get_bone_global_pose(i).is_finite():
			_check(false, "%s: joint %d finite" % [kind, i])
	v.free()


func _timing() -> void:
	# Higher skill shortens the server window; the stroke keeps its pace and
	# simply happens fewer times. Contacts never outrun the window.
	for kind: String in ["tree", "rock"]:
		var v := _worker("Moss", Grid.SPAWN, kind)
		for steps: int in [20, 16, 12, 8, 6, 4]:
			_start(v, "w%d" % steps, steps)
			v._activity_time = 0.0
			v._impact_index = -1
			var span := steps * 0.25
			var pace := v.stroke_pace()
			var count := 0
			var last_at := 0.0
			var t := 0.0
			while t < span - 0.0001:
				v._process(DT)
				t += DT
				if v.consume_impact():
					count += 1
					last_at = t
			var expected := maxi(1, roundi(span / (1.33 if kind == "tree" else 1.54)))
			_check(count == expected and last_at < span, "%s %d ticks: %d contact(s) in %.2f s, the last at %.2f s" % [kind, steps, count, span, last_at])
			_check(pace > 0.95 and pace < 1.6, "%s %d ticks: each swing takes %.2f s, never a slowed or sped-up recording" % [kind, steps, pace])
			v.set_server_state(v.tile, "idle")
			v.set_work({}, "")
			for i in 60:
				v._process(DT)
		v.free()


func _completion_and_repeat() -> void:
	var v := _worker("Pip", Grid.SPAWN, "tree")
	_start(v, "a1", 8)
	for i in roundi(2.0 / DT):
		v._process(DT)
	var working := _at(v, "WristR")
	# The server completes the harvest: idle, no work, and the tree goes
	# unready in the same snapshot (main confirms it, MOTION-14).
	v.set_server_state(v.tile, "idle")
	v.set_work({}, "")
	v.confirm_harvest(true)
	v._process(DT)
	_check(v._props.tree.visible, "finish: the axe stays in hand while the harvest settles")
	for i in roundi(0.45 / DT):
		v._process(DT)
	var resting := _at(v, "WristR")
	_check(resting.y > working.y - 0.25 and v._stance.has("foot_l"), "finish: the body straightens with the feet still planted")
	_check(v.idle_gesture == "", "finish: no idle gesture interrupts the settle")
	for i in roundi(GatherMotion.FINISH / DT):
		v._process(DT)
	_check(not v._props.tree.visible and not v._stance.has("foot_r"), "finish: then the axe is put away and the stance released")
	# Repeat on the next tree: a fresh cycle from its first frame.
	v.gather_target = v.position + Vector3(1.0, 0, 0)
	_start(v, "a2", 8)
	var first := -1.0
	var t := 0.0
	for i in roundi(1.6 / DT):
		v._process(DT)
		t += DT
		if v.consume_impact() and first < 0.0:
			first = t
	_check(absf(first - GatherMotion.CONTACT * v.stroke_pace()) < 0.05, "repeat: the next tree's first contact comes on its own cycle (%.2f s)" % first)
	_check(absf(v.rotation.y - PI * 0.5) < 0.2, "repeat: the villager turns to face the new tree")
	v.free()


## MOTION-13: a staff carrier finishing a harvest never holds the axe and
## the staff in one hand; the tool goes as the staff comes back.
func _gear_finish() -> void:
	var v := _worker("Ash", Grid.SPAWN, "tree")
	var gear := GearView.new()
	gear.attach(v)
	gear.apply({"hand": "reed_staff"})
	for i in 30:
		gear._process(DT)
		v._process(DT)
	_start(v, "g1", 8)
	for i in roundi(2.0 / DT):
		gear._process(DT)
		v._process(DT)
	var staff: Node3D = gear._pieces["reed_staff"]
	_check(v._props.tree.visible and not staff.visible, "gear: chopping with the staff slung")
	v.set_server_state(v.tile, "idle")
	v.set_work({}, "")
	v.confirm_harvest(true)   # confirmed, yet the staff carrier still skips the settle
	var both := false
	var worst := 0.0
	var last := _at(v, "WristR")
	for i in roundi(1.0 / DT):
		gear._process(DT)
		v._process(DT)
		both = both or (v._props.tree.visible and staff.visible)
		worst = maxf(worst, _at(v, "WristR").distance_to(last))
		last = _at(v, "WristR")
	_check(not both, "gear: the axe and the staff are never in the hand together")
	_check(staff.visible and v.carry == "reed_staff", "gear: the staff is back in hand")
	_check(worst < 0.08, "gear: back to the staff carry without a pop (worst %.3f m a frame)" % worst)
	gear.free()
	v.free()


func _interruption() -> void:
	var v := _worker("Wren", Grid.SPAWN, "rock")
	_start(v, "r1", 16)
	for i in roundi(0.6 / DT):
		v._process(DT)   # mid-lift
	v.set_server_state(v.tile + Vector2i(1, 0), "walk")
	v.set_work({}, "")
	v._process(DT)
	_check(not v._props.rock.visible, "interrupt: the pick is put away at once")
	_check(v._finish_time > GatherMotion.FINISH, "interrupt: walking off early is not a finished harvest")
	for i in 10:
		v._process(DT)
	_check(v.is_moving() and _at(v, "WristR").y < 1.1, "interrupt: the arms drop into the stride (hand y %.2f)" % _at(v, "WristR").y)
	for i in 60:
		v._process(DT)
	v.set_server_state(v.tile, "idle")
	for i in 90:
		v._process(DT)
	var knee := v._rig.get_bone_pose_rotation(v._rig.find_bone("KneeR")).get_angle()
	_check(knee < 0.02 and not v._stance.has("foot_r"), "interrupt: standing again straightens the knees (%.3f)" % knee)
	v.free()


func _fishing() -> void:
	var v := _worker("Oak", Grid.SPAWN, "fish")
	_start(v, "f1", 16)   # 4 s window
	var span := 4.0
	var start_tip := v.rod_tip()
	var back := start_tip
	var fwd := start_tip
	var high_float := -9.0
	var t := 0.0
	while t < 0.7:
		v._process(DT)
		t += DT
		if t > 0.2 and t < 0.3:
			back = v.rod_tip()
		if t > 0.36 and t < 0.42:
			fwd = v.rod_tip()
		high_float = maxf(high_float, v._float.position.y)
	_check(back.z < start_tip.z - 0.05 and back.y > start_tip.y, "fish: the rod is drawn back over the shoulder (z %.2f -> %.2f)" % [start_tip.z, back.z])
	_check(fwd.z > back.z + 0.15, "fish: then whipped forward into the cast (z %.2f)" % fwd.z)
	_check(high_float > v._float.position.y + 0.15, "fish: the float flies in an arc")
	while t < 0.6 * span:
		v._process(DT)
		t += DT
	var wait_tip := v.rod_tip()
	var wait_float := v._float.position
	_check(v.line_tension() < 0.1 and v.line_sag() > 0.04, "fish: waiting, the line hangs slack (tension %.2f, sag %.3f m)" % [v.line_tension(), v.line_sag()])
	_check(_at(v, "Pelvis").z < 0.01, "fish: waiting with the weight back")
	while t < (GatherMotion.BITE + 0.035) * span:
		v._process(DT)
		t += DT
	_check(v.line_tension() > 0.9 and v.line_sag() < 0.01, "fish: on the bite the line pulls taut first (tension %.2f)" % v.line_tension())
	_check(v._float.position.y < wait_float.y - 0.025, "fish: the float is dragged down")
	_check(v.rod_tip().distance_to(wait_tip) < 0.08, "fish: the rod has not responded yet (%.3f m)" % v.rod_tip().distance_to(wait_tip))
	while t < (GatherMotion.SET + 0.04) * span:
		v._process(DT)
		t += DT
	_check(v.rod_tip().y > wait_tip.y + 0.1, "fish: then the rod is set, the tip lifting (%.2f -> %.2f)" % [wait_tip.y, v.rod_tip().y])
	_check(_at(v, "Pelvis").z < -0.02, "fish: setting the hook leans the weight back")
	var reel_start := v._float.position.distance_to(v.rod_tip())
	var crank_low := 9.0
	var crank_high := -9.0
	while t < 0.95 * span:
		v._process(DT)
		t += DT
		crank_low = minf(crank_low, _at(v, "WristL").y)
		crank_high = maxf(crank_high, _at(v, "WristL").y)
	_check(v._float.position.distance_to(v.rod_tip()) < reel_start - 0.3, "fish: reeling draws the float in")
	_check(crank_high - crank_low > 0.03, "fish: the free hand turns the reel (%.3f m)" % (crank_high - crank_low))
	while t < span - 0.02:
		v._process(DT)
		t += DT
	var landed := v.rod_tip()
	v.set_server_state(v.tile, "idle")
	v.set_work({}, "")
	v.confirm_harvest(true)   # the pool goes unready: a catch
	for i in roundi(0.4 / DT):
		v._process(DT)
	_check(v._props.fish.visible and not v._float.visible, "fish: the catch is landed, the rod held a moment")
	_check(v.rod_tip().y > 1.4, "fish: the rod is raised with the catch (tip %.2f, was %.2f)" % [v.rod_tip().y, landed.y])
	v.free()

	# A short, high-level window compresses the cast; it still lands before the bite.
	for steps: int in [4, 6, 8]:
		var w := _worker("Fen%d" % steps, Grid.SPAWN, "fish")
		_start(w, "f%d" % steps, steps)
		var s := steps * 0.25
		var tt := 0.0
		while tt < GatherMotion.BITE * s - 0.02:
			w._process(DT)
			tt += DT
		var flown := w._float.position.distance_to(w.to_local(w.gather_target))
		_check(flown < 0.35, "fish %d ticks: the cast has landed before the bite (%.2f m from the water)" % [steps, flown])
		w.free()


func _observers() -> void:
	# A villager who arrives mid-work sees the same pose as the one who
	# watched from the start, from the server's elapsed ticks.
	for kind: String in ["tree", "fish"]:
		var a := _worker("Ash", Grid.SPAWN, kind)
		var b := _worker("Bee", Grid.SPAWN + Vector2i(0, 3), kind)
		_start(a, "o1", 16)
		for i in roundi(2.0 / DT):
			a._process(DT)
		_start(b, "o1", 16, 8)   # joins at tick 8 (2.0 s)
		for i in roundi(0.5 / DT):
			a._process(DT)
			b._process(DT)
		var gap := _at(a, "WristR").distance_to(_at(b, "WristR"))
		_check(gap < 0.04, "%s: a late observer matches the worker's pose (%.3f m)" % [kind, gap])
		a.free()
		b.free()
