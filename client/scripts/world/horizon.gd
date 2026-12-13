class_name Horizon
extends Node3D
## The land beyond the village terrain, so Bellwater sits in a believable
## valley: rolling meadows, distant tree belts and a ring of snow-capped
## ridges. The inner edge reuses the terrain's own boundary vertices and
## heights, so the seam is exact. The river channel and the east-west road
## continue into the distance. Everything stays inside FAR_RADIUS of the
## village so the camera's 200 m far plane never clips it.

const CENTRE := Vector2(10.0, 8.0)
const FAR_RADIUS := 168.0
const RINGS := 34
const ROAD_Z := 8.0
const RIVER_X := 15.0
## Half width of the far river; the outer rings are too sparse for the
## village's narrow brook, so it broadens beyond the terrain.
const RIVER_HALF := 3.6
const WATER_Y := -0.13

var height_fn: Callable
var noise := FastNoiseLite.new()
var ridge := FastNoiseLite.new()
var tree_count := 0


func _init() -> void:
	name = "Horizon"
	noise.seed = 9031
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	ridge.seed = 5520
	ridge.frequency = 0.018
	ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridge.fractal_octaves = 4


## Builds the outer land around the terrain rectangle [tmin, tmax] sampled
## every cell metres, matching the terrain mesh.
func build(terrain_height: Callable, tmin: Vector2, tmax: Vector2, cell: float) -> void:
	height_fn = terrain_height
	var edge := _perimeter(tmin, tmax, cell)
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var n := edge.size()
	for i in n:
		var p0: Vector2 = edge[i]
		var dir := (p0 - CENTRE).normalized()
		var span := FAR_RADIUS - (p0 - CENTRE).length()
		var h0: float = height_fn.call(p0.x, p0.y)
		for k in RINGS + 1:
			var t := float(k) / RINGS
			# rings crowd near the seam and spread toward the mountains
			var p := p0 + dir * span * pow(t, 1.6)
			var far := far_height(p.x, p.y)
			var blend := smoothstep(0.0, 0.22, t)
			var y := lerpf(h0, far, blend) if k > 0 else h0
			verts.append(Vector3(p.x, y, p.y))
			colors.append(_paint(p, y, blend))
	var idx := PackedInt32Array()
	var stride := RINGS + 1
	for i in n:
		var j := (i + 1) % n
		for k in RINGS:
			var a := i * stride + k
			var b := j * stride + k
			# Godot front faces are clockwise; this order makes the land face up
			idx.append_array([a, b, a + 1, b, b + 1, a + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = idx
	var st := SurfaceTool.new()
	st.create_from_arrays(arrays)
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "FarLand"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = _material()
	add_child(mi)
	_plant_belts(tmin, tmax)
	_far_river(tmin, tmax)


## The far field: meadow swells, a valley floor near the river and road, and
## ridged mountains rising toward FAR_RADIUS.
func far_height(x: float, z: float) -> float:
	var r := Vector2(x, z).distance_to(CENTRE)
	var hills := (noise.get_noise_2d(x, z) * 0.5 + 0.5) * lerpf(3.0, 14.0, smoothstep(30.0, 110.0, r))
	var mountains := smoothstep(95.0, 160.0, r) * (ridge.get_noise_2d(x, z) * 0.5 + 0.5) * 78.0
	var h := 1.2 + hills + mountains
	# the river keeps its channel down the valley; its banks stand just above
	# the water so the far river plane's straight edges always sit under land
	var rd := absf(x - RIVER_X)
	var valley := lerpf(0.12, h, smoothstep(RIVER_HALF, 12.0 + r * 0.04, rd))
	h = lerpf(-0.6, valley, smoothstep(RIVER_HALF - 1.4, RIVER_HALF - 0.1, rd))
	# the road runs along a gentle level strip
	h = lerpf(minf(h, 1.4), h, smoothstep(2.0, 10.0, absf(z - ROAD_Z)) if r < 120.0 else 1.0)
	return h


func _paint(p: Vector2, y: float, blend: float) -> Color:
	var rock := smoothstep(26.0, 50.0, y) * blend
	var snow := smoothstep(52.0, 66.0, y + noise.get_noise_2d(p.x * 3.0, p.y * 3.0) * 6.0)
	var road := 0.0
	if Vector2(p.x, p.y).distance_to(CENTRE) < 120.0:
		road = (1.0 - smoothstep(0.7, 1.4, absf(p.y - ROAD_Z))) * 0.85
	return Color(rock, snow, road)


## Terrain boundary points, counter-clockwise seen from above, every cell.
static func _perimeter(tmin: Vector2, tmax: Vector2, cell: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var nx := int(round((tmax.x - tmin.x) / cell))
	var nz := int(round((tmax.y - tmin.y) / cell))
	for i in nx:
		out.append(Vector2(tmin.x + i * cell, tmax.y))
	for i in nz:
		out.append(Vector2(tmax.x, tmax.y - i * cell))
	for i in nx:
		out.append(Vector2(tmax.x - i * cell, tmin.y))
	for i in nz:
		out.append(Vector2(tmin.x, tmin.y + i * cell))
	return out


func _material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/horizon.gdshader")
	m.set_shader_parameter("grass_albedo", Pbr.maps("grass").albedo)
	m.set_shader_parameter("rock_albedo", Pbr.maps("rock").albedo)
	m.set_shader_parameter("earth_albedo", Pbr.maps("earth").albedo)
	return m


func _far_river(tmin: Vector2, tmax: Vector2) -> void:
	var water := Palette.water()
	for side: float in [-1.0, 1.0]:
		var z0 := tmin.y if side < 0.0 else tmax.y
		var z1 := CENTRE.y + side * FAR_RADIUS
		var plane := PlaneMesh.new()
		plane.size = Vector2(RIVER_HALF * 2.0 + 1.0, absf(z1 - z0))
		plane.subdivide_depth = 40
		var mi := MeshInstance3D.new()
		mi.name = "FarRiverNorth" if side < 0.0 else "FarRiverSouth"
		mi.mesh = plane
		mi.material_override = water
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# starts 0.5 m inside the terrain so the brook and the far river meet
		mi.position = Vector3(RIVER_X, WATER_Y - 0.005, (z0 + z1) * 0.5 - side * 0.5)
		add_child(mi)


# --- Distant tree belts ----------------------------------------------------------

## Conifer silhouettes seen from 30-150 m: a trunk and three drooping tiers.
static func far_conifer() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color(0.28, 0.2, 0.15)
	_cone(st, 0.0, 1.4, 0.18, 0.12, bark, 6)
	var tiers := [[1.0, 4.2, 1.7], [2.6, 5.6, 1.3], [4.2, 7.2, 0.85]]
	for k in tiers.size():
		var tier: Array = tiers[k]
		var shade := Color(0.13, 0.24, 0.14).lerp(Color(0.19, 0.31, 0.17), k / 2.0)
		_cone(st, tier[0], tier[1], tier[2], 0.0, shade, 9)
	st.generate_normals()
	return st.commit()


static func far_broadleaf() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cone(st, 0.0, 2.2, 0.22, 0.14, Color(0.3, 0.22, 0.16), 6)
	var crown := SphereMesh.new()
	crown.radius = 2.0
	crown.height = 3.4
	crown.radial_segments = 10
	crown.rings = 6
	var arrays := crown.get_mesh_arrays()
	var cv: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var ci: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in ci:
		var v := cv[i]
		var lit := clampf(0.55 + v.y * 0.15, 0.3, 1.0)
		st.set_color(Color(0.2, 0.33, 0.15) * lit)
		st.add_vertex(v * Vector3(1.0, 1.0, 1.0) + Vector3(0, 3.8, 0))
	st.generate_normals()
	return st.commit()


static func _cone(st: SurfaceTool, y0: float, y1: float, r0: float, r1: float, color: Color, seg: int) -> void:
	st.set_color(color)
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var b0 := Vector3(cos(a0) * r0, y0, sin(a0) * r0)
		var b1 := Vector3(cos(a1) * r0, y0, sin(a1) * r0)
		var t0 := Vector3(cos(a0) * r1, y1, sin(a0) * r1)
		var t1 := Vector3(cos(a1) * r1, y1, sin(a1) * r1)
		st.add_vertex(b0)
		st.add_vertex(b1)
		st.add_vertex(t0)
		if r1 > 0.0:
			st.add_vertex(b1)
			st.add_vertex(t1)
			st.add_vertex(t0)


func _plant_belts(tmin: Vector2, tmax: Vector2) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 4207
	var con: Array[Transform3D] = []
	var broad: Array[Transform3D] = []
	var inner := Rect2(tmin, tmax - tmin).grow(2.0)
	for i in 2600:
		var a := r.randf() * TAU
		var dist := lerpf(34.0, 150.0, pow(r.randf(), 0.8))
		var p := CENTRE + Vector2(cos(a), sin(a)) * dist
		if inner.has_point(p):
			continue
		# belts: clumped by noise, thinning on high ground, off the river and road
		var clump := noise.get_noise_2d(p.x * 2.3 + 40.0, p.y * 2.3)
		if clump < 0.05:
			continue
		if absf(p.x - RIVER_X) < 6.0 or absf(p.y - ROAD_Z) < 4.0:
			continue
		var y := far_height(p.x, p.y)
		if y > 46.0 or y < 0.2:
			continue
		var s := r.randf_range(0.8, 1.5)
		var xf := Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(s, s * r.randf_range(0.9, 1.25), s)), Vector3(p.x, y - 0.3, p.y))
		if y > 18.0 or r.randf() < 0.55:
			con.append(xf)
		else:
			broad.append(xf)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	for pair: Array in [[far_conifer(), con, "FarConifers"], [far_broadleaf(), broad, "FarBroadleaves"]]:
		var xforms: Array[Transform3D] = pair[1]
		if xforms.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = pair[0]
		mm.instance_count = xforms.size()
		for i in xforms.size():
			mm.set_instance_transform(i, xforms[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = pair[2]
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.set_meta("transforms", xforms)
		add_child(mmi)
		tree_count += xforms.size()
