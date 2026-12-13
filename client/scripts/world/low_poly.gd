class_name LowPoly
extends RefCounted
## Builds flat-shaded, vertex-coloured meshes by merging primitive shapes.
## Every face gets its own vertices so lighting reads as crisp facets.

static var _front_sign := 0.0

var _st := SurfaceTool.new()
var _rng := RandomNumberGenerator.new()
var triangle_count := 0


func _init(seed_value: int = 1) -> void:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_rng.seed = seed_value


## Adds a primitive mesh, transformed, with optional vertex jitter and colour
## variation per face. Shared positions get the same jitter so seams stay closed.
func add(mesh: PrimitiveMesh, xform: Transform3D, color: Color, jitter: float = 0.0, color_var: float = 0.035) -> LowPoly:
	var arrays := mesh.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var offsets := {}
	if jitter > 0.0:
		for v: Vector3 in verts:
			var key := v.snapped(Vector3.ONE * 0.0005)
			if not offsets.has(key):
				offsets[key] = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * jitter
	var basis_n := xform.basis.inverse().transposed()
	var count := idx.size() if idx.size() > 0 else verts.size()
	for i in range(0, count, 3):
		var ia := idx[i] if idx.size() > 0 else i
		var ib := idx[i + 1] if idx.size() > 0 else i + 1
		var ic := idx[i + 2] if idx.size() > 0 else i + 2
		var a := verts[ia]
		var b := verts[ib]
		var c := verts[ic]
		if jitter > 0.0:
			a += offsets[a.snapped(Vector3.ONE * 0.0005)]
			b += offsets[b.snapped(Vector3.ONE * 0.0005)]
			c += offsets[c.snapped(Vector3.ONE * 0.0005)]
		var hint := (basis_n * (normals[ia] + normals[ib] + normals[ic])).normalized()
		tri(xform * a, xform * b, xform * c, _vary(color, color_var), hint)
	return self


## Adds one triangle facing roughly along `facing` (winding fixed up as needed).
func tri(a: Vector3, b: Vector3, c: Vector3, color: Color, facing: Vector3 = Vector3.ZERO) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized() * front_sign()
	if facing != Vector3.ZERO and n.dot(facing) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	_st.set_color(color)
	_st.set_normal(n)
	_st.add_vertex(a)
	_st.set_color(color)
	_st.set_normal(n)
	_st.add_vertex(b)
	_st.set_color(color)
	_st.set_normal(n)
	_st.add_vertex(c)
	triangle_count += 1


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, facing: Vector3) -> void:
	tri(a, b, c, color, facing)
	tri(a, c, d, color, facing)


func commit() -> ArrayMesh:
	if triangle_count == 0:
		return ArrayMesh.new()
	return _st.commit()


func rng() -> RandomNumberGenerator:
	return _rng


func _vary(color: Color, amount: float) -> Color:
	if amount <= 0.0:
		return color
	var f := 1.0 + _rng.randf_range(-amount, amount)
	return Color(clampf(color.r * f, 0, 1), clampf(color.g * f, 0, 1), clampf(color.b * f, 0, 1), color.a)


## +1 or -1: the sign that makes (b-a)x(c-a) point out of a front face in
## Godot's winding convention, measured once from a built-in primitive.
static func front_sign() -> float:
	if _front_sign == 0.0:
		var arrays := BoxMesh.new().get_mesh_arrays()
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var cross := (v[idx[1]] - v[idx[0]]).cross(v[idx[2]] - v[idx[0]])
		_front_sign = 1.0 if cross.dot(n[idx[0]]) > 0.0 else -1.0
	return _front_sign


# --- Shape helpers -----------------------------------------------------------

static func box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


static func cyl(radius_top: float, radius_bottom: float, height: float, segments: int = 6) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = radius_top
	m.bottom_radius = radius_bottom
	m.height = height
	m.radial_segments = segments
	m.rings = 1
	return m


static func cone(radius: float, height: float, segments: int = 6) -> CylinderMesh:
	return cyl(0.0, radius, height, segments)


static func ball(radius: float, segments: int = 7, rings: int = 4) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = segments
	m.rings = rings
	return m


static func prism(size: Vector3) -> PrismMesh:
	var m := PrismMesh.new()
	m.size = size
	return m


static func at(pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> Transform3D:
	var b := Basis.from_euler(rot_deg * (PI / 180.0)) * Basis.from_scale(scl)
	return Transform3D(b, pos)
