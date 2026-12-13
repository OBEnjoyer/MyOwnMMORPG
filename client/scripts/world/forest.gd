class_name Forest
extends RefCounted
## Non-interactive scenery around the village: broadleaf and conifer trees
## with PBR bark trunks and wind-blown leaf-card canopies, hedge bushes and
## weathered boulders. Each variant is one mesh drawn through a MultiMesh.
## The leaf atlas is painted procedurally at startup (left half: broadleaf
## sprays, right half: needle sprays), so no third-party foliage is used.

const ATLAS_W := 512
const ATLAS_H := 256

static var _atlas: ImageTexture
static var _leaf_material: ShaderMaterial


# --- Atlas --------------------------------------------------------------------

static func atlas() -> ImageTexture:
	if _atlas == null:
		var img := Image.create(ATLAS_W, ATLAS_H, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.18, 0.26, 0.12, 0.0))
		var r := RandomNumberGenerator.new()
		r.seed = 7331
		_paint_broadleaf(img, r)
		_paint_needles(img, r)
		img.generate_mipmaps()
		_atlas = ImageTexture.create_from_image(img)
	return _atlas


static func leaf_material() -> ShaderMaterial:
	if _leaf_material == null:
		_leaf_material = ShaderMaterial.new()
		_leaf_material.shader = load("res://shaders/foliage.gdshader")
		_leaf_material.set_shader_parameter("atlas", atlas())
	return _leaf_material


static func _paint_broadleaf(img: Image, r: RandomNumberGenerator) -> void:
	# a forked twig with ~40 ovate leaves filling the left 256x256 cell
	var twig := Color(0.32, 0.24, 0.16, 1.0)
	_stroke(img, Vector2(128, 250), Vector2(124, 40), 3.0, twig)
	for k in 5:
		var y := 220.0 - k * 38.0
		var dir := -1.0 if k % 2 == 0 else 1.0
		_stroke(img, Vector2(126, y), Vector2(126 + dir * 80, y - 46), 2.0, twig)
	for i in 46:
		var c := Vector2(r.randf_range(26, 230), r.randf_range(20, 236))
		var angle := r.randf_range(-PI, PI)
		var length := r.randf_range(20, 34)
		var width := length * r.randf_range(0.42, 0.55)
		var base := Color(0.25, 0.42, 0.15).lerp(Color(0.46, 0.58, 0.22), r.randf())
		_leaf(img, c, angle, length, width, base, Rect2i(0, 0, 256, 256))


static func _paint_needles(img: Image, r: RandomNumberGenerator) -> void:
	# a drooping spruce spray: twig plus hundreds of short needles
	var twig := Color(0.3, 0.22, 0.15, 1.0)
	var origin := Vector2(384, 248)
	var tip := Vector2(384, 18)
	_stroke(img, origin, tip, 3.0, twig)
	var shoots: Array[Array] = [[origin, tip]]
	for k in 7:
		var y := 220.0 - k * 30.0
		for side in [-1.0, 1.0]:
			var a := Vector2(384, y)
			var b := a + Vector2(side * r.randf_range(70, 110), -r.randf_range(30, 55))
			_stroke(img, a, b, 1.6, twig)
			shoots.append([a, b])
	for s in shoots:
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		var along := (b - a).normalized()
		var steps := int(a.distance_to(b) / 2.2)
		for i in steps:
			var p := a.lerp(b, float(i) / steps)
			for side in [-1.0, 1.0]:
				var n := along.rotated(side * r.randf_range(0.6, 1.1)) * r.randf_range(9, 15)
				var col := Color(0.14, 0.27, 0.15).lerp(Color(0.26, 0.4, 0.2), r.randf())
				_stroke(img, p, p + n, 1.1, col, Rect2i(256, 0, 256, 256))


static func _leaf(img: Image, c: Vector2, angle: float, length: float, width: float, base: Color, clip: Rect2i) -> void:
	var ax := Vector2(cos(angle), sin(angle))
	var ay := Vector2(-ax.y, ax.x)
	var ext := int(length) + 2
	for dy in range(-ext, ext + 1):
		for dx in range(-ext, ext + 1):
			var px := int(c.x) + dx
			var py := int(c.y) + dy
			if not clip.has_point(Vector2i(px, py)):
				continue
			var d := Vector2(dx, dy)
			var u := d.dot(ax) / length            # -1 base .. 1 tip
			var v := d.dot(ay) / width
			if absf(u) > 1.0:
				continue
			var t := (u + 1.0) * 0.5
			var half := pow(sin(PI * clampf(t, 0.0, 1.0)), 0.75) * (1.0 - 0.35 * t)
			if absf(v) > half:
				continue
			var shade := 0.82 + 0.3 * t - 0.25 * absf(v)
			var col := base * shade
			if absf(v) < 0.07:
				col = col.lightened(0.18)       # midrib
			elif fmod(absf(u * 6.0 + absf(v) * 2.0), 1.0) < 0.12:
				col = col.lightened(0.08)       # side veins
			col.a = 1.0
			img.set_pixel(px, py, col)


static func _stroke(img: Image, a: Vector2, b: Vector2, width: float, col: Color, clip: Rect2i = Rect2i(0, 0, ATLAS_W, ATLAS_H)) -> void:
	var steps := maxi(1, int(a.distance_to(b)))
	var rad := int(ceil(width * 0.5))
	for i in steps + 1:
		var p := a.lerp(b, float(i) / steps)
		for dy in range(-rad, rad + 1):
			for dx in range(-rad, rad + 1):
				var q := Vector2i(int(p.x) + dx, int(p.y) + dy)
				if clip.has_point(q) and Vector2(dx, dy).length() <= width * 0.5 + 0.3:
					img.set_pixelv(q, col)


# --- Geometry helpers ------------------------------------------------------------

## Tapered tube along a polyline into st (normals and cylindrical UVs).
static func _tube(st: SurfaceTool, pts: Array, radii: Array, sides: int) -> void:
	var start := _vertex_count(st)
	var prev_u := Vector3.ZERO
	for j in pts.size():
		var p: Vector3 = pts[j]
		var dir: Vector3
		if j < pts.size() - 1:
			dir = ((pts[j + 1] as Vector3) - p).normalized()
		else:
			dir = (p - (pts[j - 1] as Vector3)).normalized()
		var u := prev_u
		if u == Vector3.ZERO or absf(u.dot(dir)) > 0.95:
			u = dir.cross(Vector3.FORWARD if absf(dir.z) < 0.9 else Vector3.RIGHT).normalized()
		u = (u - dir * u.dot(dir)).normalized()
		prev_u = u
		var v := dir.cross(u).normalized()
		for i in sides + 1:
			var a := TAU * i / sides
			var n := u * cos(a) + v * sin(a)
			st.set_normal(n)
			st.set_color(Color(1, 1, 1, 0))
			st.set_uv(Vector2(float(i) / sides, float(j) * 0.5))
			st.add_vertex(p + n * float(radii[j]))
	for j in pts.size() - 1:
		for i in sides:
			var a := start + j * (sides + 1) + i
			var b := a + sides + 1
			for idx in [a, b, a + 1, a + 1, b, b + 1]:
				st.add_index(idx)
	_counts[st.get_instance_id()] = start + pts.size() * (sides + 1)


static var _counts := {}


static func _vertex_count(st: SurfaceTool) -> int:
	return _counts.get(st.get_instance_id(), 0)


## One leaf card: quad of size w x h, centred at c, facing n, rotated by spin.
## Normals bend away from the crown centre for soft canopy shading.
static func _card(st: SurfaceTool, c: Vector3, n: Vector3, w: float, h: float, spin: float, crown: Vector3, atlas_u0: float, ao: float) -> void:
	var start := _vertex_count(st)
	var up := Vector3.UP if absf(n.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	var right := up.cross(n).normalized().rotated(n, spin)
	var top := n.cross(right).normalized()
	var corners := [[-1, -1], [1, -1], [1, 1], [-1, 1]]
	for k in 4:
		var cx: float = corners[k][0]
		var cy: float = corners[k][1]
		var p := c + right * cx * w * 0.5 + top * cy * h * 0.5
		var bent := ((p - crown).normalized() * 0.75 + n * 0.25).normalized()
		st.set_normal(bent)
		st.set_color(Color(ao, ao, ao, 1.0))
		st.set_uv(Vector2(atlas_u0 + (cx * 0.5 + 0.5) * 0.5, 1.0 - (cy * 0.5 + 0.5)))
		st.add_vertex(p)
	for idx in [0, 1, 2, 0, 2, 3]:
		st.add_index(start + idx)
	_counts[st.get_instance_id()] = start + 4


static func _new_surface() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_counts[st.get_instance_id()] = 0
	return st


static func _finish(wood: SurfaceTool, leaves: SurfaceTool, bark: Material) -> ArrayMesh:
	wood.set_material(bark)
	var mesh := wood.commit()
	leaves.set_material(leaf_material())
	leaves.commit(mesh)
	_counts.erase(wood.get_instance_id())
	_counts.erase(leaves.get_instance_id())
	return mesh


# --- Variants -------------------------------------------------------------------

## Broadleaf tree about 7-9 m tall with a rounded crown of ~170 cards.
static func broadleaf(seed_value: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var wood := _new_surface()
	var leaves := _new_surface()
	var height := r.randf_range(3.0, 3.8)
	var lean := Vector3(r.randf_range(-0.25, 0.25), 0, r.randf_range(-0.25, 0.25))
	var trunk: Array = []
	var radii: Array = []
	for i in 7:
		var t := i / 6.0
		trunk.append(Vector3(0, -0.15 + t * height, 0) + lean * t * t + Vector3(sin(t * 5.0 + seed_value) * 0.05, 0, cos(t * 4.0) * 0.05))
		radii.append(lerpf(0.34, 0.17, pow(t, 0.7)) * (1.25 if i == 0 else 1.0))
	_tube(wood, trunk, radii, 12)
	var crown := (trunk.back() as Vector3) + Vector3(0, 2.0, 0)
	var crown_r := r.randf_range(2.6, 3.3)
	var limbs := r.randi_range(5, 7)
	var tips: Array[Vector3] = []
	for b in limbs:
		var a := TAU * b / limbs + r.randf_range(-0.3, 0.3)
		var out := Vector3(cos(a), 0, sin(a))
		var base: Vector3 = trunk[4 + r.randi() % 3]
		var mid := base + out * crown_r * 0.45 + Vector3.UP * r.randf_range(0.9, 1.4)
		var tip := base + out * crown_r * 0.85 + Vector3.UP * r.randf_range(1.6, 2.6)
		_tube(wood, [base, mid, tip], [0.13, 0.07, 0.025], 7)
		tips.append(tip)
		tips.append(mid + Vector3.UP * 0.4)
		var side := out.cross(Vector3.UP)
		var twig := mid + side * r.randf_range(-0.9, 0.9) + Vector3.UP * r.randf_range(0.6, 1.1)
		_tube(wood, [mid, twig], [0.05, 0.015], 5)
		tips.append(twig)
	tips.append(crown + Vector3.UP * 0.6)
	for tip in tips:
		for k in 11:
			var off := Vector3(r.randf_range(-1, 1), r.randf_range(-0.6, 0.8), r.randf_range(-1, 1)).normalized() * r.randf_range(0.2, 1.1)
			var c := tip + off
			var ao := clampf(0.45 + (c - crown).length() / crown_r * 0.55, 0.4, 1.0)
			var n := Vector3(r.randf_range(-1, 1), r.randf_range(-0.3, 1.0), r.randf_range(-1, 1)).normalized()
			var s := r.randf_range(1.0, 1.5)
			_card(leaves, c, n, s, s, r.randf() * TAU, crown, 0.0, ao)
	return _finish(wood, leaves, Pbr.material("bark", Color(0.9, 0.85, 0.8)))


## Conifer about 10-13 m tall: straight trunk and drooping whorls.
static func conifer(seed_value: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var wood := _new_surface()
	var leaves := _new_surface()
	var height := r.randf_range(10.0, 13.0)
	_tube(wood, [Vector3(0, -0.2, 0), Vector3(0, height * 0.5, 0), Vector3(0, height, 0)], [0.3, 0.17, 0.03], 10)
	var crown := Vector3(0, height * 0.55, 0)
	var whorls := int(height / 0.62)
	for wi in whorls:
		var y := 1.8 + wi * (height - 2.0) / whorls
		var t := (y - 1.8) / (height - 1.8)
		var reach := lerpf(2.6, 0.35, t) * r.randf_range(0.85, 1.1)
		var count := 6 if t < 0.8 else 4
		for k in count:
			var a := TAU * k / count + wi * 0.7 + r.randf_range(-0.2, 0.2)
			var out := Vector3(cos(a), 0, sin(a))
			var tip := Vector3(0, y, 0) + out * reach + Vector3.DOWN * reach * 0.28
			if reach > 0.8:
				_tube(wood, [Vector3(0, y, 0), tip], [0.045, 0.012], 4)
			var mid := Vector3(0, y, 0).lerp(tip, 0.55)
			var len := maxf(reach * 0.75, 0.45)
			var flat := (out + Vector3.UP * 1.6).normalized()
			var ao := clampf(0.5 + t * 0.4 + reach * 0.05, 0.45, 1.0)
			_card(leaves, mid, flat, len * 0.9, len * 1.3, atan2(out.z, out.x) + PI * 0.5, crown, 0.5, ao)
			_card(leaves, mid + Vector3.DOWN * 0.05, out.cross(Vector3.UP).normalized(), len * 1.25, len * 0.55, PI * 0.5, crown, 0.5, ao * 0.9)
	return _finish(wood, leaves, Pbr.material("bark", Color(0.7, 0.62, 0.58)))


## Low shrub about 1-1.4 m tall.
static func bush(seed_value: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var wood := _new_surface()
	var leaves := _new_surface()
	var crown := Vector3(0, 0.6, 0)
	for k in 5:
		var a := TAU * k / 5.0
		var tip := Vector3(cos(a) * 0.45, r.randf_range(0.7, 1.1), sin(a) * 0.45)
		_tube(wood, [Vector3.ZERO, tip], [0.03, 0.01], 4)
	for k in 34:
		var off := Vector3(r.randf_range(-1, 1), r.randf_range(-0.4, 0.9), r.randf_range(-1, 1)).normalized() * r.randf_range(0.1, 0.65)
		var c := crown + off
		var n := Vector3(r.randf_range(-1, 1), r.randf_range(0.0, 1.0), r.randf_range(-1, 1)).normalized()
		var s := r.randf_range(0.5, 0.75)
		_card(leaves, c, n, s, s, r.randf() * TAU, crown, 0.0, clampf(0.5 + off.length(), 0.5, 1.0))
	return _finish(wood, leaves, Pbr.material("bark"))


## Weathered boulder: displaced sphere with the library rock set.
static func boulder(seed_value: int) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 1.6
	noise.fractal_octaves = 3
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 10
	var segs := 18
	var size := Vector3(0.75, 0.5, 0.62)
	for j in rings + 1:
		var phi := (float(j) / rings - 0.5) * PI
		for i in segs + 1:
			var th := TAU * i / segs
			var d := Vector3(cos(phi) * cos(th), sin(phi), cos(phi) * sin(th))
			var k := 1.0 + 0.32 * noise.get_noise_3dv(d * 1.3)
			var p := d * size * k
			p.y = maxf(p.y, -0.2)
			st.set_uv(Vector2(float(i) / segs, float(j) / rings))
			st.add_vertex(p)
	for j in rings:
		for i in segs:
			var a := j * (segs + 1) + i
			var b := a + segs + 1
			for idx in [a, a + 1, b, a + 1, b + 1, b]:
				st.add_index(idx)
	st.generate_normals()
	st.set_material(Pbr.material("rock", Color(0.92, 0.9, 0.86)))
	return st.commit()


# --- Placement ---------------------------------------------------------------------

## Draws every transform of one variant through a single MultiMesh.
static func plant(parent: Node3D, mesh: Mesh, xforms: Array[Transform3D], node_name: String, shadows: bool = true) -> MultiMeshInstance3D:
	if xforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.set_meta("transforms", xforms)   # kept for placement checks and map painting
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mmi
