extends Node3D
## A river light. The glow follows the server's guard window.

var _lantern := Node3D.new()
var _glow := OmniLight3D.new()
var _glass := StandardMaterial3D.new()
var _wings: Array[MeshInstance3D] = []
var _clock := 0.0
var _pulse := false


func _ready() -> void:
	name = "ReedSprite"
	hide()
	add_child(_lantern)
	_glass.emission_enabled = true
	_glass.roughness = 0.28
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color("d8ad53")
	brass.metallic = 0.65
	brass.roughness = 0.35
	var heart := MeshInstance3D.new()
	var orb := SphereMesh.new()
	orb.radius = 0.115
	orb.height = 0.31
	heart.mesh = orb
	heart.material_override = _glass
	_lantern.add_child(heart)
	for sign_value: int in [-1, 1]:
		var rim := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.129
		torus.outer_radius = 0.148
		rim.mesh = torus
		rim.rotation = Vector3(0.79, sign_value * 0.64, 0)
		rim.material_override = brass
		_lantern.add_child(rim)
		for i in 2:
			var fin := MeshInstance3D.new()
			fin.mesh = orb
			fin.material_override = _glass
			fin.scale = Vector3(0.31, 1.16 - i * 0.24, 0.11)
			fin.position = Vector3(0.18 * sign_value, 0.13 - 0.19 * i, 0)
			fin.rotation.z = (-0.86 - 1.16 * i) * sign_value
			_lantern.add_child(fin)
			_wings.append(fin)
	_glow.omni_range = 1.8
	_lantern.add_child(_glow)


func refresh(e: Dictionary) -> void:
	visible = not e.is_empty() and e.phase != "rest"
	if not visible:
		return
	position = Grid.tile_to_world(Vector2i(e.x, e.y))
	_pulse = e.phase == "duel" and e.pulse_in <= e.guard_steps and not e.guarding
	var tint := Color("ffb447") if _pulse else Color("56eed7")
	_glass.albedo_color = tint
	_glass.emission = tint
	_glass.emission_energy_multiplier = 3.0 if _pulse else 0.85
	_glow.light_color = tint


func _process(delta: float) -> void:
	if not visible:
		return
	_clock += delta
	_lantern.position.y = 1.28 + 0.12 * sin(_clock * 3.0)
	_lantern.rotation.y = 0.62 * sin(_clock * 1.8)
	_lantern.scale = Vector3.ONE * (1.38 + 0.08 * sin(_clock * 12.0) if _pulse else 1.0)
	_glow.light_energy = 2.4 if _pulse else 0.6
	for wing in _wings:
		wing.rotation.y = signf(wing.position.x) * sin(_clock * 24.0) * 0.72
