extends Node3D
## Two local presentations of the shared village encounter. Pulse, injuries,
## recovery and rest always follow incoming state.

var monster_id := ""
var _body := Node3D.new()
var _wings: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _light := OmniLight3D.new()
var _rim := MeshInstance3D.new()
var _mark := StandardMaterial3D.new()
var _aura := StandardMaterial3D.new()
var _phase := 0.0
var _warning := false
var _flinch := 0.0
var _lunge := 0.0
var _spark := 0.0
var _previous := {}
var _facing := 0.5
var _effects := Node3D.new()
var _magic: MeshInstance3D
var _source := Vector3.ZERO


func setup(id: String) -> void:
	monster_id = id
	name = "Creature_" + id
	add_child(_body)
	add_child(_effects)
	_body.add_child(_light)
	_mark.emission_enabled = true
	_mark.roughness = 0.32
	_light.omni_range = 1.7
	_light.position.y = 0.16
	_aura.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_aura.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var rim_mesh := TorusMesh.new()
	rim_mesh.outer_radius = 0.55
	rim_mesh.inner_radius = 0.53
	rim_mesh.rings = 48
	rim_mesh.ring_segments = 6
	_rim.mesh = rim_mesh
	_rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rim.material_override = _aura
	_rim.position.y = 0.035
	add_child(_rim)
	var spark := _surface("9bdaff")
	spark.emission_enabled = true
	spark.emission = Color("539fff")
	spark.emission_energy_multiplier = 4.0
	_magic = _ellipsoid(_effects, Vector3.ZERO, Vector3.ONE * 0.118, spark)
	_magic.hide()
	if id == "glimmer":
		_moth()
	else:
		_mireback()


func _surface(hex: String) -> StandardMaterial3D:
	var surface := StandardMaterial3D.new()
	surface.albedo_color = Color(hex)
	surface.roughness = 0.76
	return surface


func _ellipsoid(parent: Node3D, center: Vector3, radii: Vector3, mat: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 28
	mesh.rings = 16
	part.mesh = mesh
	part.scale = radii
	part.position = center
	part.material_override = mat
	parent.add_child(part)
	return part


func _moth() -> void:
	var velvet := _surface("25213a")
	var mane := _surface("dab68d")
	var gold := _surface("c38a4e")
	_ellipsoid(_body, Vector3(0, -0.04, -0.14), Vector3(0.093, 0.084, 0.25), velvet)
	_ellipsoid(_body, Vector3(0, 0, 0.06), Vector3(0.138, 0.14, 0.18), mane)
	_ellipsoid(_body, Vector3(0, 0.018, 0.214), Vector3(0.11, 0.097, 0.103), velvet)
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode cull_disabled;
void fragment() {
	vec2 p = vec2(UV.x, UV.y - 0.5);
	float ocellus = length((p - vec2(0.71, 0.025)) * vec2(1.0, 0.72));
	float edge = abs(p.y) * 2.0;
	float vein = smoothstep(0.935, 0.99, cos((p.y + 0.12 * sin(p.x * 3.3)) * 53.0));
	float dust = fract(sin(dot(floor(UV * 210.0), vec2(7.73, 33.77))) * 927.7);
	vec3 c = mix(vec3(0.045,0.015,0.12),vec3(0.055,0.57,0.65),p.x);
	c *= 0.77 + 0.23 * dust - 0.43 * vein;
	c = mix(c,vec3(0.031,0.018,0.076),smoothstep(0.74,0.94,edge));
	if (ocellus < 0.124) {c = vec3(0.99,0.62,0.19);}
	if (ocellus < 0.098) {c = vec3(0.038,0.012,0.088);}
	if (ocellus < 0.063) {c = vec3(0.39,0.90,1.0);}
	if (edge > 0.94 || p.x > 0.975) {c = vec3(0.86,0.45,0.10);}
	ALBEDO = c;
	EMISSION = c * 0.54;
	ROUGHNESS = 0.61;
}
"""
	var membrane := ShaderMaterial.new()
	membrane.shader = shader
	for sign_value: int in [-1, 1]:
		var side := float(sign_value)
		_ellipsoid(_body, Vector3(side * 0.071, 0.041, 0.277), Vector3(0.045, 0.049, 0.042), _mark)
		var feeler := _ellipsoid(_body, Vector3(side * 0.094, 0.147, 0.264), Vector3(0.012, 0.128, 0.012), gold)
		feeler.rotation.z = -0.58 * side
		_ellipsoid(_body, Vector3(0.164 * side, 0.254, 0.264), Vector3.ONE * 0.024, _mark)
		for hind in [false, true]:
			var wing := MeshInstance3D.new()
			var surface := SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			for j in 23:
				var t := j / 22.0
				var span := pow(maxf(0.001, sin(t * PI)), 0.55)
				for k in 9:
					var across := k / 8.0
					var x := (0.57 if hind else 0.78) * t
					var z := (-0.42 if hind else 0.27) * t + span * (across - 0.5) * 0.51
					var y := 0.13 * t * t + 0.05 * span * sin(PI * across)
					surface.set_uv(Vector2(t, across))
					surface.set_normal(Vector3.UP)
					surface.add_vertex(Vector3(x * side, y, z))
					if j and k:
						var a := j * 9 + k - 10
						for idx: int in [a, a + 9, a + 1, a + 1, a + 9, a + 10]:
							surface.add_index(idx)
			wing.mesh = surface.commit()
			wing.material_override = membrane
			wing.position = Vector3(side * 0.042, 0.017, -0.09 if hind else 0.03)
			_body.add_child(wing)
			_wings.append(wing)


func _mireback() -> void:
	var skin := preload("res://assets/materials/leather.tres").duplicate() as StandardMaterial3D
	skin.albedo_color = Color("aa9761")
	skin.uv1_scale = Vector3.ONE * 0.65
	var armor := preload("res://assets/materials/bark.tres").duplicate() as StandardMaterial3D
	armor.albedo_color = Color("658451")
	armor.uv1_scale = Vector3.ONE * 0.61
	var ivory := _surface("ccb485")
	var dark := _surface("322824")
	var moss := _surface("7e993d")
	_ellipsoid(_body, Vector3.ZERO, Vector3(0.46, 0.33, 0.63), skin)
	_ellipsoid(_body, Vector3(0, 0.016, 0.54), Vector3(0.34, 0.25, 0.34), skin)
	_ellipsoid(_body, Vector3(0, -0.059, 0.766), Vector3(0.254, 0.145, 0.17), skin)
	for i in 5:
		var t := (i - 2) * 0.206
		var plate := _ellipsoid(_body, Vector3(0, 0.13 - t*t, t), Vector3(0.52 - 0.54*t*t, 0.311, 0.238), armor)
		plate.rotation.x = -0.32 + t
		var tuft := _ellipsoid(_body, Vector3(0, 0.42 - t*t, t), Vector3(0.075, 0.16, 0.072), moss)
		tuft.rotation.x = -0.59
	for sign_value: int in [-1, 1]:
		var side := float(sign_value)
		_ellipsoid(_body, Vector3(side * 0.233, 0.119, 0.727), Vector3(0.084, 0.052, 0.048), _mark)
		_ellipsoid(_body, Vector3(side * 0.098, -0.033, 0.918), Vector3(0.037, 0.025, 0.028), dark)
		var brow := _ellipsoid(_body, Vector3(side * 0.214, 0.188, 0.64), Vector3(0.16, 0.075, 0.17), armor)
		brow.rotation.z = 0.27 * side
		for j in 2:
			var leg := Node3D.new()
			leg.position = Vector3(side * 0.335, -0.072, 0.335 if j == 0 else -0.36)
			_body.add_child(leg)
			_legs.append(leg)
			_ellipsoid(leg, Vector3(0, -0.122, 0), Vector3(0.176, 0.243, 0.164), skin)
			for k in 3:
				_ellipsoid(leg, Vector3((k - 1) * 0.086, -0.297, 0.115), Vector3(0.041, 0.046, 0.13), ivory)


func refresh(m: Dictionary, opponent: Vector3, technique: String) -> void:
	position = Grid.tile_to_world(Vector2i(m.x, m.y))
	visible = m.phase != "rest"
	_warning = m.phase == "duel" and m.pulse_in > 0 and m.pulse_in <= m.guard_steps
	if m.phase == "duel":
		var offset := opponent - position
		_facing = atan2(offset.x, offset.z)
		if _previous.get("hp", m.hp) > m.hp:
			_flinch = 0.32
			if technique == "spark":
				_source = opponent + Vector3.UP * 1.24 - position
				_spark = 0.29
		if _previous.get("pulse_in", 0) == 1 and m.pulse_in > 1:
			_lunge = 0.38
	else:
		_facing = 0.54
	_rim.visible = m.phase == "duel"
	var tint := Color("ff9231") if _warning else (Color("75e2fb") if monster_id == "glimmer" else Color("c7ed66"))
	_mark.albedo_color = tint
	_mark.emission = tint
	_light.light_color = tint
	_aura.albedo_color = Color(tint, 0.88)
	_previous = m


func aim_point() -> Vector3:
	return global_position + Vector3.UP * (1.13 if monster_id == "glimmer" else 0.55)


func _process(delta: float) -> void:
	if not visible:
		return
	_phase += delta
	_flinch = maxf(0.0, _flinch - delta)
	_lunge = maxf(0.0, _lunge - delta)
	_spark = maxf(0.0, _spark - delta)
	_magic.visible = _spark > 0.0
	var jump := sin(PI * _lunge / 0.38)
	var flinch := sin(PI * _flinch / 0.32)
	_body.rotation.y = lerp_angle(_body.rotation.y, _facing, 1.0 - exp(-delta * 9.0))
	_body.position = _body.basis.z * (0.32 * jump - 0.14 * flinch)
	_body.rotation.x = -0.28 * flinch + 0.17 * jump
	if monster_id == "glimmer":
		_body.position.y = 1.17 + 0.13 * sin(_phase * 3.2) + 0.05 * cos(_phase * 5.3)
		_body.rotation.z = sin(_phase * 2.24) * 0.17
		for wing in _wings:
			var lag := 0.39 if wing.position.z < 0.0 else 0.0
			wing.rotation.z = signf(wing.position.x) * (0.24 + 0.75 * sin(14.0 * _phase - lag))
	else:
		_body.position.y = 0.42 + 0.017 * sin(_phase * 3.74) + 0.13 * jump
		for leg in _legs:
			leg.rotation.x = 0.23 * jump * signf(leg.position.z)
	if _magic.visible:
		_magic.position = _body.position.lerp(_source, _spark / 0.29)
	var intensity := sin(_phase * 15.0) * 0.32 + 1.0
	_light.light_energy = 2.3 * intensity if _warning else 0.42
	_mark.emission_energy_multiplier = 2.8 * intensity if _warning else 1.2
	_rim.scale = Vector3.ONE * (1.04 + 0.14 * intensity if _warning else 1.0)
