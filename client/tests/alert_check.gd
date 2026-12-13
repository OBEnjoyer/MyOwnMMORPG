extends SceneTree
## MOTION-07 standalone check: the villager reads a creature's pulse warning.
##   godot --headless --audio-driver Dummy --path client --script res://tests/alert_check.gd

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


func _step(v: CharacterView, seconds: float) -> void:
	for i in roundi(seconds / DT):
		v._process(DT)


func _fighter(name: String, tile: Vector2i) -> CharacterView:
	var v := CharacterView.new()
	root.add_child(v)
	v.setup(name, false, tile)
	v.set_process(false)
	v.gather_target = v.position + Vector3(0, 0, 1.0)
	v.set_server_state(tile, "duel")
	_step(v, 1.0)
	return v


func _run() -> void:
	var v := _fighter("Fern", Vector2i(10, 8))
	var heel_l := _at(v, "AnkleL").y
	var heel_r := _at(v, "AnkleR").y
	var hand := _at(v, "WristR")
	var pitch := v._rig.get_bone_pose_rotation(v._rig.find_bone("Head")).get_euler().x
	v.threat = true
	_step(v, 0.15)
	_check(_at(v, "AnkleL").y > heel_l + 0.008 and _at(v, "AnkleR").y > heel_r + 0.008, "warning: both heels lift onto the balls of the feet within 0.15 s")
	_check(_at(v, "WristR").y > hand.y + 0.02, "warning: the hands draw up (%.3f m)" % (_at(v, "WristR").y - hand.y))
	_check(v._rig.get_bone_pose_rotation(v._rig.find_bone("Head")).get_euler().x < pitch - 0.03, "warning: chin up, eyes on the foe")
	var ready := _at(v, "WristR")

	# Still clearly short of a Ward, so it never reads as a block.
	v.guarding = true
	_step(v, 0.2)
	var ward := _at(v, "WristR")
	_check(ward.distance_to(ready) > 0.12, "warning: the Ward brace is a distinct, larger pose (%.2f m apart)" % ward.distance_to(ready))
	_check(v._alert < 0.05, "warning: guarding replaces the alert")
	v.guarding = false
	v.threat = false
	_step(v, 0.8)
	_check(_at(v, "WristR").distance_to(hand) < 0.05 and absf(_at(v, "AnkleL").y - heel_l) < 0.01, "warning gone: back to the stance")

	# Mid-strike the alert only tints the move.
	v._recovery = 0
	v.set_technique("quick", 2)
	v.threat = true
	_step(v, CombatMotion.CONTACT.quick)
	_check(_at(v, "WristR").z > 0.4, "warning mid-strike: Quick still lands (z %.2f)" % _at(v, "WristR").z)
	v.threat = false

	# Leaving the fight clears it.
	v.threat = true
	v.set_server_state(v.tile, "idle")
	_check(not v.threat, "leaving the fight clears the warning")
	_step(v, 0.5)
	_check(v._alert < 0.01, "and the alert fades")
	v.free()

	if failures == 0:
		print("PASS alert: heels, hands, gaze, distinct from Ward, mid-strike, clears (%d checks)" % checks)
	else:
		print("FAIL alert: %d of %d checks" % [failures, checks])
	quit(0 if failures == 0 else 1)
