extends SceneTree
## MOTION-12 standalone check: gear patterns work like their material.
##   godot --headless --audio-driver Dummy --path client --script res://tests/bench_check.gd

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


func _crafter(name: String, tile: Vector2i, recipe: String) -> CharacterView:
	var v := CharacterView.new()
	root.add_child(v)
	v.setup(name, false, tile)
	v.set_process(false)
	v.set_server_state(tile, "idle")
	for i in 30:
		v._process(DT)
	v.set_server_state(tile, "craft")
	v.set_work({}, recipe)
	return v


## Largest hand-path difference between two crafters over the same frames.
func _path_gap(a: CharacterView, b: CharacterView, frames: int) -> float:
	var gap := 0.0
	for i in frames:
		a._process(DT)
		b._process(DT)
		for j: String in ["WristR", "WristL", "Head"]:
			gap = maxf(gap, _at(a, j).distance_to(_at(b, j)))
	return gap


func _run() -> void:
	# Each pattern moves exactly like its material.
	for id: String in GatherMotion.CRAFT_FAMILY:
		var fam: String = GatherMotion.CRAFT_FAMILY[id]
		var a := _crafter("Fern", Vector2i(10, 8), id)
		var b := _crafter("Fern", Vector2i(14, 8), fam)
		var gap := _path_gap(a, b, 90)
		_check(gap < 0.002, "%s works like %s (%.4f m apart)" % [id, fam, gap])
		a.free()
		b.free()
	var u := _crafter("Ash", Vector2i(10, 12), "badge")
	var same := GatherMotion.craft_family("badge") == "badge" and GatherMotion.craft_family("stew") == "stew"
	var d := _crafter("Ash", Vector2i(14, 12), "")
	_check(same and _path_gap(u, d, 60) > 0.0, "ids with no family (badge, the base recipes) keep their own motion")
	u.free()
	d.free()
	var sw := _crafter("Rush", Vector2i(10, 16), "tidebrand")
	var cl := _crafter("Rush", Vector2i(14, 16), "reed_coat")
	_check(_path_gap(sw, cl, 60) > 0.05, "a blade at the anvil and a coat at the loom look different")
	sw.free()
	cl.free()

	# Stitching boots and gloves.
	var s := _crafter("Sedge", Vector2i(10, 20), "fen_boots")
	for i in 40:
		s._process(DT)
	var lo := Vector3(9, 9, 9)
	var hi := Vector3(-9, -9, -9)
	var left_lo := Vector3(9, 9, 9)
	var left_hi := Vector3(-9, -9, -9)
	var feet_lo := 9.0
	var feet_hi := -9.0
	var worst := 0.0
	var last := _at(s, "WristR")
	for i in 150:
		s._process(DT)
		var hand := _at(s, "WristR")
		worst = maxf(worst, hand.distance_to(last))
		last = hand
		lo = lo.min(hand)
		hi = hi.max(hand)
		left_lo = left_lo.min(_at(s, "WristL"))
		left_hi = left_hi.max(_at(s, "WristL"))
		feet_lo = minf(feet_lo, minf(_at(s, "AnkleL").y, _at(s, "AnkleR").y))
		feet_hi = maxf(feet_hi, maxf(_at(s, "AnkleL").y, _at(s, "AnkleR").y))
	_check(hi.y - lo.y > 0.12, "stitch: the thread is drawn up (%.2f m)" % (hi.y - lo.y))
	_check(hi.x - lo.x > 0.04, "stitch: and out to the side (%.2f m)" % (hi.x - lo.x))
	_check(left_lo.distance_to(left_hi) < 0.05, "stitch: the left hand holds the piece steady (%.3f m)" % left_lo.distance_to(left_hi))
	_check(feet_lo > 0.06 and feet_hi < 0.13, "stitch: both feet planted (%.3f..%.3f m)" % [feet_lo, feet_hi])
	_check(worst < 0.03, "stitch: a steady pull, no pops (worst %.3f m a frame)" % worst)
	s.free()

	if failures == 0:
		print("PASS bench: gear patterns move like their material, stitching (%d checks)" % checks)
	else:
		print("FAIL bench: %d of %d checks" % [failures, checks])
	quit(0 if failures == 0 else 1)
