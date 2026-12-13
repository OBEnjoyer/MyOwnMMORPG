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
var _fin_material: ShaderMaterial
var rhythm := ""
## DEV-031 Cairnweaver: the bell carapace, its knees and the three chain lights.
var _bell_material: ShaderMaterial
var _knees: Array[Node3D] = []
var _chain_lights: Array[MeshInstance3D] = []
var _chain_on := StandardMaterial3D.new()
var _chain_off := StandardMaterial3D.new()
var ward_chain := 0
## The bell's light for each beat: a warm toll, a cold echo, a violet aftertone.
const WEAVER_TINTS := {"toll": Color("ffd9a0"), "echo": Color("7fe8ff"), "aftertone": Color("c4a8ff")}
## The bell: ten thin ribs that glow on dark smoked glass (shared with the test).
const RIBS := 10.0
const RIB_EDGE := Vector2(0.9, 0.975)
const SHELL_CROWN := Color(0.17, 0.2, 0.26)
const SHELL_LIP := Color(0.07, 0.09, 0.13)
## DEV-040 Racehob: its paddle tail, the splash ring each knock throws, and how
## many knocks it has struck in the current beat (from the server's "knockN").
var _tail: Node3D
var _splash: MeshInstance3D
var _splash_material := StandardMaterial3D.new()
var _knock := 0.0
var _splash_age := 0.0
var knocks := 0
var _tail_lift := 0.1
const KNOCK_TICKS := 3
const KNOCK_TIME := 0.34
const SPLASH_TIME := 0.7
const WATER_Y := -0.13
## The Kingfisher blue it felts into its mane (the dyer's own colour).
const STOLEN_BLUE := Color("2b78a6")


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
	elif id == "veil":
		_veilfin()
	elif id == "weaver":
		_cairnweaver()
	elif id == "racehob":
		_racehob()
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


## DEV-040: the Racehob of the millrace, an original otter-long creature lying
## along the sluice beam. A slick dark pelt felted down the spine into a mane
## of stolen Kingfisher blue, a broad flat paddle of a tail, and round eyes
## that throw back lamplight. Its tail knocks are its warning (see _paddle).
func _racehob() -> void:
	_light.omni_range = 1.3
	_light.position = Vector3(0, 0.06, 0.3)
	_rim.position.y = WATER_Y + 0.015   # a ring on the water round the sluice
	var pelt := preload("res://assets/materials/leather.tres").duplicate() as StandardMaterial3D
	pelt.albedo_color = Color("3b302a")
	pelt.uv1_scale = Vector3.ONE * 1.4
	pelt.roughness = 0.34
	pelt.metallic_specular = 0.8   # still wet from the race
	var belly := _surface("6a5747")
	belly.roughness = 0.5
	var dark := _surface("15100e")
	dark.roughness = 0.25
	var blue := _surface(STOLEN_BLUE.to_html(false))
	blue.roughness = 0.62
	# a long low body: haunch, torso, shoulders, neck and a blunt head
	_ellipsoid(_body, Vector3(0, -0.005, -0.15), Vector3(0.105, 0.088, 0.13), pelt)
	_ellipsoid(_body, Vector3(0, 0.0, 0.0), Vector3(0.098, 0.084, 0.19), pelt)
	_ellipsoid(_body, Vector3(0, -0.032, 0.02), Vector3(0.082, 0.06, 0.17), belly)
	_ellipsoid(_body, Vector3(0, 0.012, 0.17), Vector3(0.088, 0.08, 0.1), pelt)
	_ellipsoid(_body, Vector3(0, 0.035, 0.26), Vector3(0.07, 0.066, 0.075), pelt)
	_ellipsoid(_body, Vector3(0, 0.045, 0.32), Vector3(0.074, 0.064, 0.072), pelt)
	_ellipsoid(_body, Vector3(0, 0.022, 0.385), Vector3(0.048, 0.036, 0.05), pelt)
	_ellipsoid(_body, Vector3(0, 0.03, 0.43), Vector3(0.018, 0.014, 0.012), dark)
	for sign_value: int in [-1, 1]:
		var side := float(sign_value)
		_ellipsoid(_body, Vector3(side * 0.042, 0.068, 0.36), Vector3.ONE * 0.019, _mark)
		_ellipsoid(_body, Vector3(side * 0.05, 0.1, 0.3), Vector3(0.018, 0.016, 0.011), pelt)
		for w in 3:
			var whisker := _ellipsoid(_body, Vector3(side * 0.07, 0.018 - w * 0.008, 0.4), Vector3(0.0025, 0.0025, 0.055), belly)
			whisker.rotation = Vector3(0.12 * (w - 1), side * 1.05, 0)
		for j in 2:
			var leg := Node3D.new()
			leg.position = Vector3(side * 0.07, -0.05, 0.16 if j == 0 else -0.16)
			_body.add_child(leg)
			_legs.append(leg)
			_ellipsoid(leg, Vector3(0, -0.025, 0), Vector3(0.034, 0.045, 0.04), pelt)
			_ellipsoid(leg, Vector3(side * 0.01, -0.062, 0.03), Vector3(0.034, 0.012, 0.045), dark)
	# the stolen blue: felted tufts down the spine and loose threads off them
	for i in 9:
		var z := 0.27 - i * 0.065
		var tuft := _ellipsoid(_body, Vector3(0, 0.082 + 0.012 * sin(i * 0.9), z), Vector3(0.03, 0.024, 0.05), blue)
		tuft.rotation.x = -0.35
		if i % 3 == 1:
			var thread := _ellipsoid(_body, Vector3((i % 2 - 0.5) * 0.06, 0.07, z - 0.06), Vector3(0.0035, 0.0035, 0.09), blue)
			thread.rotation = Vector3(-0.2, (i % 2 - 0.5) * 0.8, 0)
	_tail = Node3D.new()
	_tail.name = "Tail"
	_tail.position = Vector3(0, 0.0, -0.25)
	_body.add_child(_tail)
	_ellipsoid(_tail, Vector3(0, 0, -0.06), Vector3(0.05, 0.04, 0.09), pelt)
	_ellipsoid(_tail, Vector3(0, -0.005, -0.21), Vector3(0.085, 0.018, 0.13), dark)
	var trail := _ellipsoid(_tail, Vector3(0.03, 0.012, -0.2), Vector3(0.003, 0.003, 0.14), blue)
	trail.rotation.y = 0.25
	_splash = MeshInstance3D.new()
	_splash.name = "Splash"
	var ring := TorusMesh.new()
	ring.outer_radius = 0.16
	ring.inner_radius = 0.145
	ring.rings = 32
	ring.ring_segments = 4
	_splash.mesh = ring
	_splash.top_level = true
	_splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_splash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_splash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_splash_material.albedo_color = Color(0.92, 0.97, 1.0, 0.0)
	_splash.material_override = _splash_material
	_splash.hide()
	_effects.add_child(_splash)


## DEV-040: how many tail knocks the Racehob has struck in the current beat.
## Knocks fall every three ticks of the pulse countdown and the pulse lands on
## the beat where the next knock would fall, so "knock3" knocks at 9, 6 and 3.
static func knocks_struck(m: Dictionary) -> int:
	var r := str(m.get("rhythm", ""))
	if m.get("phase") != "duel" or not r.begins_with("knock"):
		return 0
	var n := clampi(int(r.substr(5)), 1, 3)
	var left := int(m.get("pulse_in", 0))
	return clampi(n - ceili(left / float(KNOCK_TICKS)) + 1, 0, n)


## The knocks this beat holds (1 to 3), or 0 outside a knocking duel.
func knocks_due() -> int:
	return clampi(int(rhythm.substr(5)), 1, 3) if rhythm.begins_with("knock") and _rim.visible else 0


## An original night ray from the Starwell: a soft indigo disc with chained
## fin segments that carry a travelling wave, luminous spots and a lantern
## tail tip. It hovers about a metre up so it reads from the gate at night.
func _veilfin() -> void:
	_light.omni_range = 3.4
	_light.position = Vector3(0, -0.12, 0)
	var skin := _surface("1f2347")
	skin.roughness = 0.42
	skin.metallic_specular = 0.7
	var belly := _surface("c9d3e6")
	belly.roughness = 0.5
	_ellipsoid(_body, Vector3(0, 0.0, 0.02), Vector3(0.24, 0.075, 0.46), skin)
	_ellipsoid(_body, Vector3(0, -0.022, 0.03), Vector3(0.22, 0.05, 0.42), belly)
	_ellipsoid(_body, Vector3(0, 0.04, 0.2), Vector3(0.12, 0.05, 0.16), skin)
	for sign_value: int in [-1, 1]:
		var side := float(sign_value)
		_ellipsoid(_body, Vector3(side * 0.085, 0.06, 0.3), Vector3(0.03, 0.026, 0.032), _mark)
		var lobe := _ellipsoid(_body, Vector3(side * 0.07, -0.01, 0.45), Vector3(0.035, 0.022, 0.09), skin)
		lobe.rotation.y = -0.3 * side
	for i in 5:
		_ellipsoid(_body, Vector3((i % 2 - 0.5) * 0.09, 0.07, 0.1 - i * 0.07), Vector3.ONE * 0.017, _mark)
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 tint = vec3(0.37, 0.86, 1.0);
uniform float glow = 1.0;
varying vec3 up_world;
varying vec3 at_world;
void vertex() {
	// The fin mesh normal is its local up; decide top or underside by where
	// the camera is, independent of triangle winding.
	up_world = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	at_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float span = UV.x;
	float chord = UV.y;
	float edge = max(smoothstep(0.82, 1.0, chord), smoothstep(0.9, 1.0, span));
	vec2 cell = floor(vec2(span * 9.0, chord * 6.0));
	float h = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	vec2 f = fract(vec2(span * 9.0, chord * 6.0)) - 0.5;
	float spot = (h > 0.62) ? 1.0 - smoothstep(0.1, 0.2, length(f)) : 0.0;
	vec3 top = mix(vec3(0.07, 0.08, 0.2), vec3(0.12, 0.1, 0.27), span);
	vec3 under = vec3(0.72, 0.78, 0.88);
	bool above = dot(CAMERA_POSITION_WORLD - at_world, up_world) > 0.0;
	vec3 c = above ? top : under;
	c *= 0.86 + 0.14 * sin(span * 31.0 + chord * 4.0);
	float lit = above ? max(spot, edge) : edge * 0.6;
	c = mix(c, tint, lit * 0.7);
	ALBEDO = c;
	EMISSION = tint * lit * glow;
	ROUGHNESS = 0.45;
}
"""
	var membrane := ShaderMaterial.new()
	membrane.shader = shader
	_fin_material = membrane
	for sign_value: int in [-1, 1]:
		var side := float(sign_value)
		var parent: Node3D = _body
		var root_x := 0.2
		for k in 3:
			var joint := Node3D.new()
			joint.position = Vector3(side * root_x, 0.0, 0.0)
			parent.add_child(joint)
			var fin := MeshInstance3D.new()
			fin.mesh = _fin_segment(k, side)
			fin.material_override = membrane
			joint.add_child(fin)
			_wings.append(joint)
			parent = joint
			root_x = 0.26
	var tail := Node3D.new()
	tail.position = Vector3(0, 0.0, -0.42)
	_body.add_child(tail)
	_legs.append(tail)
	var whip := _ellipsoid(tail, Vector3(0, 0, -0.24), Vector3(0.014, 0.011, 0.26), skin)
	whip.rotation.x = 0.05
	_ellipsoid(tail, Vector3(0, 0.006, -0.52), Vector3(0.03, 0.024, 0.042), _mark)


## One fin segment from root (k = 0) to tip (k = 2): a swept, tapering
## membrane. UV.x runs along the whole fin span, UV.y across the chord.
func _fin_segment(k: int, side: float) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var width := 0.26
	var cols := 6
	var rows := 7
	for j in cols + 1:
		var t := j / float(cols)
		var g := (k + t) / 3.0   # position along the whole fin, 0 root..1 tip
		var chord := lerpf(0.8, 0.06, pow(g, 0.8))
		var lead := lerpf(0.34, -0.06, g)   # leading edge sweeps back to the tip
		for r in rows + 1:
			var a := r / float(rows)
			var z := lead - chord * a
			var y := 0.035 * (1.0 - g) * sin(PI * a)
			surface.set_uv(Vector2(g, a))
			surface.set_normal(Vector3.UP)
			surface.add_vertex(Vector3(side * t * width, y, z))
			if j and r:
				var i := j * (rows + 1) + r
				var tri := [i - rows - 2, i - 1, i - rows - 1, i - rows - 1, i - 1, i]
				if side < 0.0:
					tri = [i - rows - 2, i - rows - 1, i - 1, i - rows - 1, i, i - 1]
				for idx: int in tri:
					surface.add_index(idx)
	return surface.commit()


## DEV-031 Cairnweaver: a bell of pale glass-like carapace, ribbed with cold
## light, carried high on six long jointed legs. A glowing core hangs inside
## the bell like a clapper. Three lights on the lip count the ward chain.
func _cairnweaver() -> void:
	_light.omni_range = 3.2
	_light.position = Vector3(0, 0.12, 0)
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 tint = vec3(0.56, 0.82, 1.0);
uniform float glow = 1.0;
const float RIBS = %.1f;
const vec2 RIB_EDGE = vec2(%.3f, %.3f);
const vec3 SHELL_CROWN = vec3(%.3f, %.3f, %.3f);
const vec3 SHELL_LIP = vec3(%.3f, %.3f, %.3f);
void fragment() {
	float around = UV.x;
	float down = UV.y;
	// thin glowing ribs on dark glass, strongest toward the lip
	float rib = smoothstep(RIB_EDGE.x, RIB_EDGE.y, abs(fract(around * RIBS) - 0.5) * 2.0) * smoothstep(0.05, 0.4, down);
	float band = smoothstep(0.58, 0.61, down) * (1.0 - smoothstep(0.63, 0.66, down));
	float lip = smoothstep(0.86, 0.91, down) * (1.0 - smoothstep(0.95, 0.99, down));
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);   // the silhouette catches the inner light
	vec3 shell = mix(SHELL_CROWN, SHELL_LIP, down);
	shell *= 0.92 + 0.08 * sin(around * 120.0 + down * 9.0);
	float lit = max(max(rib, band * 0.8), lip);
	float inner = FRONT_FACING ? 0.0 : 0.22;   // the hollow inside glows faintly
	ALBEDO = mix(shell, tint * 0.5, lit * 0.5);
	EMISSION = tint * (lit * glow + edge * 0.35 * glow + inner + 0.03);
	ROUGHNESS = 0.12;
	METALLIC = 0.05;
	SPECULAR = 0.9;
}
""" % [RIBS, RIB_EDGE.x, RIB_EDGE.y, SHELL_CROWN.r, SHELL_CROWN.g, SHELL_CROWN.b, SHELL_LIP.r, SHELL_LIP.g, SHELL_LIP.b]
	_bell_material = ShaderMaterial.new()
	_bell_material.shader = shader
	var bell := MeshInstance3D.new()
	bell.name = "Bell"
	bell.mesh = bell_mesh()
	bell.material_override = _bell_material
	_body.add_child(bell)
	_ellipsoid(_body, Vector3(0, 0.12, 0), Vector3(0.11, 0.15, 0.11), _mark)   # the clapper core
	_ellipsoid(_body, Vector3(0, 0.34, 0), Vector3(0.05, 0.12, 0.05), _mark)
	var limb := _surface("262b35")
	limb.roughness = 0.35
	limb.metallic_specular = 0.7
	for i in 6:
		var a := TAU * (i + 0.5) / 6.0
		var hip := Node3D.new()
		hip.position = Vector3(sin(a) * 0.3, -0.04, cos(a) * 0.3)
		hip.rotation.y = a - PI * 0.5   # local +X points out from the bell
		_body.add_child(hip)
		_legs.append(hip)
		var femur := _ellipsoid(hip, Vector3(0.21, 0.12, 0), Vector3(0.242, 0.055, 0.055), limb)
		femur.rotation.z = 0.519
		var knee := Node3D.new()
		knee.position = Vector3(0.42, 0.24, 0)
		hip.add_child(knee)
		_knees.append(knee)
		_ellipsoid(knee, Vector3.ZERO, Vector3.ONE * 0.062, limb)
		var tibia := _ellipsoid(knee, Vector3(0.14, -0.56, 0), Vector3(0.042, 0.578, 0.042), limb)
		tibia.rotation.z = 0.245
		_ellipsoid(knee, Vector3(0.28, -1.12, 0), Vector3(0.05, 0.025, 0.035), _mark)   # a glassy foot
	for m in [_chain_on, _chain_off]:
		m.emission_enabled = true
		m.roughness = 0.2
	_chain_on.albedo_color = Color("fff1c4")
	_chain_on.emission = Color("ffe08a")
	_chain_on.emission_energy_multiplier = 4.0
	_chain_off.albedo_color = Color("39404c")
	_chain_off.emission = Color("1a2a3a")
	_chain_off.emission_energy_multiplier = 0.4
	for k in 3:
		var a := (k - 1) * 0.42
		var light := _ellipsoid(_body, Vector3(sin(a) * 0.6, -0.02, cos(a) * 0.6), Vector3.ONE * 0.04, _chain_off)
		light.name = "Chain%d" % k
		_chain_lights.append(light)


## Share of the outer carapace (crown to lip, all the way round) lit above
## half strength by the ribs, the band and the lip, as the shader draws it.
static func bell_lit_share() -> float:
	var lit := 0
	var total := 0
	for j in 60:
		var down := (j + 0.5) / 60.0
		var band := smoothstep(0.58, 0.61, down) * (1.0 - smoothstep(0.63, 0.66, down))
		var lip := smoothstep(0.86, 0.91, down) * (1.0 - smoothstep(0.95, 0.99, down))
		for i in 400:
			var around := (i + 0.5) / 400.0
			var rib := smoothstep(RIB_EDGE.x, RIB_EDGE.y, absf(fposmod(around * RIBS, 1.0) - 0.5) * 2.0) * smoothstep(0.05, 0.4, down)
			if maxf(maxf(rib, band * 0.8), lip) > 0.5:
				lit += 1
			total += 1
	return float(lit) / total


## The carapace as a lathe: a domed crown flaring to a lip, closed by an
## inner wall, about 1.2 m across. UV.x runs around it, UV.y from crown to lip.
static func bell_mesh() -> ArrayMesh:
	var outer := [Vector2(0.0, 0.66), Vector2(0.16, 0.64), Vector2(0.3, 0.57), Vector2(0.39, 0.44), Vector2(0.43, 0.28),
		Vector2(0.47, 0.13), Vector2(0.54, 0.02), Vector2(0.62, -0.05)]
	var inner := [Vector2(0.58, -0.03), Vector2(0.5, 0.05), Vector2(0.41, 0.2), Vector2(0.36, 0.38), Vector2(0.27, 0.5), Vector2(0.0, 0.56)]
	var profile: Array = outer + inner
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 40
	var rows: int = profile.size()
	for j in rows:
		var p: Vector2 = profile[j]
		var v := float(j) / (outer.size() - 1) if j < outer.size() else 1.0
		for i in segs + 1:
			var a := TAU * i / segs
			st.set_uv(Vector2(float(i) / segs, v))
			st.add_vertex(Vector3(sin(a) * p.x, p.y, cos(a) * p.x))
	for j in rows - 1:
		for i in segs:
			var a := j * (segs + 1) + i
			var c := a + segs + 1
			for idx in [a, a + 1, c, a + 1, c + 1, c]:   # clockwise from outside: Godot's front face
				st.add_index(idx)
	st.generate_normals()
	return st.commit()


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
		_facing = PI * 0.5 if monster_id == "racehob" else 0.54   # the Racehob lies along its beam
	_rim.visible = m.phase == "duel"
	rhythm = str(m.get("rhythm", ""))
	if monster_id == "racehob":
		var struck := knocks_struck(m)
		if struck > knocks:
			_strike_knock()
		knocks = struck
	var tint := Color("ff9231") if _warning else (Color("75e2fb") if monster_id == "glimmer" else Color("c7ed66"))
	if monster_id == "racehob" and not _warning:
		tint = Color("ffcf6e")   # eyeshine: lamplight thrown back
	if monster_id == "veil" and not _warning:
		tint = Color("b49cff") if rhythm == "rush" else Color("5fdcff")
	if monster_id == "weaver":
		ward_chain = clampi(int(m.get("ward_chain", 0)), 0, 3) if m.phase == "duel" else 0
		for k in _chain_lights.size():
			_chain_lights[k].material_override = _chain_on if k < ward_chain else _chain_off
		if not _warning:
			tint = WEAVER_TINTS.get(rhythm, Color("8fd0ff"))
	if _bell_material != null:
		_bell_material.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	if _fin_material != null:
		_fin_material.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	_mark.albedo_color = tint
	_mark.emission = tint
	_light.light_color = tint
	_aura.albedo_color = Color(tint, 0.88)
	_previous = m


func aim_point() -> Vector3:
	return global_position + Vector3.UP * {"glimmer": 1.13, "veil": 1.0, "weaver": 1.15, "racehob": 0.3}.get(monster_id, 0.55)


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
	elif monster_id == "veil":
		_glide(jump)
	elif monster_id == "weaver":
		_weave(jump)
	elif monster_id == "racehob":
		_paddle(delta, jump)
	else:
		_body.position.y = 0.42 + 0.017 * sin(_phase * 3.74) + 0.13 * jump
		for leg in _legs:
			leg.rotation.x = 0.23 * jump * signf(leg.position.z)
	if _magic.visible:
		_magic.position = _body.position.lerp(_source, _spark / 0.29)
	var intensity := sin(_phase * 15.0) * 0.32 + 1.0
	_light.light_energy = 2.3 * intensity if _warning else (0.9 if monster_id == "veil" or monster_id == "weaver" else 0.42)
	_mark.emission_energy_multiplier = 2.8 * intensity if _warning else 1.2
	_rim.scale = Vector3.ONE * (1.04 + 0.14 * intensity if _warning else 1.0)
	if _fin_material != null:
		_fin_material.set_shader_parameter("glow", 2.4 * intensity if _warning else 0.9 + 0.3 * sin(_phase * fin_rate()))
	if _bell_material != null:
		_bell_material.set_shader_parameter("glow", 2.6 * intensity if _warning else 0.9 + 0.35 * sin(_phase * weave_rate()) + 0.4 * ward_chain)


## Wing beat rate (radians per second): slow and wide in a swell, quick and
## tight in a rush.
func fin_rate() -> float:
	return 5.2 if rhythm == "rush" else 2.1


func _glide(jump: float) -> void:
	var rush := rhythm == "rush"
	var amp := 0.09 if rush else 0.15   # per segment; three segments add up at the tip
	var rate := fin_rate()
	_body.position.y = 1.0 + 0.07 * sin(_phase * rate) + 0.04 * cos(_phase * 0.7) + 0.12 * jump
	_body.rotation.z = sin(_phase * 0.6) * (0.06 if rush else 0.11)
	var curl := -0.16 if _warning else 0.03
	for i in _wings.size():
		var joint: Node3D = _wings[i]
		var k := i % 3
		var side := 1.0 if i < 3 else -1.0
		joint.rotation.z = side * ((curl if k == 0 else curl * 0.5) + amp * sin(rate * _phase - k * 0.9))
	for tail in _legs:
		tail.rotation.y = sin(_phase * rate * 0.5) * 0.25
		tail.rotation.x = 0.1 + 0.08 * sin(_phase * rate - 1.6)


## Rocking rate (radians per second): a slow toll, a quicker echo and a
## shivering aftertone, so each beat reads before its warning.
func weave_rate() -> float:
	return {"toll": 1.4, "echo": 2.6, "aftertone": 4.4}.get(rhythm, 1.8)


func _weave(jump: float) -> void:
	var rate := weave_rate()
	_body.position.y = 0.95 + 0.035 * sin(_phase * rate) + 0.1 * jump
	_body.rotation.z = sin(_phase * rate * 0.5) * (0.08 if rhythm == "toll" else 0.035)
	if rhythm == "aftertone":
		_body.rotation.z += sin(_phase * 23.0) * 0.012   # the shiver after the note
	var crouch := 0.1 if _warning else 0.0   # it gathers itself before a pulse
	for i in _legs.size():
		var step := 0.07 * sin(_phase * rate + i * PI / 3.0)
		_legs[i].rotation.z = step - crouch
		_knees[i].rotation.z = -0.6 * (step - crouch)


## DEV-040: the Racehob lies low on the beam with a lazy tail. In a duel it
## lifts the tail high before each knock, brings it down hard on the beat and
## throws a splash ring. After the last knock the tail stays low and the body
## gathers itself, because the pulse lands where the next knock would fall.
func _paddle(delta: float, jump: float) -> void:
	_knock = maxf(0.0, _knock - delta)
	_splash_age = maxf(0.0, _splash_age - delta)
	var due := knocks_due()
	var poised := due > 0 and knocks < due
	var settle := 0.08 + 0.07 * sin(_phase * 1.2) if due == 0 else 0.2
	_tail_lift = lerpf(_tail_lift, 1.05 if poised else settle, 1.0 - exp(-delta * 7.0))
	var down := 0.0
	if _knock > 0.0:
		var u := 1.0 - _knock / KNOCK_TIME
		down = smoothstep(0.0, 0.16, u) * (1.0 - smoothstep(0.16, 1.0, u))
	_tail.rotation.x = lerpf(_tail_lift, -0.3, down)
	_tail.rotation.y = sin(_phase * 1.7) * (0.04 if poised else 0.14)
	_body.position.y = WorldBuilder.SLUICE_TOP + 0.105 + 0.008 * sin(_phase * 2.3) + 0.09 * jump - (0.025 if _warning else 0.0)
	_body.rotation.x += 0.04 * _tail_lift   # the head dips a little as the tail goes up
	for leg in _legs:
		leg.rotation.x = 0.3 * jump * signf(leg.position.z)
	_splash.visible = _splash_age > 0.0
	if _splash.visible:
		var s := 1.0 - _splash_age / SPLASH_TIME
		_splash.scale = Vector3.ONE * (0.6 + 2.2 * s)
		_splash_material.albedo_color.a = 0.85 * (1.0 - s) * (1.0 - s)


## A knock: the paddle comes down behind the body and rings the water there.
func _strike_knock() -> void:
	_knock = KNOCK_TIME
	_splash_age = SPLASH_TIME
	var behind := _body.transform * (_tail.position + Vector3(0, 0, -0.3))
	var at := global_transform * behind if is_inside_tree() else transform * behind
	_splash.position = Vector3(at.x, WATER_Y + 0.012, at.z)
	_splash.scale = Vector3.ONE * 0.6
	_splash_material.albedo_color.a = 0.85
	_splash.show()
