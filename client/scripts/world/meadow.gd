class_name Meadow
extends RefCounted
## Grass blade clumps and wildflowers scattered as MultiMesh chunks. Placement
## asks a callback for the local grass amount (0..1) so paths, banks and
## buildings stay clear.

const CHUNK := 8.0
const BLADES := 11


static func blade_clump(seed_value: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in BLADES:
		var a := r.randf() * TAU
		var root := Vector3(cos(a), 0, sin(a)) * r.randf_range(0.0, 0.09)
		var facing := r.randf() * TAU
		var side := Vector3(cos(facing), 0, sin(facing))
		var lean := Vector3(-side.z, 0, side.x) * r.randf_range(0.04, 0.16)
		var height := r.randf_range(0.16, 0.38)
		var width := r.randf_range(0.009, 0.016)
		var tone := Color(1, 1, 1).darkened(r.randf_range(0.0, 0.25)).lerp(Color(1.05, 0.95, 0.7), r.randf_range(0.0, 0.3))
		var normal := side.cross(Vector3.UP).normalized()
		var pts := [
			[root - side * width, 0.0], [root + side * width, 0.0],
			[root - side * width * 0.7 + lean * 0.45 + Vector3.UP * height * 0.55, 0.55],
			[root + side * width * 0.7 + lean * 0.45 + Vector3.UP * height * 0.55, 0.55],
			[root + lean + Vector3.UP * height, 1.0],
		]
		for tri in [[0, 1, 2], [1, 3, 2], [2, 3, 4]]:
			for i: int in tri:
				st.set_color(tone)
				st.set_uv(Vector2(0.5, pts[i][1]))
				st.set_normal(normal)
				st.add_vertex(pts[i][0])
	return st.commit()


static func flower_mesh(color: Color, seed_value: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var height := r.randf_range(0.2, 0.32)
	var head := Vector3(r.randf_range(-0.03, 0.03), height, r.randf_range(-0.03, 0.03))
	# stem
	for tri in [[Vector3(-0.004, 0, 0), Vector3(0.004, 0, 0), head]]:
		for p: Vector3 in tri:
			st.set_color(Color(0.32, 0.45, 0.2))
			st.set_uv(Vector2(0.5, p.y / height * 0.9))
			st.set_normal(Vector3.BACK)
			st.add_vertex(p)
	# petals as a small star
	var petals := 6
	for i in petals:
		var a0 := TAU * i / petals
		var a1 := a0 + TAU / petals * 0.5
		var a2 := a0 + TAU / petals
		var p0 := head + Vector3(cos(a0), 0.2, sin(a0)) * 0.03
		var p1 := head + Vector3(cos(a1), 0.05, sin(a1)) * 0.012
		var p2 := head + Vector3(cos(a2), 0.2, sin(a2)) * 0.03
		for p: Vector3 in [head, p0, p1, head, p1, p2]:
			st.set_color(color)
			st.set_uv(Vector2(0.5, 1.0))
			st.set_normal(Vector3.UP)
			st.add_vertex(p)
	return st.commit()


static func grass_material(ground_albedo: Texture2D, ground_scale: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/grass.gdshader")
	m.set_shader_parameter("ground_albedo", ground_albedo)
	m.set_shader_parameter("ground_scale", ground_scale)
	return m


static func flower_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.7
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.backlight_enabled = true
	m.backlight = Color(0.35, 0.3, 0.2)
	return m


## Fills rect with clumps. density(x, z) returns 0..1 and scales the per-m^2
## count. One MultiMeshInstance3D per chunk keeps culling effective.
static func scatter(parent: Node3D, rect: Rect2, per_m2: float, density: Callable, height_at: Callable, material: Material, seed_value: int, flowers: bool = true) -> int:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var clumps: Array[ArrayMesh] = [blade_clump(seed_value), blade_clump(seed_value + 1), blade_clump(seed_value + 2)]
	var flower_cols := [Color("f3efe2"), Color("f0c84a"), Color("d9708f"), Color("a98fd6"), Color("eef0f4")]
	var flower_meshes: Array[ArrayMesh] = []
	for i in flower_cols.size():
		flower_meshes.append(flower_mesh(flower_cols[i], seed_value + 10 + i))
	var fmat := flower_material()
	var total := 0
	var cx := rect.position.x
	while cx < rect.end.x:
		var cz := rect.position.y
		while cz < rect.end.y:
			var per_variant: Array = [[], [], []]
			var flower_xf: Array = []
			for i in flower_meshes.size():
				flower_xf.append([])
			var tries := int(CHUNK * CHUNK * per_m2)
			for i in tries:
				var x := cx + r.randf() * CHUNK
				var z := cz + r.randf() * CHUNK
				if x >= rect.end.x or z >= rect.end.y:
					continue
				var d: float = density.call(x, z)
				if d <= 0.0 or r.randf() > d:
					continue
				var y: float = height_at.call(x, z)
				var s := r.randf_range(0.75, 1.25) * lerpf(0.7, 1.0, d)
				var xf := Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(s, s * r.randf_range(0.85, 1.2), s)), Vector3(x, y - 0.01, z))
				per_variant[r.randi() % 3].append(xf)
				if flowers and r.randf() < 0.035 * d:
					flower_xf[r.randi() % flower_meshes.size()].append(Transform3D(Basis(Vector3.UP, r.randf() * TAU), Vector3(x + 0.05, y, z)))
			for v in 3:
				total += _commit(parent, clumps[v], per_variant[v], material, 45.0)
			for f in flower_meshes.size():
				_commit(parent, flower_meshes[f], flower_xf[f], fmat, 30.0)
			cz += CHUNK
		cx += CHUNK
	return total


static func _commit(parent: Node3D, mesh: Mesh, xforms: Array, material: Material, vis_end: float) -> int:
	if xforms.is_empty():
		return 0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_end_margin = 6.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(mmi)
	return xforms.size()
