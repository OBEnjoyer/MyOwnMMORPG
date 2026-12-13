extends SceneTree
## Exercise the imported skin, gait and activity transitions without a renderer.

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		push_error(detail)
		failures += 1


func _run() -> void:
	var actor := CharacterView.new()
	root.add_child(actor)
	actor.setup("Fern", true, Grid.SPAWN)
	actor.set_process(false)
	var rig: Skeleton3D = actor.find_children("*", "Skeleton3D", true, false)[0]
	var skin: MeshInstance3D = rig.find_children("*", "MeshInstance3D", true, false)[0]
	_check(rig.get_bone_count() >= 16, "Missing villager joints")
	_check(skin.skin != null, "Villager has no skin")
	var fabrics := 0
	for i in skin.mesh.get_surface_count():
		var mat := skin.get_surface_override_material(i) as StandardMaterial3D
		_check(mat != null, "Missing clothing or face material")
		if mat and mat.normal_enabled:
			_check(not mat.uv1_triplanar and mat.normal_texture != null, "Sliding surface")
			fabrics += 1
	_check(fabrics >= 7, "Incomplete woven and leather materials")
	var knee := rig.find_bone("KneeR")
	var hand := rig.find_bone("WristR")
	var next := Grid.SPAWN + Vector2i.RIGHT
	actor.set_server_state(next, "walk")
	var flex := 0.0
	for i in 60:
		actor._process(1.0 / 60)
		flex = maxf(flex, rig.get_bone_pose_rotation(knee).get_angle())
	_check(flex > 0.25 and not actor.is_moving(), "Stride failed to bend or settle")
	_check(actor.position.is_equal_approx(Grid.tile_to_world(next)), "Tile interpolation drifted")
	actor.gather_target = actor.position + Vector3.BACK
	for kind: String in ["tree", "rock", "fish", "herb"]:
		actor.set_server_state(next, "idle")
		actor._process(0.1)
		actor.gather_kind = kind
		actor.set_server_state(next, "gather")
		for i in 20:
			actor._process(1.0 / 60)
		for key in actor._props:
			_check(actor._props[key].visible == (key == kind), "Incorrect prop for " + kind)
		var first := rig.get_bone_global_pose(hand).origin
		for i in 30:
			actor._process(1.0 / 60)
		var last := rig.get_bone_global_pose(hand).origin
		_check(first.distance_to(last) > 0.01, "Frozen hand during " + kind)
	for action: String in ["craft", "duel", "idle"]:
		actor.set_server_state(next, action)
		for i in 50:
			actor._process(1.0 / 60)
		for prop in actor._props.values():
			_check(not prop.visible, "Tool remained visible during " + action)
		for i in rig.get_bone_count():
			_check(rig.get_bone_global_pose(i).is_finite(), "Invalid joint pose")
	_check(rig.get_bone_pose_rotation(knee).get_angle() < 0.01, "Idle knee remained bent")
	actor.free()
	if failures == 0:
		print("Villager skin, fabrics, stride and activity transitions passed")
	quit(0 if failures == 0 else 1)
