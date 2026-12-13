extends SceneTree
## MOTION-01 standalone pose check for combat motion. Headless, no server.
##   godot --headless --path client --script res://tests/motion_check.gd
## Drives CharacterView the way main.gd does (set_server_state, set_technique,
## guarding) and measures joints in the villager's own space (+Z faces the foe).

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


func _fighter(name: String, tile: Vector2i) -> CharacterView:
	var v := CharacterView.new()
	root.add_child(v)
	v.setup(name, true, tile)
	v.set_process(false)
	v.gather_target = v.position + Vector3(0, 0, 1.0)   # the foe is straight ahead
	v.set_server_state(tile, "duel")
	return v


func _at(v: CharacterView, bone: String) -> Vector3:
	var rig := v._rig
	return v.to_local(rig.global_transform * rig.get_bone_global_pose(rig.find_bone(bone)).origin)


func _step(v: CharacterView, seconds: float, gear: GearView = null) -> void:
	for i in roundi(seconds / DT):
		if gear:
			gear._process(DT)
		v._process(DT)


## Run a move for `seconds` after it was confirmed.
func _move(v: CharacterView, id: String, seconds: float, gear: GearView = null) -> void:
	v._recovery = 0
	v.set_technique(id, 2)
	_step(v, seconds, gear)


func _settle(v: CharacterView, gear: GearView = null) -> void:
	v.set_technique("", 0)
	_step(v, 1.6, gear)


func _run() -> void:
	var v := _fighter("Fern", Grid.SPAWN)
	_step(v, 1.0)
	_check(v.rotation.y == 0.0 or absf(v.rotation.y) < 0.01, "faces the foe")

	# Stance.
	var ankle_r := _at(v, "AnkleR")
	var ankle_l := _at(v, "AnkleL")
	var ready_pelvis := _at(v, "Pelvis")
	var ready_hand := _at(v, "WristR")
	_check(ankle_l.z - ankle_r.z > 0.18, "staggered stance, left foot leading (%.2f m)" % (ankle_l.z - ankle_r.z))
	_check(absf(ankle_r.y - 0.09) < 0.035 and absf(ankle_l.y - 0.09) < 0.035, "both feet on the ground in stance (%.3f, %.3f)" % [ankle_r.y, ankle_l.y])
	_check(_at(v, "WristR").y > 1.05 and _at(v, "WristL").y > 1.05, "hands up in a guard (%.2f, %.2f)" % [_at(v, "WristR").y, _at(v, "WristL").y])

	# Quick: weight drives forward and the rear hand extends at contact.
	v._recovery = 0
	v.set_technique("quick", 2)
	var rear_before := _at(v, "AnkleR")
	var worst_jump := 0.0
	var last := _at(v, "WristR")
	for i in roundi(CombatMotion.CONTACT.quick / DT):
		v._process(DT)
		var now := _at(v, "WristR")
		worst_jump = maxf(worst_jump, now.distance_to(last))
		last = now
	var quick_hand := _at(v, "WristR")
	var quick_pelvis := _at(v, "Pelvis")
	_check(quick_hand.z > 0.42 and quick_hand.y > 1.05 and quick_hand.y < 1.6, "Quick reaches out at contact (z %.2f, y %.2f)" % [quick_hand.z, quick_hand.y])
	_check(quick_pelvis.z - ready_pelvis.z > 0.07, "Quick shifts weight forward (%.3f m)" % (quick_pelvis.z - ready_pelvis.z))
	_check(_at(v, "AnkleR").distance_to(rear_before) < 0.06, "the rear foot stays planted during Quick (%.3f m)" % _at(v, "AnkleR").distance_to(rear_before))
	_check(worst_jump < 0.2, "Quick stays continuous at punch speed, under 12 m/s (%.3f m a frame)" % worst_jump)
	_step(v, CombatMotion.LENGTH.quick - CombatMotion.CONTACT.quick + 0.25)
	_check(_at(v, "WristR").distance_to(ready_hand) < 0.06 and _at(v, "Pelvis").distance_to(ready_pelvis) < 0.03, "Quick returns to the stance within its recovery")

	# Power: rises and loads back, then drops through a long recovery.
	_move(v, "power", 0.30)
	var apex_r := _at(v, "WristR")
	var head := _at(v, "Head")
	var load_pelvis := _at(v, "Pelvis")
	_check(apex_r.y > head.y and _at(v, "WristL").y > head.y, "Power raises both hands above the head (%.2f vs %.2f)" % [apex_r.y, head.y])
	_check(load_pelvis.z < ready_pelvis.z - 0.04, "Power rocks the weight back first (%.3f m)" % (load_pelvis.z - ready_pelvis.z))
	_step(v, CombatMotion.CONTACT.power - 0.30)
	var power_hand := _at(v, "WristR")
	var power_pelvis := _at(v, "Pelvis")
	_check(power_hand.y < apex_r.y - 0.5 and power_hand.z > 0.3, "Power drives the hands down and forward (z %.2f, y %.2f)" % [power_hand.z, power_hand.y])
	_check(power_pelvis.y < quick_pelvis.y - 0.05, "Power drops lower than Quick (%.3f vs %.3f)" % [power_pelvis.y, quick_pelvis.y])
	_check(power_pelvis.z - ready_pelvis.z > 0.12, "Power commits the hips forward (%.3f m)" % (power_pelvis.z - ready_pelvis.z))
	var stamp := _at(v, "AnkleL")
	_check(stamp.z - ankle_l.z > 0.12 and absf(stamp.y - 0.09) < 0.04, "the lead foot stamps forward and lands (%.2f m, y %.3f)" % [stamp.z - ankle_l.z, stamp.y])
	_step(v, 0.3)
	_check(_at(v, "Pelvis").y < ready_pelvis.y - 0.04, "Power is still recovering after Quick would have finished")
	_settle(v)

	# Spark: gather in, release out, recover.
	_move(v, "spark", 0.26)
	var gr := _at(v, "WristR")
	var gl := _at(v, "WristL")
	var chest := _at(v, "Chest")
	_check(gr.distance_to(gl) < 0.24 and gr.z < 0.4 and gr.y > chest.y, "Spark gathers both hands at the chest (apart %.2f, z %.2f)" % [gr.distance_to(gl), gr.z])
	_check(_at(v, "Pelvis").y < ready_pelvis.y - 0.01, "the body sinks while gathering")
	_step(v, CombatMotion.CONTACT.spark - 0.26)
	var rr := _at(v, "WristR")
	var rl := _at(v, "WristL")
	_check(rr.z > 0.45 and rl.z > 0.45, "Spark releases with both hands at the foe (%.2f, %.2f)" % [rr.z, rl.z])
	_check(rr.z - gr.z > 0.2, "the release travels well past the gather (%.2f m)" % (rr.z - gr.z))
	_settle(v)

	# The three strikes are distinct paths for the right hand.
	var paths := {}
	for id: String in ["quick", "power", "spark"]:
		v._recovery = 0
		v.set_technique(id, 2)
		var path: Array[Vector3] = []
		for i in 30:
			_step(v, 1.0 / 30.0)
			path.append(_at(v, "WristR"))
		paths[id] = path
		_settle(v)
	for pair: Array in [["quick", "power"], ["quick", "spark"], ["power", "spark"]]:
		var gap := 0.0
		for i in 30:
			gap += (paths[pair[0]][i] as Vector3).distance_to(paths[pair[1]][i])
		_check(gap / 30.0 > 0.08, "%s and %s move differently (mean %.2f m)" % [pair[0], pair[1], gap / 30.0])

	# Feet never sink into the ground and the rear foot never leaves it.
	for id: String in ["quick", "power", "spark"]:
		v._recovery = 0
		v.set_technique(id, 2)
		var lowest := 9.0
		var rear_high := 0.0
		for i in roundi(CombatMotion.LENGTH[id] / DT):
			v._process(DT)
			lowest = minf(lowest, minf(_at(v, "AnkleR").y, _at(v, "AnkleL").y))
			rear_high = maxf(rear_high, _at(v, "AnkleR").y)
		_check(lowest > 0.065 and rear_high < 0.12, "%s keeps both feet grounded (lowest %.3f, rear highest %.3f)" % [id, lowest, rear_high])
		_settle(v)

	# Ward: braces fast, holds, then gives a little and lowers.
	v._recovery = 0
	v.set_technique("ward", 1)
	v.guarding = true
	_step(v, 0.12)
	var wr := _at(v, "WristR")
	var wl := _at(v, "WristL")
	_check(wr.y > 1.25 and wl.y > 1.25 and wr.z > 0.12 and wl.z > 0.12, "Ward brings both forearms up in front within 0.12 s (y %.2f %.2f, z %.2f %.2f)" % [wr.y, wl.y, wr.z, wl.z])
	_check(absf(wr.x) < 0.2 and absf(wl.x) < 0.2, "and closes them across the face (x %.2f, %.2f)" % [wr.x, wl.x])
	var brace_pelvis := _at(v, "Pelvis")
	_check(brace_pelvis.y < ready_pelvis.y - 0.03, "the Ward drops the weight (%.3f m)" % (ready_pelvis.y - brace_pelvis.y))
	_step(v, 0.5)
	_check(_at(v, "WristR").distance_to(wr) < 0.05, "the Ward holds while the pulse is pending")
	v.guarding = false
	_step(v, 0.06)
	_check(_at(v, "Pelvis").z < brace_pelvis.z - 0.02, "absorbing the pulse rocks the body back")
	_step(v, 0.8)
	_check(_at(v, "WristR").distance_to(ready_hand) < 0.06, "the guard lowers back to the stance")

	# Interrupting one move with another stays smooth.
	v._recovery = 0
	v.set_technique("power", 5)
	_step(v, 0.2)
	v.set_technique("power", 4)   # observers see the recovery count down: no retrigger
	_check(absf(v.technique_time() - 0.2) < 0.02, "a falling recovery does not restart the move")
	v._recovery = 0
	v.set_technique("quick", 2)
	worst_jump = 0.0
	last = _at(v, "WristR")
	for i in 30:
		v._process(DT)
		var now := _at(v, "WristR")
		worst_jump = maxf(worst_jump, now.distance_to(last))
		last = now
	_check(worst_jump < 0.2, "Power cut by Quick crossfades without a snap (%.3f m a frame)" % worst_jump)

	# Walking away mid-strike returns straight to the stride.
	v._recovery = 0
	v.set_technique("power", 5)
	_step(v, 0.2)
	v.set_server_state(v.tile + Vector2i(1, 0), "walk")
	_step(v, 0.15)
	_check(v.is_moving() and _at(v, "WristR").y < 1.1, "walking away drops the strike into the stride (hand y %.2f)" % _at(v, "WristR").y)
	_step(v, 0.3)
	var p := _at(v, "Pelvis")
	_check(absf(p.z - (v._rig.get_bone_rest(0).origin.z)) < 0.05, "and the hips come back over the feet (%.3f)" % p.z)
	_step(v, 1.0)
	v.set_server_state(v.tile, "idle")
	_step(v, 1.0)
	var idle_knee := v._rig.get_bone_pose_rotation(v._rig.find_bone("KneeR")).get_angle()
	_check(idle_knee < 0.02, "standing idle afterwards straightens the knees (%.3f)" % idle_knee)

	# A finishing blow ends the fight but its motion still plays out in place.
	v.set_server_state(v.tile, "duel")
	_step(v, 0.6)
	v._recovery = 0
	v.set_technique("quick", 2)
	v.set_server_state(v.tile, "idle")
	v.set_technique("", 0)
	_step(v, CombatMotion.CONTACT.quick)
	_check(_at(v, "WristR").z > 0.4, "the last Quick still lands after victory (z %.2f)" % _at(v, "WristR").z)
	_step(v, 1.2)
	_check(not v.is_striking() and not v._stance.has("foot_r"), "then the body leaves the fight stance")

	# Gear: the staff aims, the blade thrusts, the guard leads the Ward.
	var s := _fighter("Rowan", Grid.SPAWN + Vector2i(0, 2))
	var gear := GearView.new()
	gear.attach(s)
	gear.apply({"hand": "reed_staff"})
	_step(s, 1.0, gear)
	var holder: Node3D = gear._pieces["reed_staff"].get_child(0)
	var shaft: MeshInstance3D = holder.get_child(0)
	var axis := func() -> Vector3:
		var rig := s._rig
		var xf: Transform3D = rig.global_transform * rig.get_bone_global_pose(rig.find_bone("WristR")) * holder.transform * shaft.transform
		return (s.global_basis.inverse() * xf.basis.y).normalized()
	var ready_axis: Vector3 = axis.call()
	_check(ready_axis.y > 0.6 and ready_axis.z > 0.2, "the staff leans toward the foe in stance (%s)" % ready_axis)
	_move(s, "spark", 0.26, gear)
	var gather_axis: Vector3 = axis.call()
	_check(gather_axis.y > 0.85, "the staff is drawn upright to gather (%s)" % gather_axis)
	_step(s, CombatMotion.CONTACT.spark - 0.26, gear)
	var cast_axis: Vector3 = axis.call()
	_check(cast_axis.z > 0.75, "and thrown forward at the foe on release (%s)" % cast_axis)
	_settle(s, gear)
	s.guarding = true
	_step(s, 0.15, gear)
	var ward_axis: Vector3 = axis.call()
	_check(ward_axis.y > 0.9 and _at(s, "WristL").z > 0.15, "the staff stands as a barrier for the Ward (%s)" % ward_axis)
	s.guarding = false
	_step(s, 1.0, gear)

	gear.apply({"hand": "tidebrand"})
	_step(s, 0.5, gear)
	var blade: Node3D = gear._pieces["tidebrand"].get_child(0)
	var tip := func() -> Vector3:
		var rig := s._rig
		var hold: Transform3D = rig.global_transform * rig.get_bone_global_pose(rig.find_bone("WristR")) * blade.transform
		return s.to_local(hold * Vector3(0, -0.66, 0))
	_check((tip.call() as Vector3).y > 1.1, "the blade is held up in stance (tip y %.2f)" % (tip.call() as Vector3).y)
	_move(s, "quick", CombatMotion.CONTACT.quick, gear)
	var thrust: Vector3 = tip.call()
	_check(thrust.z > 1.0, "Quick thrusts the blade point at the foe (z %.2f)" % thrust.z)
	_settle(s, gear)
	_move(s, "power", 0.30, gear)
	var cocked: Vector3 = tip.call()
	_step(s, CombatMotion.CONTACT.power - 0.30, gear)
	var cleave: Vector3 = tip.call()
	_check(cocked.y > 1.6 and cleave.z > cocked.z + 0.6, "Power cocks the blade overhead and cleaves forward (tip y %.2f, z %.2f -> %.2f)" % [cocked.y, cocked.z, cleave.z])
	_settle(s, gear)

	gear.apply({"shield": "bracken_guard"})
	_step(s, 0.5, gear)
	_check(s.shield, "the guard is worn")
	s.guarding = true
	_step(s, 0.15, gear)
	var lead := _at(s, "ElbowL")
	_check(lead.z > 0.2 and lead.y > 1.15, "the guard arm leads the Ward (elbow z %.2f, y %.2f)" % [lead.z, lead.y])
	s.guarding = false
	_step(s, 0.6, gear)

	# Elbows never bend backwards, whatever the move, grip or guard.
	var straightest := -9.0
	var where := ""
	for id: String in ["quick", "power", "spark"]:
		for carry: String in ["", "tidebrand", "reed_staff"]:
			for guard: bool in [false, true]:
				for i in 70:
					var sample := CombatMotion.pose(id, i * 0.02, -1.0, 9.0, carry, guard, 0.0)
					if maxf(sample.bend_r, sample.bend_l) > straightest:
						straightest = maxf(sample.bend_r, sample.bend_l)
						where = "%s '%s' at %.2f s" % [id, carry, i * 0.02]
	_check(straightest <= CombatMotion.ELBOW_STRAIGHT + 0.0001, "no elbow bends past straight (worst %.3f, %s)" % [straightest, where])

	# QA's closest camera, 2.2 m in front at pitch 6: both wrists stay in
	# frame through Power's drop and follow-through, for every grip.
	var rig := CameraRig.new()
	root.add_child(rig)
	rig.set_process(false)
	for carry: String in ["", "tidebrand", "reed_staff"]:
		var f := _fighter("Fern", Vector2i(4, 12))
		var held: GearView = null
		if carry != "":
			held = GearView.new()
			held.attach(f)
			held.apply({"hand": carry})
		_step(f, 1.5, held)
		f.set_technique("power", 5)
		var cropped := 0
		for i in 90:
			_step(f, DT, held)
			rig._yaw_goal = 0.0
			rig._pitch_goal = 6.0
			rig._dist_goal = 2.2
			rig._apply(1.0)
			rig.focus = Grid.tile_to_world(f.tile) + Vector3.UP * rig.focus_height()
			rig._apply(1.0)
			for bone in ["WristR", "WristL"]:
				var point := f._rig.global_transform * f._rig.get_bone_global_pose(f._rig.find_bone(bone)).origin
				if not rig.camera.is_position_in_frustum(point):
					cropped += 1
					break
		_check(cropped == 0, "Power keeps both wrists in the 2.2 m close frame with '%s' (%d/90 cropped)" % [carry, cropped])
		if held:
			held.free()
		f.free()
	rig.free()

	# Every joint stays finite through everything above.
	for actor: CharacterView in [v, s]:
		for i in actor._rig.get_bone_count():
			_check(actor._rig.get_bone_global_pose(i).is_finite(), "joint %s finite" % actor._rig.get_bone_name(i))
	v.free()
	s.free()
	if failures == 0:
		print("PASS combat motion: stance, Quick, Power, Spark, Ward, gear, interruption (%d checks)" % checks)
	else:
		print("FAIL combat motion: %d of %d checks" % [failures, checks])
	quit(0 if failures == 0 else 1)
