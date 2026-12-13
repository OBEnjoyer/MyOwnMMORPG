extends SceneTree
## MOTION-04 standalone check: turns, starts and stops, running arms and
## running carry for the staff, blade and guard.
##   godot --headless --audio-driver Dummy --path client --script res://tests/stride_check.gd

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


func _villager(name: String, tile: Vector2i) -> CharacterView:
	var v := CharacterView.new()
	root.add_child(v)
	v.setup(name, false, tile)
	v.set_process(false)
	for i in 30:
		v._process(DT)
	return v


func _at(v: CharacterView, bone: String) -> Vector3:
	var rig := v._rig
	return v.to_local(rig.global_transform * rig.get_bone_global_pose(rig.find_bone(bone)).origin)


func _euler(v: CharacterView, bone: String) -> Vector3:
	return v._rig.get_bone_pose_rotation(v._rig.find_bone(bone)).get_euler()


## Keep walking (or running) along a direction for some seconds.
func _travel(v: CharacterView, dir: Vector2i, seconds: float, gear: GearView = null, probe: Callable = Callable()) -> Array:
	var out := []
	for i in roundi(seconds / DT):
		var goal := Grid.tile_to_world(v.tile)
		if Vector2(goal.x - v.position.x, goal.z - v.position.z).length() < 1.2:
			v.set_server_state(v.tile + dir, "walk")
		if gear:
			gear._process(DT)
		v._process(DT)
		if probe.is_valid() and i > 20:
			out.append(probe.call())
	return out


func _segment(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var k := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return p.distance_to(a + ab * k)


func _run() -> void:
	# Starting leans into the first step; stopping rocks back a little.
	var v := _villager("Fern", Vector2i(10, 8))
	var idle_pitch := _euler(v, "Chest").x
	var start_peak := -9.0
	v.set_server_state(v.tile + Vector2i(0, 1), "walk")
	for i in 8:
		v._process(DT)
		start_peak = maxf(start_peak, _euler(v, "Chest").x)
	_travel(v, Vector2i(0, 1), 1.5)
	var walk_pitch := _euler(v, "Chest").x
	_check(start_peak > walk_pitch * 0.5 + idle_pitch * 0.5 + 0.03, "start: the chest leads the first step (%.3f, walking %.3f)" % [start_peak, walk_pitch])
	v.set_server_state(v.tile, "idle")
	var stop_low := 9.0
	for i in 40:
		v._process(DT)
		if not v.is_moving():
			stop_low = minf(stop_low, _euler(v, "Chest").x)
	_check(stop_low < idle_pitch - 0.01, "stop: the weight rocks back as the feet settle (%.3f vs %.3f)" % [stop_low, idle_pitch])
	for i in 60:
		v._process(DT)
	_check(absf(_euler(v, "Chest").x - idle_pitch) < 0.05, "stop: then stands as before")

	# Turning: lean into the inside of the turn while walking.
	_travel(v, Vector2i(0, 1), 1.0)
	var straight := absf(_euler(v, "Chest").z)
	var bank := 0.0
	var turned := false
	for i in 40:
		var goal := Grid.tile_to_world(v.tile)
		if not turned:
			v.set_server_state(v.tile + Vector2i(1, 0), "walk")   # turn toward +X, the villager's left
			turned = true
		elif Vector2(goal.x - v.position.x, goal.z - v.position.z).length() < 1.2:
			v.set_server_state(v.tile + Vector2i(1, 0), "walk")
		v._process(DT)
		var roll := _euler(v, "Chest").z
		if absf(roll) > absf(bank):
			bank = roll
	_check(absf(bank) > straight + 0.03, "turn: the body leans into the turn (%.3f rad)" % bank)
	_check(bank < 0.0, "turn: toward the inside of a left turn")
	v.set_server_state(v.tile, "idle")
	for i in 60:
		v._process(DT)

	# Running arms fold and swing wider than walking ones.
	var walk_elbow := _arm_samples(v, false)
	var run_elbow := _arm_samples(v, true)
	_check(run_elbow.x < walk_elbow.x - 0.25, "run: the elbows fold nearer a right angle (%.2f vs %.2f rad)" % [run_elbow.x, walk_elbow.x])
	_check(run_elbow.y > walk_elbow.y + 0.05, "run: the arms swing wider (%.2f vs %.2f rad)" % [run_elbow.y, walk_elbow.y])
	v.running = false
	v.free()

	# Staff: planted upright when walking (test_world), carried low and level at a run.
	var s := _villager("Rowan", Vector2i(10, 12))
	var gear := GearView.new()
	gear.attach(s)
	gear.apply({"hand": "reed_staff"})
	gear._process(0.0)
	var holder: Node3D = gear._pieces["reed_staff"].get_child(0)
	var shaft: MeshInstance3D = holder.get_child(0)
	s.running = true
	var staff := _travel(s, Vector2i(0, 1), 1.6, gear, func() -> Array:
		var rig := s._rig
		var xf: Transform3D = rig.global_transform * rig.get_bone_global_pose(rig.find_bone("WristR")) * holder.transform * shaft.transform
		var axis := (s.global_basis.inverse() * xf.basis.y).normalized()
		var top := s.to_local(xf.origin + xf.basis.y.normalized() * 0.6)
		var foot := s.to_local(xf.origin - xf.basis.y.normalized() * 0.85)
		var leg := minf(_segment(foot, _at(s, "HipR"), _at(s, "KneeR")), _segment(foot, _at(s, "KneeR"), _at(s, "AnkleR")))
		return [absf(axis.y), foot.y, top.y, leg])
	var upright := 0.0
	var low := 9.0
	var near := 9.0
	for x: Array in staff:
		upright = maxf(upright, x[0])
		low = minf(low, minf(x[1], x[2]))
		near = minf(near, x[3])
	_check(upright < 0.7, "run: the staff is carried, not planted (worst |cos| %.2f)" % upright)
	_check(low > 0.1, "run: neither end of the staff drags on the ground (lowest %.2f m)" % low)
	_check(near > 0.04, "run: the staff stays clear of the right leg (closest %.3f m)" % near)
	s.running = false
	s.set_server_state(s.tile, "idle")
	for i in 90:
		gear._process(DT)
		s._process(DT)

	# Blade: drawn in tighter at a run, point still forward and clear.
	gear.apply({"hand": "tidebrand"})
	gear._process(0.0)
	var blade: Node3D = gear._pieces["tidebrand"].get_child(0)
	s.running = true
	var blades := _travel(s, Vector2i(0, 1), 1.6, gear, func() -> Array:
		var rig := s._rig
		var hold: Transform3D = rig.global_transform * rig.get_bone_global_pose(rig.find_bone("WristR")) * blade.transform
		var tip := s.to_local(hold * Vector3(0, -0.66, 0))
		var hand := s.to_local(hold.origin)
		var leg := minf(_segment(tip, _at(s, "HipR"), _at(s, "KneeR")), _segment(tip, _at(s, "KneeR"), _at(s, "AnkleR")))
		return [leg, tip.y, tip.z > hand.z])
	var blade_near := 9.0
	var blade_low := 9.0
	var forward := 0
	for x: Array in blades:
		blade_near = minf(blade_near, x[0])
		blade_low = minf(blade_low, x[1])
		forward += 1 if x[2] else 0
	_check(blade_near > 0.06 and blade_low > 0.05, "run: the blade point clears the leg and ground (%.3f, %.2f m)" % [blade_near, blade_low])
	_check(forward == blades.size(), "run: point carried forward (%d of %d)" % [forward, blades.size()])
	s.running = false
	s.set_server_state(s.tile, "idle")
	for i in 90:
		gear._process(DT)
		s._process(DT)

	# Guard: tucked in at a run.
	gear.apply({"shield": "bracken_guard"})
	gear._process(0.0)
	var walk_guard := _bend_samples(s, gear, false)
	var run_guard := _bend_samples(s, gear, true)
	_check(run_guard < walk_guard - 0.1, "run: the guard arm tucks in (%.2f vs %.2f rad)" % [run_guard, walk_guard])
	for i in s._rig.get_bone_count():
		if not s._rig.get_bone_global_pose(i).is_finite():
			_check(false, "joint %d finite" % i)
	s.free()

	if failures == 0:
		print("PASS locomotion: start, stop, turn, running arms, staff, blade, guard (%d checks)" % checks)
	else:
		print("FAIL locomotion: %d of %d checks" % [failures, checks])
	quit(0 if failures == 0 else 1)


## Mean right elbow angle and peak-to-peak right arm swing while moving.
func _arm_samples(v: CharacterView, run: bool) -> Vector2:
	v.running = run
	var samples := _travel(v, Vector2i(0, 1), 1.8, null, func() -> Array:
		return [_euler(v, "ElbowR").x, _euler(v, "ArmR").x])
	var elbow := 0.0
	var lo := 9.0
	var hi := -9.0
	for x: Array in samples.slice(30):
		elbow += x[0]
		lo = minf(lo, x[1])
		hi = maxf(hi, x[1])
	return Vector2(elbow / maxf(1.0, samples.size() - 30), hi - lo)


func _bend_samples(v: CharacterView, gear: GearView, run: bool) -> float:
	v.running = run
	var samples := _travel(v, Vector2i(0, 1), 1.5, gear, func() -> float:
		return _euler(v, "ElbowL").x)
	var total := 0.0
	for x: float in samples.slice(30):
		total += x
	v.running = false
	return total / maxf(1.0, samples.size() - 30)
