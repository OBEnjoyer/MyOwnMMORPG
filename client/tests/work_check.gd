extends SceneTree
## MOTION-05 standalone check: foraging on one knee and planted, weighted
## crafting poses.
##   godot --headless --audio-driver Dummy --path client --script res://tests/work_check.gd

const DT := 1.0 / 60.0
const RECIPES := ["stew", "flax", "cloth", "board", "rivets", "plate", "inlay", "skiff", "chart", "bellwork", "contribute", "badge"]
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
	v.gather_target = v.position + Vector3(0, 0, 1.0)
	for i in 30:
		v._process(DT)
	return v


func _at(v: CharacterView, bone: String) -> Vector3:
	var rig := v._rig
	return v.to_local(rig.global_transform * rig.get_bone_global_pose(rig.find_bone(bone)).origin)


func _run() -> void:
	# Foraging: down on one knee, reach, grasp, pull, stow.
	var v := _villager("Fern", Vector2i(10, 8))
	var idle_hand := _at(v, "WristR")
	v.gather_kind = "herb"
	v.set_server_state(v.tile, "gather")
	v.set_work({"id": "h1", "steps": 16, "elapsed": 0}, "")
	var jump := 0.0
	var last := idle_hand
	for i in 30:
		v._process(DT)
		jump = maxf(jump, _at(v, "WristR").distance_to(last))
		last = _at(v, "WristR")
	_check(jump < 0.08, "forage: kneels without a snap (%.3f m a frame)" % jump)
	for i in 30:
		v._process(DT)
	_check(_at(v, "KneeR").y < 0.25, "forage: the rear knee is nearly on the ground (%.2f m)" % _at(v, "KneeR").y)
	_check(_at(v, "KneeL").y > _at(v, "KneeR").y + 0.15, "forage: the lead knee is up (%.2f m)" % _at(v, "KneeL").y)
	var lowest := 9.0
	var low_hand := 9.0
	var high_hand := -9.0
	var stow_x := 9.0
	for i in roundi(GatherMotion.FORAGE_CYCLE * 2.0 / DT):
		v._process(DT)
		lowest = minf(lowest, minf(_at(v, "AnkleL").y, _at(v, "AnkleR").y))
		low_hand = minf(low_hand, _at(v, "WristR").y)
		high_hand = maxf(high_hand, _at(v, "WristR").y)
		stow_x = minf(stow_x, absf(_at(v, "WristR").x))
	_check(lowest > 0.06, "forage: neither foot sinks into the ground (%.3f m)" % lowest)
	_check(low_hand < 0.4, "forage: the hand reaches down to the plant (%.2f m)" % low_hand)
	_check(high_hand - low_hand > 0.2, "forage: and pulls it up (%.2f m of travel)" % (high_hand - low_hand))
	_check(stow_x < 0.12, "forage: then brings it across to stow (%.2f m from the middle)" % stow_x)
	v.set_server_state(v.tile + Vector2i(1, 0), "walk")
	v.set_work({}, "")
	for i in 10:
		v._process(DT)
	_check(v.is_moving() and _at(v, "Pelvis").y > 0.8, "forage: stands straight up to walk away (pelvis %.2f m)" % _at(v, "Pelvis").y)
	v.free()

	# Crafting: each recipe keeps its arm work, with the feet planted and the
	# weight moving with the rhythm.
	var w := _villager("Pip", Vector2i(12, 8))
	var moved := {}
	for recipe: String in RECIPES:
		w.set_server_state(w.tile, "craft")
		w.set_work({}, recipe)
		var lo := 9.0
		var hi := -9.0
		var pmin := Vector3(9, 9, 9)
		var pmax := Vector3(-9, -9, -9)
		var hand_lo := Vector3(9, 9, 9)
		var hand_hi := Vector3(-9, -9, -9)
		for i in 90:
			w._process(DT)
			if i < 30:
				continue
			lo = minf(lo, minf(_at(w, "AnkleL").y, _at(w, "AnkleR").y))
			hi = maxf(hi, maxf(_at(w, "AnkleL").y, _at(w, "AnkleR").y))
			var p := _at(w, "Pelvis")
			pmin = pmin.min(p)
			pmax = pmax.max(p)
			hand_lo = hand_lo.min(_at(w, "WristR"))
			hand_hi = hand_hi.max(_at(w, "WristR"))
		_check(lo > 0.06 and hi < 0.13, "%s: both feet planted (%.3f..%.3f m)" % [recipe, lo, hi])
		_check(hand_lo.distance_to(hand_hi) > 0.02, "%s: the hands still work" % recipe)
		moved[recipe] = (pmax - pmin).length()
		for i in w._rig.get_bone_count():
			if not w._rig.get_bone_global_pose(i).is_finite():
				_check(false, "%s: joint %d finite" % [recipe, i])
		w.set_server_state(w.tile, "idle")
		w.set_work({}, "")
		for i in 40:
			w._process(DT)
	for recipe: String in ["stew", "board", "rivets"]:
		_check(moved[recipe] > 0.025, "%s: the weight moves with the work (%.3f m)" % [recipe, moved[recipe]])
	w.set_server_state(w.tile, "craft")
	w.set_work({}, "flax")
	for i in 60:
		w._process(DT)
	_check(_at(w, "KneeR").y < 0.3, "flax: tends the soil on one knee (%.2f m)" % _at(w, "KneeR").y)
	w.free()

	if failures == 0:
		print("PASS work motion: forage kneel, planted weighted crafting (%d checks)" % checks)
	else:
		print("FAIL work motion: %d of %d checks" % [failures, checks])
	quit(0 if failures == 0 else 1)
