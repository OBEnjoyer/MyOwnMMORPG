extends SceneTree
## MOTION-11 standalone check: an exchange at a merchant's counter.
##   godot --headless --audio-driver Dummy --path client --script res://tests/exchange_check.gd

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


func _villager(name: String, gear := "") -> CharacterView:
	var v := CharacterView.new()
	root.add_child(v)
	v.setup(name, false, Vector2i(10, 8))
	v.set_process(false)
	v.carry = gear
	v.set_server_state(v.tile, "idle")
	v._gesture_wait = 99.0
	_step(v, 1.0)
	return v


## As the server does it: one snapshot at the counter, then idle again.
func _trade(v: CharacterView) -> void:
	v.set_server_state(v.tile, "trade")
	v.set_work({}, "")


func _run() -> void:
	var v := _villager("Fern")
	var rest := _at(v, "WristR")
	var chest := v._rig.get_bone_pose_rotation(v._rig.find_bone("Chest")).get_euler().x
	_trade(v)
	var jump := _step_jump(v, 0.25)
	v.set_server_state(v.tile, "idle")
	jump = maxf(jump, _step_jump(v, 0.1))
	var offer := _at(v, "WristR")
	_check(offer.z > rest.z + 0.2 and offer.y > rest.y + 0.15, "the hand reaches across the counter (%.2f m forward)" % (offer.z - rest.z))
	var lean := v._rig.get_bone_pose_rotation(v._rig.find_bone("Chest")).get_euler().x
	_check(lean > chest + 0.03 and lean < 0.25, "a slight lean in, not bench work (chest %.2f rad)" % lean)
	_check(v.action == "idle" and v._exchange_time < GatherMotion.EXCHANGE, "it plays on after the one-tick trade")
	jump = maxf(jump, _step_jump(v, 0.5))
	var stow := _at(v, "WristR")
	_check(stow.z < offer.z - 0.2, "then draws back to stow what came back")
	jump = maxf(jump, _step_jump(v, 0.7))
	_check(_at(v, "WristR").distance_to(rest) < 0.04, "and settles back at rest (%.3f m)" % _at(v, "WristR").distance_to(rest))
	_check(jump < 0.06, "no pops through the exchange (worst %.3f m a frame)" % jump)
	_check(v.idle_gesture == "", "no idle gesture starts over it")
	v.free()

	# No hammering at the trader even if the trade lasts.
	var h := _villager("Moss")
	_trade(h)
	_step(h, GatherMotion.EXCHANGE + 0.2)   # past the exchange, still at the counter
	var lo := 9.0
	var hi := -9.0
	for i in 40:
		h._process(DT)
		var e := h._rig.get_bone_pose_rotation(h._rig.find_bone("ElbowR")).get_euler().x
		lo = minf(lo, e)
		hi = maxf(hi, e)
	_check(hi - lo < 0.1, "no hammer beat while the trade lasts (elbow range %.2f rad)" % (hi - lo))
	h.free()

	# Gear in the right hand: the left hand does the exchange.
	var s := _villager("Rush", "reed_staff")
	var staff := _at(s, "WristR")
	var free := _at(s, "WristL")
	_trade(s)
	_step(s, 0.35)
	_check(_at(s, "WristL").z > free.z + 0.2, "with a staff, the free left hand reaches")
	_check(_at(s, "WristR").distance_to(staff) < 0.06, "and the staff hand keeps its carry (%.3f m)" % _at(s, "WristR").distance_to(staff))
	s.free()

	# The receipt hook, a repeat call, and walking off.
	var r := _villager("Ash")
	r.play_exchange()
	_step(r, 0.3)
	var t := r._exchange_time
	r.play_exchange()
	_check(r._exchange_time >= t, "a repeat call does not restart it")
	r.set_server_state(r.tile + Vector2i(0, 3), "idle")
	var walk := _step_jump(r, 0.6)
	_check(walk < 0.08 and r._exchange_time >= GatherMotion.EXCHANGE, "walking off ends it smoothly (worst %.3f m a frame)" % walk)
	r.free()

	if failures == 0:
		print("PASS exchange: reach, nod, stow, settle, no hammering, free hand with gear, receipt hook, walk-off (%d checks)" % checks)
	else:
		print("FAIL exchange: %d of %d checks" % [failures, checks])
	quit(0 if failures == 0 else 1)
