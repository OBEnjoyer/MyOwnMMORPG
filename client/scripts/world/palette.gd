class_name Palette
extends RefCounted
## Shared materials. The colour constants and the low-poly vertex-colour
## shaders serve the transitional baseline props; the realistic pass uses Pbr. See docs in client/README.md.

const GRASS_A := Color("8cbf5a")
const GRASS_B := Color("6fa34a")
const GRASS_FAR := Color("5b8f43")
const MEADOW := Color("a6c766")
const PATH := Color("d6b98a")
const PATH_DARK := Color("bf9f72")
const SAND := Color("dcc898")
const RIVERBED := Color("6f8a74")
const CLIFF := Color("9a9483")
const STONE := Color("a7a296")
const STONE_DARK := Color("7f7a70")
const WALL := Color("f1e3c3")
const WALL_WARM := Color("ead2a8")
const TIMBER := Color("6e4a31")
const WOOD := Color("9a6b42")
const WOOD_LIGHT := Color("c49562")
const ROOF_TEAL := Color("2f7378")
const ROOF_TERRACOTTA := Color("b9573a")
const ROOF_SLATE := Color("51607a")
const BRASS := Color("d9a441")
const LEAF_A := Color("5f9e3f")
const LEAF_B := Color("7bb54a")
const LEAF_C := Color("4b8a3c")
const LEAF_AUTUMN := Color("d98f3b")
const PINE := Color("3f7a4a")
const TRUNK := Color("7a5236")
const ROCK := Color("9b978c")
const ROCK_DARK := Color("7e7a72")
const ORE := Color("e08a3c")
const WHEAT := Color("e2bd55")
const CROP_GREEN := Color("9cbc4c")
const WINDOW_GLOW := Color("ffcf7a")

static var _materials := {}


static func solid() -> ShaderMaterial:
	return _shader_mat("solid", 0.0)


static func foliage() -> ShaderMaterial:
	return _shader_mat("foliage", 0.045)


static func glow(color: Color = WINDOW_GLOW, energy: float = 2.2) -> StandardMaterial3D:
	var key := "glow_%s_%.2f" % [color.to_html(), energy]
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = energy
		m.roughness = 0.5
		_materials[key] = m
	return _materials[key]


static func water() -> ShaderMaterial:
	if not _materials.has("water"):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/water.gdshader")
		m.set_shader_parameter("wave_a", _wave_texture(19, 0.018, 5.0))
		m.set_shader_parameter("wave_b", _wave_texture(23, 0.04, 3.0))
		_materials["water"] = m
	return _materials["water"]


static func overlay(color: Color) -> StandardMaterial3D:
	var key := "overlay_%s" % color.to_html()
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = color
		m.no_depth_test = false
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.render_priority = 1
		_materials[key] = m
	return _materials[key]


static func particle() -> StandardMaterial3D:
	if not _materials.has("particle"):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = 0.9
		_materials["particle"] = m
	return _materials["particle"]


static func smoke() -> StandardMaterial3D:
	if not _materials.has("smoke"):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_materials["smoke"] = m
	return _materials["smoke"]


static func _wave_texture(seed_value: int, frequency: float, bump: float) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.frequency = frequency
	n.fractal_octaves = 3
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.as_normal_map = true
	tex.bump_strength = bump
	tex.generate_mipmaps = true
	tex.noise = n
	return tex


static func _shader_mat(key: String, sway: float) -> ShaderMaterial:
	if not _materials.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/lowpoly.gdshader")
		m.set_shader_parameter("sway", sway)
		_materials[key] = m
	return _materials[key]


static func mesh_instance(mesh: Mesh, material: Material, parent: Node3D = null, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if parent != null:
		parent.add_child(mi)
	return mi
