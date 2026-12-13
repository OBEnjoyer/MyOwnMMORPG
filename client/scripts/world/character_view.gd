class_name CharacterView
extends Node3D
## Render server state on an articulated villager. Only the server moves the tile
## or awards an activity. Poses, props, gaze and stride are client-side details.

const VILLAGER := preload("res://assets/characters/villager.glb")
const CLOTH := preload("res://assets/materials/linen.tres")
const HIDE := preload("res://assets/materials/leather.tres")
const SNAP_DISTANCE := 3.0
const STEP_SECONDS := 0.25
const COATS := ["388b90", "be6641", "86769f", "c7994d", "4b779d", "799558", "b1505d"]
const HAIR := ["422a1c", "72482b", "c19454", "813c20", "281e1a", "8e8277"]
const SKIN := ["e4af88", "c28a62", "965b3c", "643c29", "edb599"]
static var _materials := {}

var player_name := ""
var is_local := false
var tile := Vector2i.ZERO
var action := "idle"
var gather_target := Vector3.ZERO
var gather_kind := "tree"

var _rig: Skeleton3D
var _joints := {}
var _props := {}
var _clock := 0.0
var _stride := 0.0
var _speed := 0.0
var _activity_time := 0.0
var _weight := 0.0


func setup(p_name: String, p_local: bool, p_tile: Vector2i) -> void:
	player_name = p_name
	is_local = p_local
	tile = p_tile
	name = "Player_%s" % p_name
	position = Grid.tile_to_world(tile)
	var seed_value := absi(hash(p_name.to_lower()))
	_clock = float(seed_value % 200) * 0.09
	var model := VILLAGER.instantiate()
	add_child(model)
	_rig = model.find_children("*", "Skeleton3D", true, false)[0]
	for index in _rig.get_bone_count():
		_joints[_rig.get_bone_name(index)] = index
	var body: MeshInstance3D = _rig.find_children("*", "MeshInstance3D", true, false)[0]
	_dress(body, seed_value)
	var grip := BoneAttachment3D.new()
	_rig.add_child(grip)
	grip.bone_name = "WristR"
	for kind: String in ["tree", "rock", "fish"]:
		_props[kind] = _prop(grip, kind)
	_add_markers()


func set_server_state(p_tile: Vector2i, p_action: String) -> void:
	tile = p_tile
	if action != p_action:
		_activity_time = 0.0
	action = p_action


func is_moving() -> bool:
	return _speed > 0.05


func _dress(body: MeshInstance3D, h: int) -> void:
	var coat := Color(COATS[h % COATS.size()])
	var hair := Color(HAIR[(h >> 5) % HAIR.size()])
	var skin := Color(SKIN[(h >> 11) % SKIN.size()])
	var colors := {
		"Coat": coat, "Breeches": Color("544b45"), "Hide": Color("b77e59"),
		"Strap": Color("f8ce91"), "Sole": Color("412d23"), "Edge": Color("dba967"),
		"Brass": Color("e6b36c"), "Enamel": Color("245662"), "Skin": skin,
		"Lip": skin.lerp(Color("963933"), 0.45), "Eye": Color("e4d5bf"),
		"Lash": Color("211717"), "Hair": hair, "HairLight": hair.lightened(0.12),
		"Cape": coat.darkened(0.36), "Collar": Color("d3ab78")
	}
	for i in body.mesh.get_surface_count():
		var part := body.mesh.surface_get_material(i).resource_name
		var fabric: StandardMaterial3D
		if part in ["Coat", "Breeches", "Cape", "Collar"]:
			fabric = CLOTH
		elif part in ["Hide", "Sole", "Strap"]:
			fabric = HIDE
		body.set_surface_override_material(i, _material(part, colors[part], fabric))


static func _material(part: String, tint: Color, fabric: StandardMaterial3D = null) -> StandardMaterial3D:
	var key := part + tint.to_html()
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		if fabric:
			# Use the skinned UVs so folds and seams stay anchored as limbs move.
			mat = fabric.duplicate()
			mat.uv1_triplanar = false
			mat.uv1_scale = Vector3.ONE
		mat.resource_name = part
		mat.albedo_color = tint
		mat.roughness = 1.0 if fabric else 0.79
		mat.metallic_specular = 0.18 if fabric else 0.42
		if part in ["Brass", "Steel", "Enamel", "Eye"]:
			mat.metallic = 0.68 if part in ["Brass", "Steel"] else 0.0
			mat.roughness = 0.29
		_materials[key] = mat
	return _materials[key]


func _add_markers() -> void:
	var label := Label3D.new()
	label.text = player_name
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.0009
	label.font_size = 22
	label.outline_size = 7
	label.modulate = Color("fff0c3") if is_local else Color("edf5ff")
	label.outline_modulate = Color("201f20")
	label.position.y = 2.10
	label.render_priority = 2
	add_child(label)
	if is_local:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.35
		torus.outer_radius = 0.375
		torus.rings = 48
		torus.ring_segments = 5
		ring.mesh = torus
		ring.scale.y = 0.18
		ring.position.y = 0.025
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.material_override = Palette.overlay(Color(1.0, 0.85, 0.44, 0.8))
		add_child(ring)


func _prop(grip: Node3D, kind: String) -> Node3D:
	var prop := Node3D.new()
	grip.add_child(prop)
	prop.position = Vector3(0.017, -0.087, 0.012)
	prop.rotation.x = PI * 0.5
	prop.visible = false
	var shaft := CylinderMesh.new()
	shaft.radial_segments = 12
	shaft.top_radius = 0.004 if kind == "fish" else 0.022
	shaft.bottom_radius = 0.019
	shaft.height = 1.38 if kind == "fish" else 0.58
	var handle := MeshInstance3D.new()
	handle.mesh = shaft
	handle.position.y = shaft.height * 0.5 - 0.12
	handle.material_override = _material("Handle", Color("a37047"))
	prop.add_child(handle)
	var tip := MeshInstance3D.new()
	if kind == "fish":
		var spool := CylinderMesh.new()
		spool.height = 0.045
		spool.bottom_radius = 0.04
		spool.top_radius = 0.04
		tip.mesh = spool
		tip.rotation.z = PI * 0.5
		tip.position = Vector3(0, 0.13, 0.037)
		tip.material_override = _material("Brass", Color("e6b36c"))
	else:
		var head := PrismMesh.new()
		head.size = Vector3(0.046, 0.16, 0.155) if kind == "tree" else Vector3(0.043, 0.075, 0.38)
		tip.mesh = head
		tip.position = Vector3(0, 0.415, 0.055 if kind == "tree" else 0.0)
		tip.material_override = _material("Steel", Color("a3a8a9"))
	prop.add_child(tip)
	return prop


func _process(delta: float) -> void:
	var target := Grid.tile_to_world(tile)
	var offset := target - position
	var flat := Vector2(offset.x, offset.z)
	if flat.length() > SNAP_DISTANCE:
		position = target
		flat = Vector2.ZERO
	var travel := flat.limit_length(delta * 1.15 / STEP_SECONDS)
	position += Vector3(travel.x, 0, travel.y)
	position.y = lerpf(position.y, target.y, 1.0 - exp(-delta * 10.0))
	_speed = move_toward(_speed, 1.0 if travel.length() > 0.001 else 0.0, delta * 7.0)
	var gathering := action == "gather" and _speed < 0.3
	if gathering:
		var facing := gather_target - position
		flat = Vector2(facing.x, facing.z)
	if flat.length() > 0.001:
		rotation.y = lerp_angle(rotation.y, atan2(flat.x, flat.y), 1.0 - exp(-delta * 14.0))
	for kind: String in _props:
		_props[kind].visible = gathering and kind == gather_kind
	_clock += delta
	_activity_time += delta
	_stride = fmod(_stride + travel.length() * TAU / 2.45, TAU)
	_weight = 1.0 - exp(-delta * 19.0)
	_pose(gathering)


func _rotate(joint: String, pitch: float, yaw := 0.0, roll := 0.0) -> void:
	var index: int = _joints[joint]
	var goal := Quaternion.from_euler(Vector3(pitch, yaw, roll))
	_rig.set_bone_pose_rotation(index, _rig.get_bone_pose_rotation(index).slerp(goal, _weight))


func _pose(gathering: bool) -> void:
	var breath := sin(_clock * 2.35)
	var stride := sin(_stride) * _speed
	var sway := sin(_clock * 1.35)
	var lean := 0.018 + 0.014 * breath + 0.14 * _speed
	var twist := 0.17 * stride + 0.025 * sway
	var gaze := sin(1.1 * _clock) * 0.16 * (1.0 - _speed)
	var nod := 0.035 * breath
	var right := -0.51 * stride + 0.06
	var left := 0.51 * stride + 0.06
	var bend_r := -0.18 - 0.74 * _speed
	var bend_l := bend_r
	var reach := 0.0
	var crouch := 0.0
	var beat := sin(_activity_time * 5.1)
	if gathering:
		gaze = 0.0
		match gather_kind:
			"fish":
				right = -0.39 - beat * 0.055
				bend_r = -0.68
				left = -0.27
				bend_l = -0.81 + beat * 0.21
				reach = 0.25
				nod = 0.24
				twist = -0.10
			"herb", "forage":
				crouch = 1.61 + 0.23 * beat
				lean = 1.16 + 0.15 * beat
				right = -1.32 + 0.20 * beat
				bend_r = -0.33 + 0.23 * beat
				left = -1.23
				twist = -0.27
				nod = 0.18
			_:
				var chop := gather_kind == "tree"
				var stroke := smoothstep(-0.84, 0.85, beat)
				lean = 0.10 + stroke * (0.22 if chop else 0.49)
				twist = lerpf(0.28, -0.24, stroke)
				right = lerpf(-1.38, -0.90, stroke)
				bend_r = lerpf(-1.08, -0.16, stroke)
				left = -0.26 - 0.37 * stroke
				bend_l = -0.6
				nod = 0.06 if chop else 0.28
	elif action == "duel":
		right = -0.75 + 0.39 * beat
		left = -0.75 - 0.39 * beat
		bend_r = -0.77
		bend_l = -0.77
		twist = beat * 0.28
		crouch = 0.34
	elif action in ["craft", "inlay", "trade"]:
		lean = 0.31
		right = -0.69
		left = -0.63
		bend_r = -0.92 + beat * 0.38
		bend_l = -0.82
		nod = 0.29
		reach = 0.21

	var pelvis: int = _joints["Pelvis"]
	var rest := _rig.get_bone_rest(pelvis).origin
	var bob := (-0.061 + 0.027 * cos(2.0 * _stride)) * _speed
	var shift := Vector3(0.026 * stride, bob + 0.004 * breath - 0.84 * (1.0 - cos(crouch * 0.5)), -0.08 * crouch)
	_rig.set_bone_pose_position(pelvis, _rig.get_bone_pose_position(pelvis).lerp(rest + shift, _weight))
	_rotate("Pelvis", 0.0, -stride * 0.085, stride * 0.035)
	_rotate("Chest", lean, twist, 0.022 * sway)
	_rotate("Head", nod - 0.62 * lean, gaze - 0.65 * twist, -0.025 * sway)
	_rotate("Mantle", 0.05 - 0.74 * lean + 0.22 * _speed + 0.047 * sin(_clock * 3.3), -twist * 0.6)
	_rotate("ArmR", right, 0.18 * reach, -0.058 + 0.02 * breath)
	_rotate("ArmL", left, -reach, 0.135 - 0.02 * breath)
	_rotate("ElbowR", bend_r, reach, 0.0)
	_rotate("ElbowL", bend_l, -reach, 0.0)
	_rotate("WristR", 0.81 if gathering and gather_kind in _props else 0.07, 0.0, 0.04 * beat)
	_rotate("WristL", 0.06, 0.0, -0.04 * beat)
	_leg("R", _stride, crouch, bob)
	_leg("L", _stride + PI, crouch, bob)


func _leg(side: String, phase: float, crouch: float, bob: float) -> void:
	# Solve the thigh and shin angles from ankle travel and pelvis height.
	# Rest pose already has a small knee bend. Lift only the returning foot.
	const LEG := 0.834
	var lift := maxf(0.0, cos(phase))
	var reach := 0.36 * sin(phase) * _speed
	var drop := LEG + bob - (0.007 + 0.20 * lift) * _speed
	var length_ratio := clampf(Vector2(reach, drop).length() / LEG, 0.0, 1.0)
	var knee := maxf(0.0, 2.0 * acos(length_ratio) - 0.11) + crouch
	var thigh := -atan2(reach, drop) - 0.5 * knee
	_rotate("Hip" + side, thigh)
	_rotate("Knee" + side, knee)
	_rotate("Ankle" + side, -thigh - knee + (0.32 * lift - 0.12 * sin(phase)) * _speed)
