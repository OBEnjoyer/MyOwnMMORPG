extends SceneTree
## MOTION-03 standalone check: reactions to confirmed contacts (DEV-039
## impacts as the encounter panel's impact signal gives them), the held
## finishing strike and exertion.
##   godot --headless --audio-driver Dummy --path client --script res://tests/reaction_check.gd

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
	v.setup(name, false, tile)
	v.set_process(false)
	v.gather_target = v.position + Vector3(0, 0, 1.0)
	v.set_server_state(tile, "duel")
	_step(v, 1.0)
	return v


func _step(v: CharacterView, seconds: float) -> void:
	for i in roundi(seconds / DT):
		v._process(DT)


func _at(v: CharacterView, bone: String) -> Vector3:
	var rig := v._rig
	return v.to_local(rig.global_transform * rig.get_bone_global_pose(rig.find_bone(bone)).origin)


func _hit(player: String, kind: String, amount := 3, final := false, absorbed := 0, healed := 0) -> Dictionary:
	return {"tick": 100, "index": 0, "monster_id": "mire", "player": player, "kind": kind, "amount": amount,
		"absorbed": absorbed, "healed": healed, "final": final, "x": 0, "y": 0, "mine": true,
		"target": "player" if kind in ["hurt", "ward"] else "creature"}


func _run() -> void:
	var v := _fighter("Fern", Grid.SPAWN)
	var head := _at(v, "Head")
	var pelvis := _at(v, "Pelvis")
	var hand := _at(v, "WristR")

	# A pulse lands: knocked back, then gathered again.
	v.react_to_impact(_hit("Fern", "hurt", 3))
	_step(v, 0.07)
	var light := head.z - _at(v, "Head").z
	_check(light > 0.04, "hurt: the head is knocked back at once (%.3f m)" % light)
	_check(_at(v, "Pelvis").z < pelvis.z - 0.02, "hurt: the hips are pushed back")
	_check(absf(_at(v, "AnkleR").y - 0.09) < 0.035 and absf(_at(v, "AnkleL").y - 0.09) < 0.035, "hurt: the feet stay on the ground")
	_step(v, 0.6)
	_check(_at(v, "Head").distance_to(head) < 0.04 and _at(v, "WristR").distance_to(hand) < 0.06, "hurt: back in the stance within 0.7 s")
	v.react_to_impact(_hit("Fern", "hurt", 8))
	_step(v, 0.07)
	var heavy := head.z - _at(v, "Head").z
	_check(heavy > light + 0.02, "hurt: a heavier pulse knocks harder (%.3f vs %.3f m)" % [heavy, light])
	_step(v, 0.7)
	v.react_to_impact(_hit("Fern", "hurt", 3, false, 2))
	_step(v, 0.07)
	var guarded := head.z - _at(v, "Head").z
	_check(guarded < light, "hurt: protection softens the same pulse (%.3f m)" % guarded)
	_step(v, 0.7)

	# Someone else's contact never moves this villager.
	var before := _at(v, "Head")
	v.react_to_impact(_hit("Pip", "hurt", 8))
	_step(v, 0.07)
	_check(_at(v, "Head").distance_to(before) < 0.02, "another villager's contact is ignored")
	_step(v, 0.5)

	# A Ward takes the pulse: the guard is driven in, the weight back.
	v.guarding = true
	_step(v, 0.2)
	var braced := _at(v, "Pelvis")
	var guard_hand := _at(v, "WristR")
	v.react_to_impact(_hit("Fern", "ward", 0, false, 5))
	_step(v, 0.05)
	_check(_at(v, "Pelvis").z < braced.z - 0.03, "block: the weight is driven back")
	_check(_at(v, "WristR").y > 1.2 and _at(v, "WristR").distance_to(guard_hand) < 0.12, "block: the guard holds")
	_step(v, 0.5)
	var plain_block := _chest_pitch(v)
	v.guarding = false
	_step(v, 0.6)
	v.guarding = true
	_step(v, 0.2)
	v.react_to_impact(_hit("Fern", "ward", 0, false, 5, 2))
	_step(v, 0.55)
	var mended := _chest_pitch(v)
	_check(mended < plain_block - 0.03, "block: a mending Ward lifts the chest on a breath (%.3f vs %.3f rad)" % [mended, plain_block])
	v.guarding = false
	_step(v, 1.0)

	# The final pulse: a stagger and a slump, held, then up again.
	v.react_to_impact(_hit("Fern", "hurt", 4, true))
	v.set_server_state(v.tile, "idle")   # the fight is over
	_step(v, 0.6)
	_check(_at(v, "Pelvis").y < pelvis.y - 0.12, "down: the knees give (%.3f m)" % (pelvis.y - _at(v, "Pelvis").y))
	_check(_at(v, "Head").z > _at(v, "Pelvis").z + 0.1, "down: slumped forward over the hips")
	_step(v, 0.7)
	_check(_at(v, "Pelvis").y < pelvis.y - 0.1, "down: and held a moment")
	_step(v, 1.2)
	var knee := v._rig.get_bone_pose_rotation(v._rig.find_bone("KneeR")).get_angle()
	_check(knee < 0.05, "down: then standing again (knee %.3f)" % knee)
	v.free()

	# A finishing blow ends the fight in the same tick: the snapshot carries
	# no technique, the contact starts the motion and holds its follow-through.
	var f := _fighter("Rowan", Grid.SPAWN + Vector2i(0, 2))
	f.set_server_state(f.tile, "idle")
	f.set_technique("", 0)
	f.react_to_impact(_hit("Rowan", "quick", 3, true))
	_step(f, CombatMotion.CONTACT.quick)
	_check(_at(f, "WristR").z > 0.4, "finish: the last Quick lands from the contact alone (z %.2f)" % _at(f, "WristR").z)
	_step(f, 0.25)
	var held := _at(f, "WristR").z
	var g := _fighter("Moss", Grid.SPAWN + Vector2i(0, 4))
	g.set_technique("quick", 2)
	_step(g, CombatMotion.CONTACT.quick + 0.25)
	var plain := _at(g, "WristR").z
	_check(held > plain + 0.05, "finish: a final strike holds its follow-through longer (%.2f vs %.2f)" % [held, plain])
	_step(f, 1.2)
	_check(not f.is_striking(), "finish: and still recovers")

	# One move per contact: the snapshot and the contact never double it.
	g._recovery = 0
	g.set_technique("power", 5)
	_step(g, 0.05)
	g.react_to_impact(_hit("Moss", "power", 4))
	_check(g.technique_time() > 0.04, "snapshot then contact: one Power, not restarted (%.2f s)" % g.technique_time())
	_step(g, 1.5)
	g._recovery = 0
	g.react_to_impact(_hit("Moss", "spark", 3))
	_step(g, 0.05)
	g.set_technique("spark", 3)
	_check(g.technique_time() > 0.04, "contact then snapshot: one Spark, not restarted (%.2f s)" % g.technique_time())
	f.free()
	g.free()

	# Exertion: effort deepens the breath, rest brings it back.
	var e := _fighter("Ivy", Grid.SPAWN + Vector2i(0, 6))
	e.set_server_state(e.tile, "idle")
	_step(e, 1.0)
	var calm := _breath_range(e)
	e.set_server_state(e.tile, "duel")
	for i in 8:
		e._recovery = 0
		e.set_technique(["quick", "power", "spark"][i % 3], 3)
		_step(e, 0.8)
	e.react_to_impact(_hit("Ivy", "hurt", 5))
	_step(e, 0.6)
	e.set_server_state(e.tile, "idle")
	_step(e, 1.5)
	_check(e.exertion > 0.5, "effort winds the villager (exertion %.2f)" % e.exertion)
	var winded := _breath_range(e)
	_check(winded > calm * 1.5, "a winded chest heaves more (%.3f vs %.3f rad)" % [winded, calm])
	_step(e, 12.0)
	_check(e.exertion < 0.05, "rest brings the breath back down (exertion %.2f)" % e.exertion)
	for i in e._rig.get_bone_count():
		if not e._rig.get_bone_global_pose(i).is_finite():
			_check(false, "joint %d finite" % i)
	e.free()

	if failures == 0:
		print("PASS reactions: hurt, block, mend, down, finishing blow, no double moves, exertion (%d checks)" % checks)
	else:
		print("FAIL reactions: %d of %d checks" % [failures, checks])
	quit(0 if failures == 0 else 1)


func _chest_pitch(v: CharacterView) -> float:
	return v._rig.get_bone_pose_rotation(v._rig.find_bone("Chest")).get_euler().x


## Peak-to-peak chest pitch over two seconds of standing.
func _breath_range(v: CharacterView) -> float:
	var lo := 9.0
	var hi := -9.0
	v.idle_gesture = ""
	v._gesture_wait = 99.0
	for i in roundi(2.0 / DT):
		v._process(DT)
		var pitch := v._rig.get_bone_pose_rotation(v._rig.find_bone("Chest")).get_euler().x
		lo = minf(lo, pitch)
		hi = maxf(hi, pitch)
	return hi - lo
