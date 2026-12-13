extends SceneTree
## MOTION-06 standalone check: a resting stance with the weight on one leg.
##   godot --headless --audio-driver Dummy --path client --script res://tests/idle_check.gd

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


func _at(v: CharacterView, bone: String) -> Vector3:
	var rig := v._rig
	return v.to_local(rig.global_transform * rig.get_bone_global_pose(rig.find_bone(bone)).origin)


func _bend(v: CharacterView, bone: String) -> float:
	return v._rig.get_bone_pose_rotation(v._rig.find_bone(bone)).get_angle()


func _roll(v: CharacterView, bone: String) -> float:
	return v._rig.get_bone_pose_rotation(v._rig.find_bone(bone)).get_euler().z


func _step(v: CharacterView, seconds: float) -> void:
	for i in roundi(seconds / DT):
		v._process(DT)


func _run() -> void:
	var v := CharacterView.new()
	root.add_child(v)
	v.setup("Fern", false, Vector2i(10, 8))
	v.set_process(false)
	v._gesture_wait = 99.0
	_step(v, 1.5)
	_check(_at(v, "Pelvis").x < -0.015, "rest: the hips sit over the right leg (%.3f m)" % _at(v, "Pelvis").x)
	_check(_bend(v, "KneeR") < 0.01, "rest: the standing knee is straight (%.3f)" % _bend(v, "KneeR"))
	_check(_bend(v, "KneeL") > 0.15, "rest: the free knee eases forward (%.3f)" % _bend(v, "KneeL"))
	var heel := _at(v, "AnkleL").y
	_check(heel > 0.095 and heel < 0.14, "rest: the free heel is just lifted (%.3f m)" % heel)
	_check(_at(v, "AnkleL").z > _at(v, "AnkleR").z + 0.04, "rest: the free foot rests a little ahead")
	_check(_roll(v, "Pelvis") < -0.02 and _roll(v, "Chest") > 0.02, "rest: the hip drops on the free side and the chest answers it (%.3f, %.3f)" % [_roll(v, "Pelvis"), _roll(v, "Chest")])

	# The weight gesture shifts across to the other leg.
	v.play_gesture("weight")
	_step(v, 1.6)
	_check(_at(v, "Pelvis").x > -0.005 and _bend(v, "KneeL") < 0.08, "weight: shifts onto the left leg (hips %.3f m, knee %.3f)" % [_at(v, "Pelvis").x, _bend(v, "KneeL")])
	_step(v, 3.0)
	_check(_at(v, "Pelvis").x < -0.015, "weight: and settles back")

	# Walking clears it; stopping brings it back.
	v.set_server_state(v.tile + Vector2i(0, 1), "walk")
	_step(v, 0.1)
	_check(v._stance.is_empty(), "walk: the resting stance gives way to the stride")
	_step(v, 0.4)
	v.set_server_state(v.tile, "idle")
	_step(v, 1.2)
	_check(_bend(v, "KneeL") > 0.15 and _bend(v, "KneeR") < 0.01, "stop: settles onto the right leg again")
	for i in v._rig.get_bone_count():
		if not v._rig.get_bone_global_pose(i).is_finite():
			_check(false, "joint %d finite" % i)
	v.free()

	if failures == 0:
		print("PASS idle stance: weight on one leg, gesture swap, walk and return (%d checks)" % checks)
	else:
		print("FAIL idle stance: %d of %d checks" % [failures, checks])
	quit(0 if failures == 0 else 1)
