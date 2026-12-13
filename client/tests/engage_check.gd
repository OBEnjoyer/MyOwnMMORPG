extends SceneTree
## MOTION-09 standalone check: squaring up as a fight begins.
##   godot --headless --audio-driver Dummy --path client --script res://tests/engage_check.gd

const DT := 1.0 / 60.0
const JOINTS := ["WristR", "WristL", "Head", "AnkleL", "AnkleR"]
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


func _snapshot(v: CharacterView) -> Array:
	var out := []
	for j: String in JOINTS:
		out.append(_at(v, j))
	return out


func _step_jump(v: CharacterView, seconds: float) -> float:
	var worst := 0.0
	var last := _snapshot(v)
	for i in roundi(seconds / DT):
		v._process(DT)
		var now := _snapshot(v)
		for k in now.size():
			worst = maxf(worst, (now[k] as Vector3).distance_to(last[k]))
		last = now
	return worst


func _step(v: CharacterView, seconds: float) -> void:
	for i in roundi(seconds / DT):
		v._process(DT)


func _villager(name: String, tile: Vector2i, gear: String, shield: bool, action: String) -> CharacterView:
	var v := CharacterView.new()
	root.add_child(v)
	v.setup(name, false, tile)
	v.set_process(false)
	v.carry = gear
	v.shield = shield
	v.gather_target = v.position + Vector3(0, 0, 1.0)
	v.set_server_state(tile, action)
	_step(v, 1.0)
	return v


func _run() -> void:
	# The step, bare hands.
	var v := _villager("Fern", Vector2i(10, 8), "", false, "idle")
	var foot := _at(v, "AnkleL")
	var hand := _at(v, "WristR")
	var ready := _villager("Moss", Vector2i(14, 8), "", false, "duel")
	var goal_foot := _at(ready, "AnkleL")
	var goal_hand := _at(ready, "WristR")
	v.set_server_state(v.tile, "duel")
	var top := 0.0
	for i in roundi(0.24 / DT):
		v._process(DT)
		top = maxf(top, _at(v, "AnkleL").y - foot.y)
	_check(top > 0.025, "the lead foot lifts as it steps (%.3f m)" % top)
	v.free()
	v = _villager("Fern", Vector2i(10, 8), "", false, "idle")
	v.set_server_state(v.tile, "duel")
	_step(v, 0.15)
	var legs := (_at(v, "AnkleL").z - foot.z) / (goal_foot.z - foot.z)
	var arms := (_at(v, "WristR").y - hand.y) / (goal_hand.y - hand.y)
	_check(legs > arms + 0.15, "feet lead, hands follow (feet %.0f%%, hands %.0f%% at 0.15 s)" % [legs * 100.0, arms * 100.0])
	_step(v, 0.45)
	_check(_at(v, "AnkleL").distance_to(goal_foot) < 0.03 and _at(v, "WristR").distance_to(goal_hand) < 0.05, "in the fight stance by 0.6 s")
	ready.free()
	v.free()

	# Smooth from idle for every carry (it jumped 0.3 m in one frame before).
	for gear: Array in [["", false], ["reed_staff", false], ["rain_staff", false], ["tidebrand", false], ["", true]]:
		var g := _villager("Rush", Vector2i(10, 12), gear[0], gear[1], "idle")
		g.set_server_state(g.tile, "duel")
		var worst := _step_jump(g, 0.7)
		var name := str(gear[0]) if gear[0] != "" else ("buckler" if gear[1] else "hands")
		_check(worst < 0.06, "%s: squares up without a snap (worst %.3f m a frame)" % [name, worst])
		g.free()

	# Arriving mid-stride: the duel starts as the villager reaches the tile.
	var w := _villager("Ash", Vector2i(10, 16), "", false, "idle")
	w.set_server_state(Vector2i(10, 17), "idle")
	_step(w, 0.25)
	w.set_server_state(Vector2i(10, 17), "duel")
	var walk_in := _step_jump(w, 0.9)
	_check(walk_in < 0.08, "walking straight into a fight eases in (worst %.3f m a frame)" % walk_in)
	w.free()

	# A move or Ward confirmed during the step cuts in at once.
	var q := _villager("Wren", Vector2i(10, 20), "", false, "idle")
	q.set_server_state(q.tile, "duel")
	_step(q, 0.08)
	q.set_technique("quick", 2)
	_step(q, CombatMotion.CONTACT.quick)
	_check(_at(q, "WristR").z > 0.4, "Quick in the middle of the step still lands (z %.2f)" % _at(q, "WristR").z)
	q.free()
	var b := _villager("Teal", Vector2i(14, 20), "", false, "idle")
	b.set_server_state(b.tile, "duel")
	_step(b, 0.05)
	b.guarding = true
	_step(b, CombatMotion.WARD_IN + 0.12)
	var braced := _villager("Sedge", Vector2i(18, 20), "", false, "duel")
	braced.guarding = true
	_step(braced, 0.5)
	_check(_at(b, "WristR").distance_to(_at(braced, "WristR")) < 0.05, "Ward during the step braces in time")
	braced.free()
	b.free()

	if failures == 0:
		print("PASS engage: step, feet lead hands, every carry smooth, walk-in, moves cut in (%d checks)" % checks)
	else:
		print("FAIL engage: %d of %d checks" % [failures, checks])
	quit(0 if failures == 0 else 1)
