extends SceneTree
## MOTION-10 standalone check: no frame pops between activities.
##   godot --headless --audio-driver Dummy --path client --script res://tests/transition_check.gd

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
	v.gather_target = v.position + Vector3(0, 0, 1.0)
	v.set_server_state(v.tile, "idle")
	_step(v, 1.0)
	return v


func _craft(v: CharacterView, recipe: String) -> void:
	v.set_server_state(v.tile, "craft")
	v.set_work({}, recipe)


func _idle(v: CharacterView, walk := false) -> void:
	v.set_work({}, "")
	v.set_server_state(v.tile + (Vector2i(0, 3) if walk else Vector2i.ZERO), "idle")


func _run() -> void:
	# A cut gesture eases out; the public state still ends at once.
	var v := _villager("Fern")
	v.play_gesture("stretch")
	v._gesture_wait = 99.0
	_step(v, 1.4)
	var overhead := _at(v, "WristR").y
	var down := _villager("Moss")
	var rest := _at(down, "WristR").y
	down.free()
	_idle(v, true)
	_step(v, 0.1)
	_check(v.idle_gesture == "", "walking off ends the gesture at once (public state)")
	_check(_at(v, "WristR").y > rest + 0.5 * (overhead - rest), "but the arms are still coming down 0.1 s later")
	_step(v, 0.6)
	_check(_at(v, "WristR").y < rest + 0.15, "and are down by 0.7 s")
	v.free()
	for pair: Array in [["stretch", true], ["scratch", true], ["rub", false]]:
		var g := _villager("Rush")
		g.play_gesture(pair[0])
		g._gesture_wait = 99.0
		_step(g, 1.2)
		if pair[1]:
			_idle(g, true)
		else:
			g.set_server_state(g.tile, "duel")
		var worst := _step_jump(g, 0.8)
		_check(worst < 0.11, "%s cut by %s: no pop (worst %.3f m a frame, was up to 0.35)" % [pair[0], "walking" if pair[1] else "a fight", worst])
		g.free()
	var c := _villager("Ash", "reed_staff")
	c.carry = ""
	c.play_gesture("stretch")
	c._gesture_wait = 99.0
	_step(c, 1.2)
	c.carry = "reed_staff"
	var staff_cut := _step_jump(c, 0.6)
	_check(c.idle_gesture == "" and staff_cut < 0.11, "a staff taken up mid-stretch eases the arms down (worst %.3f m)" % staff_cut)
	c.free()

	# Kneeling to tend flax, and getting up again.
	var k := _villager("Wren")
	_craft(k, "flax")
	var kneel := _step_jump(k, 1.2)
	_check(kneel < 0.08, "kneeling into flax work (worst %.3f m a frame, was 0.21)" % kneel)
	_idle(k)
	var rise := _step_jump(k, 1.0)
	_check(rise < 0.08, "rising out of it (worst %.3f m a frame, was 0.18)" % rise)
	_craft(k, "flax")
	_step(k, 1.2)
	k.set_server_state(k.tile, "duel")
	var to_fight := _step_jump(k, 0.8)
	_check(to_fight < 0.08, "straight from the kneel into a fight (worst %.3f m a frame, was 0.14)" % to_fight)
	k.free()

	# Leaving a fight that was not won (retreat, the foe gone).
	for walk: bool in [false, true]:
		var d := _villager("Teal", "tidebrand")
		d.set_server_state(d.tile, "duel")
		_step(d, 1.0)
		_idle(d, walk)
		var leave := _step_jump(d, 0.9)
		# Walking off is the player's command, so it eases in faster.
		_check(leave < (0.11 if walk else 0.08), "leaving a fight %s (worst %.3f m a frame, was 0.16)" % ["at a walk" if walk else "standing", leave])
		d.free()
	var r := _villager("Sedge")
	r.set_server_state(r.tile, "duel")
	_step(r, 1.0)
	_idle(r, true)
	_step(r, 0.6)
	_check(r._speed > 0.9 and absf(r._rig.get_bone_pose_rotation(r._rig.find_bone("ElbowR")).get_euler().x) < 1.3, "a retreat is in its stride within 0.6 s")
	r.free()

	if failures == 0:
		print("PASS transitions: gesture cuts, kneel and rise, kneel to fight, leaving a fight (%d checks)" % checks)
	else:
		print("FAIL transitions: %d of %d checks" % [failures, checks])
	quit(0 if failures == 0 else 1)
