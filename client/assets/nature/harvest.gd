extends RefCounted
## Seeded geometry for a standing alder, its stump and a russet ore outcrop.
## Each variant shares one mesh across its instances. Nothing here changes a tile.

const BARK := preload("res://assets/materials/bark.tres")
const TIMBER := preload("res://assets/materials/timber.tres")
const STONE := preload("res://assets/materials/rock.tres")
const LEAF_SHADER := preload("res://assets/nature/alder.gdshader")
const VEIN_SHADER := preload("res://assets/nature/russet.gdshader")
const GOLDEN_ANGLE := 2.399963

static var _cache := {}
var _rng := RandomNumberGenerator.new()
var _wood := SurfaceTool.new()
var _leaves := SurfaceTool.new()
var _bark_count := 0
var _leaf_count := 0


static func place(parent: Node3D, kind: String, seed_value: int, spent: bool) -> MeshInstance3D:
	var key := "%s_%d_%d" % [kind, posmod(seed_value, 4), int(spent)]
	if not _cache.has(key):
		var builder = new()
		_cache[key] = builder._generate(kind, posmod(seed_value, 4), spent)
	var item := MeshInstance3D.new()
	item.mesh = _cache[key]
	item.rotation.y = fmod(float(seed_value), TAU)
	parent.add_child(item)
	return item


func _generate(kind: String, variant: int, spent: bool) -> ArrayMesh:
	_rng.seed = 9017 + 731 * variant
	_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	_leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	if kind != "tree" and kind != "willow":
		return _quarry(spent, kind == "tin")
	_alder(spent, kind == "willow")
	var bark := BARK.duplicate() as StandardMaterial3D
	bark.albedo_color = Color("a39483")
	_wood.set_material(bark)
	_wood.generate_tangents()
	var mesh := _wood.commit()
	if spent:
		_leaves.set_material(TIMBER)
		_leaves.generate_tangents()
	else:
		var canopy := ShaderMaterial.new()
		canopy.shader = LEAF_SHADER
		_leaves.set_material(canopy)
	return _leaves.commit(mesh)


func _alder(spent: bool, willow: bool) -> void:
	var trunk := [Vector3(0, -0.06, 0), Vector3(0, 0.13, 0), Vector3(0.02, 0.38, 0.01)]
	var widths := [0.259, 0.198, 0.149]
	for i in 8:
		var out := _radial(i * GOLDEN_ANGLE)
		var length := _rng.randf_range(0.32, 0.52)
		_tube([out * 0.057 + Vector3.UP * 0.24, out * 0.216 + Vector3.UP * 0.07,
			out * length - Vector3.UP * 0.02], [0.073, 0.081, 0.022], 8)
	if spent:
		_tube(trunk, widths, 18)
		_cut_face(trunk.back())
		return
	for i in 7:
		var dir := _radial(i * 1.3 + 0.4)
		trunk.append(Vector3.UP * (0.80 + i * 0.41) + dir * (0.052 + 0.008 * i))
		widths.append(0.142 - i * 0.02)
	_tube(trunk, widths, 18)
	# Rising scaffold branches alternate in a spiral, with shorter limbs near the tip.
	for i in 14:
		var t := i / 14.0
		var radius := _rng.randf_range(0.72, 1.09) * sqrt(1.0 - 0.86 * t)
		var out := _radial(i * GOLDEN_ANGLE)
		var side := out.cross(Vector3.UP)
		var level := 4.0 + t * 4.7
		var origin: Vector3 = trunk[int(level)].lerp(trunk[int(level) + 1], fmod(level, 1.0))
		var fork := origin + out * radius * 0.43 + Vector3.UP * 0.34
		var end := fork + out * radius * 0.48 + Vector3.UP * _rng.randf_range(0.29, 0.51)
		_tube([origin, fork, end], [0.059 - 0.028 * t, 0.028, 0.009], 9)
		for j in 5:
			var base := fork.lerp(end, j * 0.245)
			var spread := 1.0 if j % 2 == 0 else -1.0
			var tip := base + side * _rng.randf_range(0.16, 0.36) * spread
			tip += out * _rng.randf_range(0.035, 0.23) + Vector3.UP * _rng.randf_range(-0.09, 0.27)
			_tube([base, tip], [0.016, 0.004], 5)
			if willow:
				# Long pendant shoots and narrow, pale leaves distinguish the second tier.
				for k in 4:
					var stem := base.lerp(tip, 0.34 + 0.22 * k)
					var drift := _radial(k * GOLDEN_ANGLE + i) * _rng.randf_range(0.12, 0.37)
					var shoulder := stem + drift + Vector3.UP * 0.12
					var tail := shoulder + drift * 0.3 - Vector3.UP * _rng.randf_range(0.72, 1.26)
					_tube([stem, shoulder, tail], [0.008, 0.004, 0.001], 4)
					for leaf in 17:
						var source := shoulder.lerp(tail, float(leaf) / 17.0)
						var forward := _radial(leaf * GOLDEN_ANGLE + k) * 0.75 + Vector3.DOWN
						_leaf(source, forward.normalized(), _rng.randf_range(0.16, 0.27), true)
				continue
			for k in 6:
				var start := base.lerp(tip, 0.18 + 0.162 * k)
				var heading := _radial(k * GOLDEN_ANGLE + i * 0.54)
				var shoot := heading * 0.20 + Vector3.UP * _rng.randf_range(-0.09, 0.26)
				_tube([start, start + shoot], [0.005, 0.002], 3)
				for m in 7:
					var stem := start + shoot * (0.16 + m * 0.14)
					var direction := _radial(m * GOLDEN_ANGLE + k) + heading * 0.51
					direction.y = _rng.randf_range(-0.82, 0.56)
					_leaf(stem, direction.normalized(), _rng.randf_range(0.105, 0.21))


static func _radial(angle: float) -> Vector3:
	return Vector3(cos(angle), 0, sin(angle))


func _tube(points: Array, radii: Array, sides: int) -> void:
	var axis: Vector3 = (points.back() - points.front()).normalized()
	var u := axis.cross(Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.RIGHT).normalized()
	var v := axis.cross(u).normalized()
	for j in points.size():
		for i in sides + 1:
			var angle := TAU * i / sides
			var normal := u * cos(angle) + v * sin(angle)
			var radius: float = radii[j] * (1.0 + 0.075 * sin(angle * 5 + j * 0.62))
			_wood.set_normal(normal)
			_wood.set_uv(Vector2(float(i) / sides, float(j)))
			_wood.add_vertex(points[j] + radius * normal)
			if j and i:
				_quad(_wood, _bark_count - sides - 2, sides + 1)
			_bark_count += 1


static func _quad(surface: SurfaceTool, a: int, stride: int) -> void:
	for index: int in [a, a + stride, a + 1, a + 1, a + stride, a + stride + 1]:
		surface.add_index(index)


func _leaf(start: Vector3, direction: Vector3, length: float, willow := false) -> void:
	var side := direction.cross(Vector3.UP).normalized().rotated(direction, _rng.randf_range(-0.92, 0.92))
	var normal := side.cross(direction).normalized()
	var tone := Color("285121").lerp(Color("a4b844"), _rng.randf_range(0.0, 0.84)).srgb_to_linear()
	var middle := start + direction * length * 0.51
	if willow:
		tone = tone.lerp(Color("73966a").srgb_to_linear(), 0.46)
	var edge := side * length * (0.12 if willow else 0.38)
	var curl := normal * length * 0.092
	var tip := start + direction * length - Vector3.UP * length * 0.15
	var points := [start, middle - edge, middle + curl, middle + edge, tip,
		start.lerp(middle, 0.55) - edge * 0.77, start.lerp(middle, 0.55) + edge * 0.77,
		middle.lerp(tip, 0.52) - edge * 0.72, middle.lerp(tip, 0.52) + edge * 0.72]
	var tex := [Vector2(0.5, 0), Vector2(0, 0.47), Vector2(0.5, 0.51), Vector2(1, 0.47), Vector2(0.5, 1),
		Vector2(0.12, 0.26), Vector2(0.88, 0.26), Vector2(0.14, 0.76), Vector2(0.86, 0.76)]
	for i in 9:
		_leaves.set_uv(tex[i])
		_leaves.set_color(tone)
		_leaves.set_normal((normal + (points[i] - middle) * 3.0).normalized())
		_leaves.add_vertex(points[i])
	for i in [0,5,2, 5,1,2, 0,2,6, 2,3,6, 2,1,7, 2,7,4, 2,4,8, 2,8,3]:
		_leaves.add_index(_leaf_count + i)
	_leaf_count += 9


func _cut_face(center: Vector3) -> void:
	for i in 18:
		for offset: Vector3 in [Vector3.ZERO, _radial(i * TAU / 18.0), _radial((i + 1) * TAU / 18.0)]:
			_leaves.set_normal(Vector3.UP)
			_leaves.set_uv(Vector2(offset.x, offset.z) * 0.5 + Vector2.ONE * 0.5)
			_leaves.add_vertex(center + offset * 0.16 + Vector3.UP * 0.001)


func _quarry(spent: bool, tin: bool) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = _rng.randi_range(0, 9999)
	noise.frequency = 3.7
	noise.fractal_octaves = 4
	if not spent:
		_boulder(noise, Vector3(0, 0.35, 0), Vector3(0.49, 0.57, 0.42), 32)
		_boulder(noise, Vector3(-0.33, 0.2, -0.18), Vector3(0.27, 0.48, 0.25), 24)
		_boulder(noise, Vector3(0.26, 0.12, 0.31), Vector3(0.31, 0.31, 0.26), 24)
	else:
		_boulder(noise, Vector3.ZERO, Vector3(0.41, 0.24, 0.33), 24)
	for i in 11:
		var scale := _rng.randf_range(0.063, 0.21)
		_boulder(noise, _radial(i * GOLDEN_ANGLE) * _rng.randf_range(0.34, 0.54),
			Vector3(1.1, 0.8, 0.81) * scale, 12)
	if spent:
		var rubble := STONE.duplicate() as StandardMaterial3D
		rubble.albedo_color = Color("928d88")
		_wood.set_material(rubble)
	else:
		var ore := ShaderMaterial.new()
		ore.shader = VEIN_SHADER
		ore.set_shader_parameter("tin", tin)
		ore.set_shader_parameter("granite", STONE.albedo_texture)
		ore.set_shader_parameter("relief", STONE.normal_texture)
		ore.set_shader_parameter("grain", STONE.roughness_texture)
		_wood.set_material(ore)
	_wood.generate_normals()
	_wood.generate_tangents()
	return _wood.commit()


func _boulder(noise: FastNoiseLite, center: Vector3, size: Vector3, sides: int) -> void:
	var turns := sides >> 1
	var slope := _rng.randf_range(-0.32, 0.32)
	for j in turns + 1:
		var phi := (float(j) / turns - 0.5) * (PI - 0.001)
		for i in sides + 1:
			var theta := TAU * i / sides
			var p := Vector3(cos(phi) * sin(theta), sin(phi), cos(phi) * cos(theta))
			# Flatten some faces, then displace along a continuous 3D noise field.
			p = p.sign() * Vector3(pow(absf(p.x), 0.69), pow(absf(p.y), 0.69), pow(absf(p.z), 0.69))
			p.y += slope * p.x
			p = center + p * size * (1.0 + 0.33 * noise.get_noise_3dv(center + p * size))
			_wood.set_uv(Vector2(float(i) / sides, float(j) / turns) * Vector2(1.5, 0.81))
			_wood.add_vertex(p)
			if i and j:
				_quad(_wood, _bark_count - sides - 2, sides + 1)
			_bark_count += 1
