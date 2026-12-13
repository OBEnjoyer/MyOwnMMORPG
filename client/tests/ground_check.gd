extends SceneTree
## MOTION-14 standalone check: shoes stay on the ground and on bridge decks,
## and a stopped harvest never plays the success pose.
##   godot --headless --audio-driver Dummy --path client --script res://tests/ground_check.gd
## Sole height is measured on the skinned "Sole" surface of the villager mesh.

const DT := 1.0 / 60.0
const LIMIT := -0.025   # QA: at most 25 mm into the ground or a deck
var failures := 0
var checks := 0
var soles: Array = []   # [[bone, bind-space vertex, weight], ...] per sole vertex


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		push_error("FAIL " + detail)
		failures += 1
	else:
		print("  ok  ", detail)


func _sole_weights(v: CharacterView) -> void:
	var mesh := v._body.mesh
	var skin := v._body.skin
	for surface in mesh.get_surface_count():
		if mesh.surface_get_material(surface).resource_name != "Sole":
			continue
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var stride := int(weights.size() / vertices.size())
		for i in vertices.size():
			var influences := []
			for k in stride:
				var index := i * stride + k
				if weights[index] <= 0.0:
					continue
				var bind := bones[index]
				var bone := skin.get_bind_bone(bind)
				if bone < 0:
					bone = v._rig.find_bone(skin.get_bind_name(bind))
				influences.append([bone, skin.get_bind_pose(bind) * vertices[i], weights[index]])
			soles.append(influences)


## Lowest sole point relative to the walking surface under it.
func _clearance(v: CharacterView) -> float:
	var poses := {}
	var low := INF
	for vertex: Array in soles:
		var p := Vector3.ZERO
		for inf: Array in vertex:
			var bone: int = inf[0]
			if not poses.has(bone):
				poses[bone] = v._rig.global_transform * v._rig.get_bone_global_pose(bone)
			p += (poses[bone] * inf[1]) * inf[2]
		low = minf(low, p.y - CharacterView.ground_height(p))
	return low


func _villager(tile: Vector2i, gear := "") -> CharacterView:
	var v := CharacterView.new()
	root.add_child(v)
	v.setup("Fern", true, tile)
	v.set_process(false)
	v.carry = gear
	v.gather_target = v.position + Vector3.BACK
	if soles.is_empty():
		_sole_weights(v)
	return v


func _lowest(v: CharacterView, frames: int) -> float:
	var low := INF
	for i in frames:
		v._process(DT)
		low = minf(low, _clearance(v))
	return low


func _run() -> void:
	var probe := _villager(Vector2i(4, 12))
	_check(not soles.is_empty(), "the villager has skinned shoe soles (%d vertices)" % soles.size())
	probe.free()

	# At rest, including the weight-shift gesture and every carry.
	for gear: String in ["", "reed_staff", "rain_staff", "tidebrand"]:
		var v := _villager(Vector2i(4, 12), gear)
		var low := _lowest(v, 120)
		_check(low >= LIMIT, "idle %s: soles on the ground (%.3f m)" % [gear if gear != "" else "hands", low])
		v.free()
	var w := _villager(Vector2i(4, 12))
	_lowest(w, 30)
	w.play_gesture("weight")
	var shift := _lowest(w, 240)
	_check(shift >= LIMIT, "the weight-shift gesture keeps both soles on the ground (%.3f m)" % shift)
	w.free()

	# Into and through each activity.
	for job: Array in [["tree", "t1", 12], ["rock", "r1", 14], ["fish", "pool", 16], ["herb", "herbs", 10]]:
		var g := _villager(Vector2i(4, 12))
		g.gather_kind = job[0]
		_lowest(g, 60)
		g.set_server_state(g.tile, "gather")
		var low := INF
		for tick in int(job[2]) - 1:
			g.set_work({"id": job[1], "steps": job[2], "elapsed": tick}, "")
			low = minf(low, _lowest(g, 15))
		_check(low >= LIMIT, "%s: soles on the ground from idle through the work (%.3f m)" % [job[0], low])
		g.free()

	# Fighting: squaring up, each move, the Ward, and the won-fight settle.
	var f := _villager(Vector2i(4, 12))
	_lowest(f, 60)
	f.set_server_state(f.tile, "duel")
	var engage := _lowest(f, 60)
	_check(engage >= LIMIT, "squaring up from idle: soles on the ground (%.3f m)" % engage)
	for move: Array in [["quick", 2], ["power", 5], ["spark", 3]]:
		f._recovery = 0
		f.set_technique(move[0], move[1])
		var low := _lowest(f, 90)
		_check(low >= LIMIT, "%s: soles on the ground through the move (%.3f m)" % [move[0], low])
	f.guarding = true
	var ward := _lowest(f, 30)
	f.guarding = false
	ward = minf(ward, _lowest(f, 40))
	_check(ward >= LIMIT, "ward: soles on the ground through brace and release (%.3f m)" % ward)
	f._recovery = 0
	f.set_technique("power", 5)
	f.react_to_impact({"kind": "power", "player": f.player_name, "final": true, "amount": 4})
	f.set_server_state(f.tile, "idle")
	var won := _lowest(f, 240)
	_check(won >= LIMIT, "the won-fight settle into idle: soles on the ground (%.3f m)" % won)
	f.free()

	# Kneeling at the flax bed and getting up.
	var k := _villager(Vector2i(4, 12))
	_lowest(k, 30)
	k.set_server_state(k.tile, "craft")
	k.set_work({}, "flax")
	var kneel := _lowest(k, 90)
	k.set_server_state(k.tile, "idle")
	k.set_work({}, "")
	kneel = minf(kneel, _lowest(k, 60))
	_check(kneel >= LIMIT, "flax: kneeling and rising keep the soles out of the ground (%.3f m)" % kneel)
	k.free()

	# A stop one tick early is not a harvest: no completion pose, no tool held.
	for kind: String in ["tree", "rock", "fish"]:
		var s := _villager(Vector2i(4, 12))
		s.gather_kind = kind
		_lowest(s, 30)
		s.set_server_state(s.tile, "gather")
		for tick in 11:
			s.set_work({"id": "n1", "steps": 12, "elapsed": tick}, "")
			_lowest(s, 15)
		s.set_server_state(s.tile, "idle")
		s.set_work({}, "")
		var held := 0
		for i in 60:
			s._process(DT)
			if s._props[kind].visible:
				held += 1
		_check(held == 0 and s._finish_time > GatherMotion.FINISH, "%s stopped at 11/12: no completion pose (%d frames held)" % [kind, held])
		s.free()

	# A harvest the server confirms (its node is no longer ready) still settles.
	var h := _villager(Vector2i(4, 12))
	h.gather_kind = "tree"
	h.set_server_state(h.tile, "gather")
	for tick in 11:
		h.set_work({"id": "t1", "steps": 12, "elapsed": tick}, "")
		_lowest(h, 15)
	h.set_server_state(h.tile, "idle")
	h.set_work({}, "")
	_check(h.harvest_node() == "t1", "the finished node is offered for confirmation")
	h.confirm_harvest(true)
	h._process(DT)
	_check(h._props.tree.visible and h._finish_time < GatherMotion.FINISH, "a confirmed harvest settles with the axe")
	h.free()
	var late := _villager(Vector2i(4, 12))
	late.gather_kind = "rock"
	late.set_server_state(late.tile, "gather")
	for tick in 13:
		late.set_work({"id": "r1", "steps": 14, "elapsed": tick}, "")
		_lowest(late, 15)
	late.set_server_state(late.tile, "idle")
	late.set_work({}, "")
	_lowest(late, 30)
	_check(late.harvest_node() == "", "an unconfirmed finish lapses (nothing to confirm after 0.5 s)")
	late.confirm_harvest(true)
	late._process(DT)
	_check(not late._props.rock.visible, "and a confirmation that comes too late is ignored")
	late.free()

	# Bridges, walking and running (two cells a tick skip the deck tile).
	for bridge: Vector2i in [Grid.BRIDGE, Grid.SOUTH_BRIDGE]:
		for run: bool in [false, true]:
			var b := _villager(bridge + Vector2i.LEFT)
			b.running = run
			var far := bridge + Vector2i.RIGHT
			b.set_server_state(far if run else bridge, "idle" if run else "walk")
			var low := INF
			var crest := -INF
			for i in (15 if run else 30):
				if i == 15:
					b.set_server_state(far, "idle")
				b._process(DT)
				low = minf(low, _clearance(b))
				crest = maxf(crest, b._model.global_position.y)
			var step := 0.0
			var last := b.position.y
			for i in 40:
				b._process(DT)
				step = maxf(step, absf(b.position.y - last))
				last = b.position.y
			_check(low >= LIMIT and crest > 0.1, "bridge %s %s: over the deck (%.3f m clearance, crest %.2f m)" % [bridge, "run" if run else "walk", low, crest])
			_check(b.position.distance_to(Grid.tile_to_world(far)) < 0.005 and step < 0.02, "bridge %s %s: lands on the far bank" % [bridge, "run" if run else "walk"])
			b.free()

	if failures == 0:
		print("PASS ground: idle, gear, work, bridges, stop without completion (%d checks)" % checks)
	else:
		print("FAIL ground: %d of %d checks" % [failures, checks])
	quit(0 if failures == 0 else 1)
