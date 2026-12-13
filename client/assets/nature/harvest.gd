extends RefCounted
## Seeded geometry for the harvestable trees (alder, willow, rowan, bog yew)
## and their stumps, and the rock outcrops (russet, tin, sunstone, blue shale).
## Each variant shares one mesh across its instances. Nothing here changes a tile.

const TIMBER := preload("res://assets/materials/timber.tres")
const STONE := preload("res://assets/materials/rock.tres")
const LEAF_SHADER := preload("res://assets/nature/alder.gdshader")
const VEIN_SHADER := preload("res://assets/nature/russet.gdshader")
const GOLDEN_ANGLE := 2.399963

static var _cache := {}
static var _canopy: ShaderMaterial
var _rng := RandomNumberGenerator.new()
var _wood := SurfaceTool.new()
var _leaves := SurfaceTool.new()
var _extra := SurfaceTool.new()   # rowan berries, yew arils or sunstone crystals
var _bark_count := 0
var _leaf_count := 0
var _extra_count := 0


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


## The one leaf material every standing harvestable tree shares, so the
## camera's see-through channel (Occlusion) reaches all of them at once.
static func canopy_material() -> ShaderMaterial:
	if _canopy == null:
		_canopy = ShaderMaterial.new()
		_canopy.shader = LEAF_SHADER
	return _canopy


func _generate(kind: String, variant: int, spent: bool) -> ArrayMesh:
	_rng.seed = 9017 + 731 * variant
	_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	_leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	_extra.begin(Mesh.PRIMITIVE_TRIANGLES)
	if kind == "shale":
		return _shale(spent)
	if not kind in ["tree", "willow", "rowan", "yew"]:
		return _quarry(spent, kind)
	if kind == "yew":
		_yew(spent)
	else:
		_alder(spent, kind == "willow", kind == "rowan")
	# rowan bark is smooth and finely banded, yew red-brown and flaking;
	# every trunk clears like the leaves
	var bark := Pbr.bark(Color("a39483"))
	if kind == "rowan":
		bark = Pbr.bark(Color("b9b5ab"), Vector3(1.0, 0.35, 1.0))
	elif kind == "yew":
		bark = Pbr.bark(Color("9c6552"), Vector3(1.0, 0.5, 1.0))
	_wood.set_material(bark)
	_wood.generate_tangents()
	var mesh := _wood.commit()
	if spent:
		_leaves.set_material(TIMBER)
		_leaves.generate_tangents()
	else:
		_leaves.set_material(canopy_material())
	_leaves.commit(mesh)
	if _extra_count > 0:
		var berry := StandardMaterial3D.new()
		berry.albedo_color = Color("d9423a") if kind == "yew" else Color("c8341c")   # yew arils are a softer, waxy red
		berry.roughness = 0.28
		berry.clearcoat_enabled = true
		berry.clearcoat = 0.6
		_extra.set_material(berry)
		_extra.commit(mesh)
	return mesh


func _alder(spent: bool, willow: bool, rowan := false) -> void:
	var slim := 0.78 if rowan else 1.0
	var trunk := [Vector3(0, -0.06, 0), Vector3(0, 0.13, 0), Vector3(0.02, 0.38, 0.01)]
	var widths := [0.259 * slim, 0.198 * slim, 0.149 * slim]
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
		widths.append((0.142 - i * 0.02) * slim)
	_tube(trunk, widths, 18)
	# Rising scaffold branches alternate in a spiral, with shorter limbs near the tip.
	# A rowan's crown is narrower and its limbs climb more steeply.
	for i in 14:
		var t := i / 14.0
		var radius := _rng.randf_range(0.72, 1.09) * sqrt(1.0 - 0.86 * t) * (0.72 if rowan else 1.0)
		var out := _radial(i * GOLDEN_ANGLE)
		var side := out.cross(Vector3.UP)
		var level := 4.0 + t * 4.7
		var origin: Vector3 = trunk[int(level)].lerp(trunk[int(level) + 1], fmod(level, 1.0))
		var climb := 1.5 if rowan else 1.0
		var fork := origin + out * radius * 0.43 + Vector3.UP * 0.34 * climb
		var end := fork + out * radius * 0.48 + Vector3.UP * _rng.randf_range(0.29, 0.51) * climb
		_tube([origin, fork, end], [(0.059 - 0.028 * t) * slim, 0.028 * slim, 0.009], 9)
		for j in 5:
			var base := fork.lerp(end, j * 0.245)
			var spread := 1.0 if j % 2 == 0 else -1.0
			var tip := base + side * _rng.randf_range(0.16, 0.36) * spread
			tip += out * _rng.randf_range(0.035, 0.23) + Vector3.UP * _rng.randf_range(-0.09, 0.27)
			_tube([base, tip], [0.016, 0.004], 5)
			if rowan:
				_rowan_spray(base, tip, out, i)
				if j == 4 or (j == 2 and i % 3 == 0):
					_berries(tip + Vector3.DOWN * 0.04)
				continue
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



## Bog yew: a broad, low evergreen from a short fluted trunk that parts into
## three leaders. Near-level limbs droop at their tips under flat sprays of
## dark needles, with a few red arils; the felled yew leaves a wide stump.
func _yew(spent: bool) -> void:
	for i in 9:
		var out := _radial(i * GOLDEN_ANGLE)
		var length := _rng.randf_range(0.3, 0.5)
		_tube([out * 0.07 + Vector3.UP * 0.2, out * 0.24 + Vector3.UP * 0.05,
			out * length - Vector3.UP * 0.02], [0.08, 0.085, 0.024], 8)
	if spent:
		var stump := [Vector3(0, -0.06, 0), Vector3(0, 0.16, 0), Vector3(0.02, 0.34, 0.01)]
		_tube(stump, [0.31, 0.24, 0.17], 18)
		_cut_face(stump.back())
		return
	var fork := Vector3(0.03, 0.72, 0.0)
	_tube([Vector3(0, -0.06, 0), Vector3(0, 0.18, 0), Vector3(0.02, 0.45, 0.01), fork], [0.31, 0.26, 0.22, 0.2], 18)
	var tops: Array[Vector3] = []
	for l in 3:
		var dir := _radial(l * TAU / 3.0 + _rng.randf_range(-0.3, 0.3))
		var top := fork + dir * _rng.randf_range(0.35, 0.55) + Vector3.UP * _rng.randf_range(1.35, 1.75)
		_tube([fork - Vector3.UP * 0.1, fork.lerp(top, 0.5) + dir * 0.08, top], [0.15, 0.1, 0.04], 12)
		tops.append(top)
	for i in 18:
		var t := i / 18.0
		var base: Vector3 = fork.lerp(tops[i % 3], 0.15 + 0.75 * t)
		var out := _radial(i * GOLDEN_ANGLE)
		var reach := _rng.randf_range(0.75, 1.15) * (1.0 - 0.55 * t)
		var elbow := base + out * reach * 0.55 + Vector3.UP * 0.12
		var tip := base + out * reach + Vector3.DOWN * _rng.randf_range(0.05, 0.2)
		_tube([base, elbow, tip], [0.05 - 0.025 * t, 0.025, 0.008], 7)
		for j in 6:
			var at := base.lerp(elbow, 0.5 + j * 0.4) if j < 2 else elbow.lerp(tip, (j - 1) / 5.0)
			_yew_spray(at, (out + _radial(j * GOLDEN_ANGLE + i) * 0.6).normalized())
	for top in tops:   # a dense cap over each leader
		for k in 7:
			var d := (_radial(k * GOLDEN_ANGLE) + Vector3.UP * 0.6).normalized()
			_yew_spray(top + d * 0.12, d)


## A flat yew twig with two rows of short needles, now and then an aril.
func _yew_spray(start: Vector3, heading: Vector3) -> void:
	var twig := (heading + Vector3.UP * _rng.randf_range(-0.15, 0.25)).normalized() * _rng.randf_range(0.26, 0.38)
	_tube([start, start + twig], [0.006, 0.002], 3)
	var across := twig.cross(Vector3.UP).normalized()
	if across.length_squared() < 0.01:
		across = Vector3.RIGHT
	for m in 7:
		var stem := start + twig * (0.12 + m * 0.125)
		for s: float in [-1.0, 1.0]:
			var d := (across * s + twig.normalized() * 0.35 + Vector3.DOWN * 0.08).normalized()
			_leaf(stem, d, _rng.randf_range(0.075, 0.1), false, false, true)
	if _rng.randf() < 0.22:
		_ball(start + twig * 0.6 + Vector3.DOWN * 0.03, 0.016)

## Rowan foliage: pinnate leaves, each a slender stalk with paired narrow
## leaflets and one at the tip, fanning out along the twig.
func _rowan_spray(base: Vector3, tip: Vector3, out: Vector3, i: int) -> void:
	for k in 4:
		var start := base.lerp(tip, 0.16 + 0.24 * k)
		var heading := (_radial(k * GOLDEN_ANGLE + i * 0.7) + out * 0.4).normalized()
		var rachis := (heading + Vector3.UP * _rng.randf_range(-0.25, 0.3)).normalized() * _rng.randf_range(0.26, 0.34)
		_tube([start, start + rachis], [0.004, 0.0015], 3)
		var across := rachis.cross(Vector3.UP).normalized()
		for m in 5:
			var stem := start + rachis * (0.2 + m * 0.18)
			for s: float in [-1.0, 1.0]:
				var d := (across * s + rachis.normalized() * 0.45 + Vector3.DOWN * 0.18).normalized()
				_leaf(stem, d, _rng.randf_range(0.075, 0.105), false, true)
		_leaf(start + rachis, rachis.normalized(), 0.09, false, true)


## A domed cluster of glossy berries hanging from a twig end.
func _berries(center: Vector3) -> void:
	var count := _rng.randi_range(9, 14)
	for b in count:
		var a := b * GOLDEN_ANGLE
		var r := 0.065 * sqrt(float(b) / count)
		var p := center + _radial(a) * r + Vector3.DOWN * (r * r * 6.0 + _rng.randf_range(0.0, 0.015))
		_ball(p, _rng.randf_range(0.017, 0.023))


func _ball(c: Vector3, radius: float) -> void:
	var rings := 4
	var sides := 6
	var first := _extra_count
	for j in rings + 1:
		var phi := PI * j / rings - PI * 0.5
		for i in sides + 1:
			var theta := TAU * i / sides
			var n := Vector3(cos(phi) * cos(theta), sin(phi), cos(phi) * sin(theta))
			_extra.set_normal(n)
			_extra.set_uv(Vector2(float(i) / sides, float(j) / rings))
			_extra.add_vertex(c + n * radius)
			if i and j:
				var a := first + (j - 1) * (sides + 1) + i - 1
				for idx: int in [a, a + 1, a + sides + 1, a + 1, a + sides + 2, a + sides + 1]:
					_extra.add_index(idx)
			_extra_count += 1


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


func _leaf(start: Vector3, direction: Vector3, length: float, willow := false, rowan := false, yew := false) -> void:
	var side := direction.cross(Vector3.UP).normalized().rotated(direction, _rng.randf_range(-0.92, 0.92))
	var normal := side.cross(direction).normalized()
	var tone := Color("285121").lerp(Color("a4b844"), _rng.randf_range(0.0, 0.84)).srgb_to_linear()
	var middle := start + direction * length * 0.51
	if willow:
		tone = tone.lerp(Color("73966a").srgb_to_linear(), 0.46)
	if rowan:
		# deep, slightly blue leaflets; a few already turning to amber
		tone = tone.lerp(Color("3c6b3a").srgb_to_linear(), 0.4)
		if _rng.randf() < 0.09:
			tone = Color("c8762a").srgb_to_linear()
	if yew:
		# dark, glossy needles, paler on the newest growth
		tone = Color("1c3818").lerp(Color("4d6e2e"), _rng.randf_range(0.0, 0.7) * _rng.randf()).srgb_to_linear()
	var edge := side * length * (0.12 if willow or yew else (0.24 if rowan else 0.38))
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


func _quarry(spent: bool, kind: String) -> ArrayMesh:
	var tin := kind == "tin"
	var sun := kind == "sunstone"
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
	if sun:
		_sun_crystals(spent)
	if spent:
		var rubble := STONE.duplicate() as StandardMaterial3D
		rubble.albedo_color = Color("a8957c") if sun else Color("928d88")
		_wood.set_material(rubble)
	else:
		var ore := ShaderMaterial.new()
		ore.shader = VEIN_SHADER
		ore.set_shader_parameter("tin", tin)
		ore.set_shader_parameter("sun", sun)
		ore.set_shader_parameter("granite", STONE.albedo_texture)
		ore.set_shader_parameter("relief", STONE.normal_texture)
		ore.set_shader_parameter("grain", STONE.roughness_texture)
		_wood.set_material(ore)
	_wood.generate_normals()
	_wood.generate_tangents()
	var mesh := _wood.commit()
	if _extra_count > 0:
		var amber := StandardMaterial3D.new()
		amber.albedo_color = Color("f0a53a")
		amber.metallic = 0.1
		amber.roughness = 0.18
		amber.emission_enabled = true
		amber.emission = Color("ff9a2e")
		amber.emission_energy_multiplier = 0.4 if spent else 1.1   # reads in full sun
		amber.rim_enabled = true
		amber.rim = 0.4
		_extra.generate_normals()
		_extra.set_material(amber)
		_extra.commit(mesh)
	return mesh


## Blue shale: thin blue-grey plates stacked into a low, stepped outcrop,
## one slab split away and leaning on it and flakes at its foot. A worked-out
## seam is a few plates and a scatter of flakes.
func _shale(spent: bool) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = _rng.randi_range(0, 9999)
	noise.frequency = 2.4
	noise.fractal_octaves = 3
	var lift := 0.0
	for i in (2 if spent else 7):
		var w := _rng.randf_range(0.36, 0.52) * (1.0 - i * 0.07)
		var h := _rng.randf_range(0.045, 0.075)
		var off := Vector3(_rng.randf_range(-0.08, 0.08), 0, _rng.randf_range(-0.08, 0.08))
		_boulder(noise, off + Vector3(0, lift + h, 0), Vector3(w, h, w * _rng.randf_range(0.7, 0.9)), 20)
		lift += h * 1.75
	if not spent:
		_boulder(noise, Vector3(0.4, 0.24, 0.06), Vector3(0.05, 0.26, 0.21), 16)
	for i in 9:
		var s := _rng.randf_range(0.05, 0.12)
		_boulder(noise, _radial(i * GOLDEN_ANGLE) * _rng.randf_range(0.45, 0.6) + Vector3.UP * s * 0.2, Vector3(s * 1.3, s * 0.3, s), 10)
	var slate := STONE.duplicate() as StandardMaterial3D
	slate.albedo_color = Color("8c9aab") if not spent else Color("97a0aa")
	_wood.set_material(slate)
	_wood.generate_normals()
	_wood.generate_tangents()
	return _wood.commit()


## Sunstone: amber hexagonal crystals breaking out of the warm rock, or a
## few broken shards among the rubble once the seam is worked out.
func _sun_crystals(spent: bool) -> void:
	if spent:
		for i in 3:
			var out := _radial(i * 2.2 + 0.4)
			_prism(out * 0.26 + Vector3.UP * 0.02, (out * 0.9 + Vector3.UP).normalized(), 0.03, _rng.randf_range(0.07, 0.11))
		return
	# Two clusters radiate from the heart of the main boulder and break
	# through its surface, so most of each crystal stands clear of the rock.
	var heart := Vector3(0, 0.35, 0)
	for cluster in 2:
		var facing := cluster * PI + _rng.randf_range(-0.4, 0.4)
		for i in 5:
			var out := _radial(facing + (i - 2) * 0.32)
			var lean := _rng.randf_range(0.3, 0.6)
			var axis := (out * lean + Vector3.UP * _rng.randf_range(0.8, 1.2)).normalized()
			var length := _rng.randf_range(0.2, 0.32) * (1.0 if i != 2 else 1.2)
			_prism(heart + axis * 0.38, axis, _rng.randf_range(0.04, 0.06), length)


## A hexagonal crystal with a six-faced point. Unindexed for crisp facets.
func _prism(root: Vector3, axis: Vector3, radius: float, length: float) -> void:
	var u := axis.cross(Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.RIGHT).normalized()
	var v := axis.cross(u)
	var top := root + axis * length
	var apex := top + axis * radius * 1.6
	for i in 6:
		var a0 := TAU * i / 6.0
		var a1 := TAU * (i + 1) / 6.0
		var d0 := (u * cos(a0) + v * sin(a0)) * radius
		var d1 := (u * cos(a1) + v * sin(a1)) * radius
		for p: Vector3 in [root + d0, top + d0, top + d1, root + d0, top + d1, root + d1, top + d0, apex, top + d1]:
			_extra.set_uv(Vector2(float(i) / 6.0, (p - root).dot(axis) / (length + radius * 1.6)))
			_extra.add_vertex(p)
			_extra_count += 1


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
