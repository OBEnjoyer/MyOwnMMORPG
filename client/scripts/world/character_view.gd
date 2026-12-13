class_name CharacterView
extends Node3D
## A villager: chunky low-poly body with procedural walk, idle and gathering
## animation. Position eases toward the server's tile; it never decides where
## the character is.

const STEP_SECONDS := 0.25
const SNAP_DISTANCE := 3.0
const TUNICS := [Color("2f7378"), Color("b9573a"), Color("6a4c93"), Color("d9a441"), Color("3d7ab8"), Color("5f8f3a"), Color("a33d5c")]
const HAIRS := [Color("3b2a20"), Color("7a4a2a"), Color("d8b36a"), Color("a0522d"), Color("2b2b2b"), Color("c9c1b5")]
const SKINS := [Color("f1c7a1"), Color("d9a37a"), Color("a8714a"), Color("7a4e32"), Color("f5d6bc")]

var player_name := ""
var is_local := false
var tile := Vector2i.ZERO
var action := "idle"
var gather_target := Vector3.ZERO
var gather_kind := "tree"

var _body: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _axe: Node3D
var _pick: Node3D
var _label: Label3D
var _ring: MeshInstance3D
var _phase := 0.0
var _yaw := 0.0
var _speed := 0.0


func setup(p_name: String, p_local: bool, p_tile: Vector2i) -> void:
	player_name = p_name
	is_local = p_local
	tile = p_tile
	name = "Player_%s" % p_name
	position = Grid.tile_to_world(tile)
	var h := absi(hash(p_name.to_lower()))
	var tunic: Color = TUNICS[h % TUNICS.size()]
	var hair: Color = HAIRS[(h / 7) % HAIRS.size()]
	var skin: Color = SKINS[(h / 31) % SKINS.size()]
	_build(tunic, hair, skin)


func set_server_state(p_tile: Vector2i, p_action: String) -> void:
	tile = p_tile
	action = p_action


func _build(tunic: Color, hair: Color, skin: Color) -> void:
	_body = Node3D.new()
	add_child(_body)
	var torso := LowPoly.new(3)
	torso.add(LowPoly.cyl(0.17, 0.22, 0.42, 6), LowPoly.at(Vector3(0, 0.62, 0)), tunic, 0.0, 0.02)
	torso.add(LowPoly.cyl(0.235, 0.235, 0.06, 6), LowPoly.at(Vector3(0, 0.45, 0)), Color("5a3b26"))
	torso.add(LowPoly.box(Vector3(0.07, 0.06, 0.03)), LowPoly.at(Vector3(0, 0.45, 0.23)), Palette.BRASS)
	torso.add(LowPoly.ball(0.2, 7, 5), LowPoly.at(Vector3(0, 1.0, 0)), skin, 0.0, 0.0)
	torso.add(LowPoly.ball(0.215, 7, 4), LowPoly.at(Vector3(0, 1.06, -0.03), Vector3.ZERO, Vector3(1.0, 0.85, 1.0)), hair, 0.01, 0.03)
	torso.add(LowPoly.box(Vector3(0.05, 0.05, 0.02)), LowPoly.at(Vector3(-0.07, 1.0, 0.19)), Color("2b2420"))
	torso.add(LowPoly.box(Vector3(0.05, 0.05, 0.02)), LowPoly.at(Vector3(0.07, 1.0, 0.19)), Color("2b2420"))
	torso.add(LowPoly.cyl(0.14, 0.2, 0.06, 6), LowPoly.at(Vector3(0, 0.82, 0)), tunic.lightened(0.15))
	Palette.mesh_instance(torso.commit(), Palette.solid(), _body)
	_leg_l = _limb(Vector3(-0.09, 0.42, 0), Vector3(0.11, 0.4, 0.12), Color("4a3a2e"), Color("3a2a20"))
	_leg_r = _limb(Vector3(0.09, 0.42, 0), Vector3(0.11, 0.4, 0.12), Color("4a3a2e"), Color("3a2a20"))
	_arm_l = _limb(Vector3(-0.25, 0.8, 0), Vector3(0.09, 0.36, 0.09), tunic, skin)
	_arm_r = _limb(Vector3(0.25, 0.8, 0), Vector3(0.09, 0.36, 0.09), tunic, skin)
	_axe = _tool(true)
	_pick = _tool(false)
	_label = Label3D.new()
	_label.text = player_name
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.fixed_size = true
	_label.pixel_size = 0.0011
	_label.font_size = 26
	_label.outline_size = 10
	_label.modulate = Color("fff4d6") if is_local else Color("f2f2f2")
	_label.outline_modulate = Color(0.12, 0.09, 0.06, 0.9)
	_label.position = Vector3(0, 1.48, 0)
	_label.render_priority = 2
	add_child(_label)
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.3
	torus.outer_radius = 0.38
	torus.rings = 20
	torus.ring_segments = 3
	_ring.mesh = torus
	_ring.scale = Vector3(1, 0.12, 1)
	_ring.position.y = 0.025
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.material_override = Palette.overlay(Color(1.0, 0.85, 0.4, 0.9) if is_local else Color(0.75, 0.9, 1.0, 0.45))
	add_child(_ring)


func _limb(pivot: Vector3, size: Vector3, upper: Color, lower: Color) -> Node3D:
	var n := Node3D.new()
	n.position = pivot
	_body.add_child(n)
	var b := LowPoly.new(9)
	b.add(LowPoly.box(Vector3(size.x, size.y * 0.6, size.z)), LowPoly.at(Vector3(0, -size.y * 0.3, 0)), upper, 0.0, 0.0)
	b.add(LowPoly.box(Vector3(size.x * 0.92, size.y * 0.42, size.z * 0.92)), LowPoly.at(Vector3(0, -size.y * 0.78, 0.0)), lower, 0.0, 0.0)
	Palette.mesh_instance(b.commit(), Palette.solid(), n)
	return n


func _tool(is_axe: bool) -> Node3D:
	var n := Node3D.new()
	n.position = Vector3(0, -0.34, 0.05)
	n.rotation_degrees.x = 90
	_arm_r.add_child(n)
	var b := LowPoly.new(10)
	b.add(LowPoly.box(Vector3(0.035, 0.5, 0.035)), LowPoly.at(Vector3(0, 0.18, 0)), Palette.WOOD_LIGHT)
	if is_axe:
		b.add(LowPoly.box(Vector3(0.03, 0.14, 0.16)), LowPoly.at(Vector3(0, 0.38, 0.07)), Color("b8c0c4"))
	else:
		b.add(LowPoly.box(Vector3(0.03, 0.05, 0.36)), LowPoly.at(Vector3(0, 0.41, 0)), Color("8f969a"))
		b.add(LowPoly.cone(0.03, 0.08, 4), LowPoly.at(Vector3(0, 0.41, 0.21), Vector3(90, 0, 0)), Color("8f969a"))
	Palette.mesh_instance(b.commit(), Palette.solid(), n)
	n.visible = false
	return n


func _process(delta: float) -> void:
	var target := Grid.tile_to_world(tile)
	var to_target := target - position
	var flat := Vector2(to_target.x, to_target.z)
	if flat.length() > SNAP_DISTANCE:
		position = target
		flat = Vector2.ZERO
	var max_step := (1.0 / STEP_SECONDS) * 1.15 * delta
	if flat.length() > 0.001:
		var move := flat.limit_length(max_step)
		position.x += move.x
		position.z += move.y
		_yaw = lerp_angle(_yaw, atan2(flat.x, flat.y), clampf(delta * 14.0, 0.0, 1.0))
		_speed = lerpf(_speed, 1.0, clampf(delta * 10.0, 0.0, 1.0))
	else:
		_speed = lerpf(_speed, 0.0, clampf(delta * 8.0, 0.0, 1.0))
	var span := maxf(absf(to_target.x) + absf(to_target.z), 0.001)
	position.y = lerpf(position.y, target.y, clampf(delta * 10.0, 0.0, 1.0)) if span < 0.6 else lerpf(position.y, target.y, clampf(delta * 4.0, 0.0, 1.0))

	var gathering := action == "gather" and _speed < 0.3
	if gathering:
		var d := gather_target - position
		if Vector2(d.x, d.z).length() > 0.1:
			_yaw = lerp_angle(_yaw, atan2(d.x, d.z), clampf(delta * 10.0, 0.0, 1.0))
	rotation.y = _yaw
	_axe.visible = gathering and gather_kind == "tree"
	_pick.visible = gathering and gather_kind == "rock"

	if gathering:
		_phase += delta * 7.5
		var swing := (sin(_phase) * 0.5 + 0.5)
		_arm_r.rotation.x = lerpf(-2.6, -0.4, swing)
		_arm_l.rotation.x = lerpf(-1.4, -0.6, swing)
		_body.position.y = 0.0
		_body.rotation.x = lerpf(-0.05, 0.12, swing)
		_leg_l.rotation.x = 0.0
		_leg_r.rotation.x = 0.0
	elif _speed > 0.05:
		_phase += delta * 11.0
		var s := sin(_phase) * 0.7 * _speed
		_leg_l.rotation.x = s
		_leg_r.rotation.x = -s
		_arm_l.rotation.x = -s * 0.8
		_arm_r.rotation.x = s * 0.8
		_body.position.y = absf(cos(_phase)) * 0.05 * _speed
		_body.rotation.x = 0.06 * _speed
	else:
		_phase += delta * 2.0
		_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.0, delta * 10.0)
		_leg_r.rotation.x = lerpf(_leg_r.rotation.x, 0.0, delta * 10.0)
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, 0.0, delta * 10.0)
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, 0.0, delta * 10.0)
		_body.position.y = sin(_phase) * 0.008
		_body.rotation.x = lerpf(_body.rotation.x, 0.0, delta * 8.0)
	_ring.rotation.y += delta * (0.8 if is_local else 0.0)


func is_moving() -> bool:
	return _speed > 0.05
