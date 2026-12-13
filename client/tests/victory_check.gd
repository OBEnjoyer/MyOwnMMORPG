extends SceneTree
## MOTION-08 standalone check: the settle after a won fight.
##   godot --headless --audio-driver Dummy --path client --script res://tests/victory_check.gd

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


func _pitch(v: CharacterView, bone: String) -> float:
	return v._rig.get_bone_pose_rotation(v._rig.find_bone(bone)).get_euler().x


func _snapshot(v: CharacterView) -> Array:
	var out := []
	for j: String in JOINTS:
		out.append(_at(v, j))
	return out


## Largest distance any tracked joint moves in one frame over `seconds`.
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


## Let a strike finish, its final hold included.
func _play_out(v: CharacterView) -> void:
	for i in 240:
		if not v.is_striking():
			return
		v._process(DT)


## Land a finishing strike; the fight ends in the same tick.
func _finish(v: CharacterView, kind: String, final := true) -> void:
	v._recovery = 0
	v.set_technique(kind, 2)
	v.react_to_impact({"kind": kind, "player": v.player_name, "final": final, "amount": 3})
	v.set_server_state(v.tile, "idle")


func _run() -> void:
	# Bare hands: the full settle.
	var v := _villager("Fern", Vector2i(10, 8), "", false, "duel")
	var guard := _at(v, "WristR")
	var nod := _pitch(v, "Head")
	_finish(v, "quick")
	_play_out(v)
	_check(v._won and v._victory_time < 0.1, "the finishing strike plays out before the settle starts")
	var jump := _step_jump(v, 0.55)
	_check(_at(v, "WristR").y < guard.y - 0.12, "the guard drops (%.2f m)" % (guard.y - _at(v, "WristR").y))
	_check(_pitch(v, "Head") > nod + 0.05, "eyes down to the fallen foe")
	_check(absf(_at(v, "AnkleL").y - _at(v, "AnkleR").y) < 0.03 and _at(v, "AnkleL").z > _at(v, "AnkleR").z, "feet stay planted, lead foot still forward")
	jump = maxf(jump, _step_jump(v, CombatMotion.VICTORY - 0.55 + 0.4))
	_check(not v._won, "the settle ends on its own")
	_check(jump < 0.05, "no snap from settle to idle (worst %.3f m a frame)" % jump)
	var calm := _villager("Moss", Vector2i(14, 8), "", false, "idle")
	var gap := 0.0
	for j: String in JOINTS:
		gap = maxf(gap, _at(v, j).distance_to(_at(calm, j)))
	_check(gap < 0.06, "it ends in the plain idle stance (%.3f m from an idle villager)" % gap)
	calm.free()
	v.free()

	# Each carry hands over to its own idle carry without a jump.
	for gear: Array in [["reed_staff", false], ["rain_staff", false], ["tidebrand", false], ["", true]]:
		var g := _villager("Rush", Vector2i(10, 12), gear[0], gear[1], "duel")
		_finish(g, "power")
		_play_out(g)
		var worst := _step_jump(g, CombatMotion.VICTORY + 0.4)
		var still := _villager("Reed", Vector2i(14, 12), gear[0], gear[1], "idle")
		var off := _at(g, "WristR").distance_to(_at(still, "WristR"))
		var off_l := _at(g, "WristL").distance_to(_at(still, "WristL"))
		var name := str(gear[0]) if gear[0] != "" else "buckler"
		_check(worst < 0.06 and off < 0.06 and off_l < 0.06, "%s: settles into its carry (worst %.3f m a frame, hands %.3f / %.3f m off)" % [name, worst, off, off_l])
		still.free()
		g.free()

	# The staff is grounded upright at the low point.
	var low := CombatMotion.settle("reed_staff", false, 0.6)
	_check(absf(low.aim + 1.5) < 0.08, "staff grounded nearly upright (aim %.2f)" % low.aim)

	# No settle without a win, or when walking off.
	var w := _villager("Ash", Vector2i(10, 16), "", false, "duel")
	_finish(w, "quick", false)
	_step(w, 0.6)
	_check(not w._won, "a strike that did not end the fight: no settle")
	_finish(w, "spark")
	_play_out(w)
	_step(w, 0.1)
	w.set_server_state(Vector2i(10, 18), "idle")
	_step(w, 0.3)
	_check(not w._won and w._speed > 0.3, "walking off cuts the settle into the stride")
	w.set_server_state(w.tile, "duel")
	w.react_to_impact({"kind": "hurt", "player": w.player_name, "final": true, "amount": 5})
	w.set_server_state(w.tile, "idle")
	_check(not w._won, "being downed is not a win")
	w.free()

	if failures == 0:
		print("PASS victory: lower, look down, planted, ends on idle for every carry, no settle without a win (%d checks)" % checks)
	else:
		print("FAIL victory: %d of %d checks" % [failures, checks])
	quit(0 if failures == 0 else 1)
