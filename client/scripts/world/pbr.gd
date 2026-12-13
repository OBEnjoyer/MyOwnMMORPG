class_name Pbr
extends RefCounted
## Access to the shared CC0 material library and batching helpers for the
## realistic village. The library under res://assets/materials belongs to the
## materials track; this file only duplicates and tints those resources.

const LIBRARY := "res://assets/materials/%s.tres"
const KEYS := ["grass", "earth", "cobble", "rock", "timber", "bark", "masonry", "plaster", "slate", "linen", "leather"]

static var _cache := {}


const BARK_SHADER := preload("res://shaders/bark.gdshader")
static var _see_through: Array[ShaderMaterial] = []


## Library bark that dithers away between the camera and the player, like
## the leaves. uv overrides the texture scale (zero keeps the library's).
## Trees use it for trunks and branches (shaders/bark.gdshader);
## Occlusion feeds every copy through see_through_materials().
static func bark(tint: Color = Color.WHITE, uv := Vector3.ZERO) -> ShaderMaterial:
	var id := "bark-see|%s|%s" % [tint.to_html(), uv]
	if not _cache.has(id):
		var base: StandardMaterial3D = load(LIBRARY % "bark")
		var m := ShaderMaterial.new()
		m.shader = BARK_SHADER
		m.resource_name = "Bellwater bark"
		m.set_shader_parameter("albedo", base.albedo_color * tint)
		m.set_shader_parameter("albedo_tex", base.albedo_texture)
		m.set_shader_parameter("normal_tex", base.normal_texture)
		m.set_shader_parameter("roughness_tex", base.roughness_texture)
		m.set_shader_parameter("normal_scale", base.normal_scale)
		m.set_shader_parameter("uv_scale", base.uv1_scale if uv == Vector3.ZERO else uv)
		m.set_shader_parameter("sharpness", base.uv1_triplanar_sharpness)
		_cache[id] = m
		_see_through.append(m)
	return _cache[id]


## Every see-through bark material made so far, for Occlusion.
static func see_through_materials() -> Array[ShaderMaterial]:
	return _see_through


## A tinted copy of a library material. scale multiplies its texture density
## (above 1 = smaller texture features). Copies are shared per argument set.
static func material(key: String, tint: Color = Color.WHITE, scale: float = 1.0) -> StandardMaterial3D:
	var id := "%s|%s|%.3f" % [key, tint.to_html(), scale]
	if not _cache.has(id):
		var base: StandardMaterial3D = load(LIBRARY % key)
		var m: StandardMaterial3D = base.duplicate()
		m.albedo_color = base.albedo_color * tint
		m.uv1_scale = base.uv1_scale * scale
		_cache[id] = m
	return _cache[id]


## The three maps of a library set, for custom shaders such as the terrain.
static func maps(key: String) -> Dictionary:
	var base: StandardMaterial3D = load(LIBRARY % key)
	return {"albedo": base.albedo_texture, "normal": base.normal_texture, "roughness": base.roughness_texture, "scale": base.uv1_scale.x}


## Untextured physically based surface (glass, brass, iron, painted trim).
static func plain(color: Color, roughness: float, metallic: float = 0.0, emission: float = 0.0) -> StandardMaterial3D:
	var id := "plain|%s|%.2f|%.2f|%.2f" % [color.to_html(), roughness, metallic, emission]
	if not _cache.has(id):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = roughness
		m.metallic = metallic
		if emission > 0.0:
			m.emission_enabled = true
			m.emission = color
			m.emission_energy_multiplier = emission
		_cache[id] = m
	return _cache[id]


## Collects many small meshes and commits one draw per material.
class Batch:
	var _tools := {}
	var _mats := {}

	func add(mesh: Mesh, xf: Transform3D, mat: Material) -> void:
		var key := mat.get_instance_id()
		if not _tools.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_tools[key] = st
			_mats[key] = mat
		for s in mesh.get_surface_count():
			(_tools[key] as SurfaceTool).append_from(mesh, s, xf)

	func box(size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> void:
		var m := BoxMesh.new()
		m.size = size
		add(m, Transform3D(Basis.from_euler(rot_deg * (PI / 180.0)), pos), mat)

	func cylinder(radius_bottom: float, radius_top: float, height: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, segments: int = 16) -> void:
		var m := CylinderMesh.new()
		m.bottom_radius = radius_bottom
		m.top_radius = radius_top
		m.height = height
		m.radial_segments = segments
		m.rings = 1
		add(m, Transform3D(Basis.from_euler(rot_deg * (PI / 180.0)), pos), mat)

	## A box spanning two points; used for beams, braces and rafters so lengths
	## stay exact under rotation. thickness runs along side_hint (projected off
	## the beam axis) when given, depth across both.
	func beam(from: Vector3, to: Vector3, thickness: float, mat: Material, depth: float = -1.0, side_hint: Vector3 = Vector3.ZERO) -> void:
		var d := to - from
		var length := d.length()
		if length < 0.001:
			return
		var m := BoxMesh.new()
		m.size = Vector3(thickness, length, thickness if depth < 0.0 else depth)
		var up := d / length
		var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT).normalized()
		if side_hint != Vector3.ZERO:
			var projected := side_hint - up * side_hint.dot(up)
			if projected.length() > 0.001:
				side = projected.normalized()
		var fwd := side.cross(up).normalized()
		add(m, Transform3D(Basis(side, up, fwd), (from + to) * 0.5), mat)

	func is_empty() -> bool:
		return _tools.is_empty()

	func commit(parent: Node3D, node_name: String = "", shadows: bool = true) -> Array[MeshInstance3D]:
		var out: Array[MeshInstance3D] = []
		for key in _tools:
			var st: SurfaceTool = _tools[key]
			var mi := MeshInstance3D.new()
			mi.mesh = st.commit()
			mi.material_override = _mats[key]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if node_name != "":
				mi.name = "%s_%s" % [node_name, (_mats[key] as Material).resource_name if (_mats[key] as Material).resource_name != "" else str(out.size())]
			parent.add_child(mi)
			out.append(mi)
		_tools.clear()
		_mats.clear()
		return out
