class_name WorldBuilder
extends Node3D
## Builds the static Bellwater scenery. Realistic pass: physically based sky
## and sun, a PBR splat terrain from the shared material library, refractive
## water and wind-blown grass. Buildings, landmarks, fences and the far trees
## below still use the transitional low-poly builders (Props) and are being
## replaced. Inside the 21x17 grid the ground stays flat at y = 0.

const GRID_MIN := Vector2(-0.5, -0.5)
const GRID_MAX := Vector2(20.5, 16.5)
const POND := Vector2(-5.0, 11.0)
const TERRAIN_MIN := Vector2(-16.0, -14.0)
const TERRAIN_MAX := Vector2(36.0, 30.0)
const CELL := 0.5
const SPLAT_PER_M := 5.0
## Lanes as [from, to, half width] in world metres (tile centres).
const EARTH_LANES := [
	[Vector2(4, 6), Vector2(10, 6), 0.55], [Vector2(4, 6), Vector2(4, 7.4), 0.5], [Vector2(10, 6), Vector2(10, 7.4), 0.5],
	[Vector2(7, -6), Vector2(7, 13), 0.6], [Vector2(7, 13), Vector2(13, 13), 0.5],
	[Vector2(17, 8), Vector2(17, 11), 0.5], [Vector2(17, 11), Vector2(19, 11), 0.45],
	[Vector2(24, 4.4), Vector2(24, 8), 0.55], [Vector2(-4, 8), Vector2(-4, 9), 0.5],
]
const COBBLE_ROADS := [[Vector2(-16, 8), Vector2(36, 8), 0.7]]

var noise := FastNoiseLite.new()
var path_tiles := {}
var animated: Array[Dictionary] = []   # {node, axis, speed} spinning parts
var bell: Node3D
var sun: DirectionalLight3D
var splat: Image
var grass_maps := {}
var grass_clumps := 0
## Building footprints (world x/z rects) that grass and scatter avoid.
var footprints: Array[Rect2] = []
## Solid props outside buildings as (x, z, radius) for clearance checks.
var obstacles: Array[Vector3] = []
## Roof outlines for the minimap: [{rect: Rect2, color: Color}].
var roofs: Array[Dictionary] = []
## Scenery tree trunks (world x/z) and crown radii for the minimap.
var tree_spots: Array[Vector3] = []
## Painted top-down terrain for the HUD minimap, shared by all minimaps.
static var map_texture: Texture2D
static var map_bounds := Rect2()
const MAP_PX_PER_M := 5.0
var _time := 0.0


func build() -> void:
	noise.seed = 1207
	noise.frequency = 0.07
	noise.fractal_octaves = 3
	_define_paths()
	_build_environment()
	_build_terrain()
	_build_water()
	_build_cottages()
	Buildings.bridge(self, Vector3(Grid.BRIDGE.x, 0, Grid.BRIDGE.y))
	_build_border()
	_build_beyond()
	_build_ground_detail()
	_paint_map()


func _process(delta: float) -> void:
	_time += delta
	for a in animated:
		(a.node as Node3D).rotate_object_local(a.axis, a.speed * delta)
	if bell != null:
		bell.rotation.x = sin(_time * 1.4) * 0.12


# --- Height field ------------------------------------------------------------

func height_at(x: float, z: float) -> float:
	var dx := maxf(maxf(GRID_MIN.x - x, x - GRID_MAX.x), 0.0)
	var dz := maxf(maxf(GRID_MIN.y - z, z - GRID_MAX.y), 0.0)
	var d := sqrt(dx * dx + dz * dz)
	var h := 0.0
	if d > 0.0:
		var n := (noise.get_noise_2d(x, z) + 1.0) * 0.5
		h = d * 0.04 + smoothstep(3.0, 13.0, d) * (0.6 + n * 3.8)
		if z > GRID_MAX.y and x > -1.0 and x < 14.5:
			h *= 0.12 + smoothstep(23.5, 27.0, z) * 0.88   # southern fields
		if z < GRID_MIN.y and z > -8.0 and x > 0.0 and x < 20.0:
			h *= 0.12 + smoothstep(-6.5, -9.5, z) * 0.88   # northern square
		var pd := Vector2(x, z).distance_to(POND)
		h *= smoothstep(2.4, 5.0, pd)
	var rd := absf(x - Grid.RIVER_X)
	if d > 0.0:
		h *= smoothstep(0.9, 3.5, rd)
	h -= 0.55 * (1.0 - smoothstep(0.4, 0.8, rd))
	var pond_d := Vector2(x, z).distance_to(POND)
	h -= 0.5 * (1.0 - smoothstep(1.8, 2.7, pond_d))
	return h


# --- Paths -------------------------------------------------------------------

func _define_paths() -> void:
	var segs := [
		[Vector2i(-7, 8), Vector2i(31, 8)],
		[Vector2i(4, 6), Vector2i(10, 6)], [Vector2i(4, 6), Vector2i(4, 7)], [Vector2i(10, 6), Vector2i(10, 7)],
		[Vector2i(7, -6), Vector2i(7, 13)], [Vector2i(7, 13), Vector2i(13, 13)],
		[Vector2i(17, 8), Vector2i(17, 11)], [Vector2i(18, 11), Vector2i(19, 11)],
		[Vector2i(24, 2), Vector2i(24, 8)], [Vector2i(-4, 8), Vector2i(-4, 9)],
	]
	for s in segs:
		var a: Vector2i = s[0]
		var b: Vector2i = s[1]
		for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
			for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
				path_tiles[Vector2i(x, y)] = true
	for x in range(4, 15):
		for y in range(-6, -1):
			path_tiles[Vector2i(x, y)] = true   # bell square


func is_path(x: float, z: float) -> bool:
	return path_tiles.has(Vector2i(roundi(x), roundi(z)))


# --- Sky, light, atmosphere --------------------------------------------------

func _build_environment() -> void:
	var clouds := NoiseTexture2D.new()
	clouds.width = 512
	clouds.height = 512
	clouds.seamless = true
	clouds.generate_mipmaps = true
	var cn := FastNoiseLite.new()
	cn.seed = 4411
	cn.frequency = 0.012
	cn.fractal_octaves = 5
	clouds.noise = cn
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	sky_mat.set_shader_parameter("clouds", clouds)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 0.9
	env.ssao_intensity = 2.2
	env.ssao_detail = 0.6
	env.ssil_enabled = true
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.8
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.2
	env.fog_enabled = true
	env.fog_light_color = Color("c9cfd2")
	env.fog_density = 0.0045
	env.fog_aerial_perspective = 0.6
	env.fog_sky_affect = 0.15
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.006
	env.volumetric_fog_albedo = Color("e9e3d8")
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 48.0
	env.volumetric_fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.04
	env.adjustment_contrast = 1.03
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color("ffe6c4")
	sun.light_energy = 2.4
	sun.light_angular_distance = 0.6
	sun.rotation_degrees = Vector3(-34, -42, 0)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.0
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_max_distance = 60.0
	sun.directional_shadow_split_1 = 0.08
	sun.directional_shadow_split_2 = 0.22
	sun.directional_shadow_split_3 = 0.5
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.light_volumetric_fog_energy = 1.2
	add_child(sun)


# --- Terrain -----------------------------------------------------------------

## Smooth heightfield with one PBR splat shader. Inside the play grid the
## ground stays at y = 0 so it matches the server's walkable tiles exactly.
func _build_terrain() -> void:
	var nx := int((TERRAIN_MAX.x - TERRAIN_MIN.x) / CELL)
	var nz := int((TERRAIN_MAX.y - TERRAIN_MIN.y) / CELL)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	verts.resize((nx + 1) * (nz + 1))
	normals.resize(verts.size())
	uvs.resize(verts.size())
	for iz in nz + 1:
		for ix in nx + 1:
			var x := TERRAIN_MIN.x + ix * CELL
			var z := TERRAIN_MIN.y + iz * CELL
			var i := iz * (nx + 1) + ix
			verts[i] = Vector3(x, height_at(x, z), z)
			var e := 0.25
			var dx := height_at(x + e, z) - height_at(x - e, z)
			var dz := height_at(x, z + e) - height_at(x, z - e)
			normals[i] = Vector3(-dx, 2.0 * e, -dz).normalized()
			uvs[i] = Vector2(x, z)
	for iz in nz:
		for ix in nx:
			var a := iz * (nx + 1) + ix
			var b := a + 1
			var c := a + nx + 1
			var d := c + 1
			idx.append_array([a, b, d, a, d, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = mesh
	mi.material_override = _terrain_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	add_child(mi)


func _terrain_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/terrain.gdshader")
	for key in ["grass", "earth", "cobble", "rock"]:
		var maps := Pbr.maps(key)
		m.set_shader_parameter(key + "_albedo", maps.albedo)
		m.set_shader_parameter(key + "_normal", maps.normal)
		m.set_shader_parameter(key + "_rough", maps.roughness)
		m.set_shader_parameter(key + "_scale", maps.scale)
	grass_maps = Pbr.maps("grass")
	_paint_splat()
	m.set_shader_parameter("splat", ImageTexture.create_from_image(splat))
	m.set_shader_parameter("splat_rect", Vector4(TERRAIN_MIN.x, TERRAIN_MIN.y, TERRAIN_MAX.x - TERRAIN_MIN.x, TERRAIN_MAX.y - TERRAIN_MIN.y))
	var macro := NoiseTexture2D.new()
	macro.width = 256
	macro.height = 256
	macro.seamless = true
	macro.generate_mipmaps = true
	var mn := FastNoiseLite.new()
	mn.seed = 77
	mn.frequency = 0.02
	mn.fractal_octaves = 4
	macro.noise = mn
	m.set_shader_parameter("macro", macro)
	return m


## Paints earth lanes, the cobbled road and square, wet banks and a few
## trodden patches into an RGBA weight image (r earth, g cobble, b rock, a wet).
func _paint_splat() -> void:
	var w := int((TERRAIN_MAX.x - TERRAIN_MIN.x) * SPLAT_PER_M)
	var h := int((TERRAIN_MAX.y - TERRAIN_MIN.y) * SPLAT_PER_M)
	splat = Image.create(w, h, false, Image.FORMAT_RGBA8)
	var edge := FastNoiseLite.new()
	edge.seed = 31
	edge.frequency = 0.9
	edge.fractal_octaves = 2
	for py in h:
		for px in w:
			var x := TERRAIN_MIN.x + (px + 0.5) / SPLAT_PER_M
			var z := TERRAIN_MIN.y + (py + 0.5) / SPLAT_PER_M
			var wobble := edge.get_noise_2d(x, z) * 0.22
			var earth := 0.0
			for s in EARTH_LANES:
				earth = maxf(earth, _band(x, z, s[0], s[1], s[2] + wobble))
			var cobble := 0.0
			for s in COBBLE_ROADS:
				cobble = maxf(cobble, _band(x, z, s[0], s[1], s[2] + wobble * 0.5))
			if x > 3.6 and x < 14.4 and z > -6.4 and z < -1.6:
				cobble = maxf(cobble, 1.0 - smoothstep(-0.2, 0.3, _rect_dist(x, z, Vector2(4.0, -6.0), Vector2(14.0, -2.0)) + wobble))
			# trodden dirt where the road meets the cobbles and around doors
			earth = maxf(earth, cobble * 0.35)
			var rd := absf(x - Grid.RIVER_X)
			var pond := Vector2(x, z).distance_to(POND)
			var wet := maxf(1.0 - smoothstep(0.75, 1.25 + wobble, rd), 1.0 - smoothstep(2.4, 2.9 + wobble, pond))
			if Vector2i(roundi(x), roundi(z)) == Grid.BRIDGE:
				wet *= 0.4
			var bank := maxf(1.0 - smoothstep(0.9, 1.6 + wobble, rd), 1.0 - smoothstep(2.6, 3.3, pond))
			earth = maxf(earth, bank * 0.65)
			var rock := (1.0 - smoothstep(0.0, 0.6, rd)) * 0.8
			cobble = minf(cobble, 1.0 - rock)
			earth = minf(earth, 1.0 - cobble - rock)
			splat.set_pixel(px, py, Color(clampf(earth, 0.0, 1.0), clampf(cobble, 0.0, 1.0), clampf(rock, 0.0, 1.0), clampf(wet, 0.0, 1.0)))


func _band(x: float, z: float, a: Vector2, b: Vector2, half_width: float) -> float:
	var p := Vector2(x, z)
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	var d := p.distance_to(a + ab * t)
	return 1.0 - smoothstep(half_width - 0.18, half_width + 0.18, d)


func _rect_dist(x: float, z: float, lo: Vector2, hi: Vector2) -> float:
	var dx := maxf(maxf(lo.x - x, x - hi.x), 0.0)
	var dz := maxf(maxf(lo.y - z, z - hi.y), 0.0)
	return sqrt(dx * dx + dz * dz)


## 0..1 how much a point lies on a road or lane (paint edges excluded).
## The market square counts only when include_square is set: stalls and the
## well may stand in it, but never on the lanes that cross it.
func lane_weight(x: float, z: float, include_square: bool = true) -> float:
	var best := 0.0
	for s in EARTH_LANES + COBBLE_ROADS:
		best = maxf(best, _band(x, z, s[0], s[1], s[2]))
	if include_square and x > 3.6 and x < 14.4 and z > -6.4 and z < -1.6:
		best = maxf(best, 1.0 - smoothstep(-0.2, 0.3, _rect_dist(x, z, Vector2(4.0, -6.0), Vector2(14.0, -2.0))))
	return best


## Splat weights at a world point (for placement of grass and props).
func ground_at(x: float, z: float) -> Color:
	var px := clampi(int((x - TERRAIN_MIN.x) * SPLAT_PER_M), 0, splat.get_width() - 1)
	var py := clampi(int((z - TERRAIN_MIN.y) * SPLAT_PER_M), 0, splat.get_height() - 1)
	return splat.get_pixel(px, py)


# --- Water -------------------------------------------------------------------

func _build_water() -> void:
	var water := Palette.water()
	var river := PlaneMesh.new()
	river.size = Vector2(2.6, TERRAIN_MAX.y - TERRAIN_MIN.y)
	river.subdivide_width = 6
	river.subdivide_depth = 160
	var mi := Palette.mesh_instance(river, water, self, false)
	mi.name = "River"
	mi.position = Vector3(Grid.RIVER_X, -0.13, (TERRAIN_MAX.y + TERRAIN_MIN.y) * 0.5)
	var pond := PlaneMesh.new()
	pond.size = Vector2(6.0, 6.0)
	pond.subdivide_width = 24
	pond.subdivide_depth = 24
	var pm := Palette.mesh_instance(pond, water, self, false)
	pm.name = "Pond"
	pm.position = Vector3(POND.x, -0.13, POND.y)
	# Reeds around the pond, lily pads and a timber jetty.
	var b := Pbr.Batch.new()
	var r := RandomNumberGenerator.new()
	r.seed = 61
	var reed := Pbr.plain(Color("6f7f45"), 0.7)
	for i in 70:
		var a := r.randf() * TAU
		var p := POND + Vector2(cos(a), sin(a)) * r.randf_range(2.05, 2.7)
		var tall := r.randf_range(0.7, 1.3)
		var lean := Vector3(r.randf_range(-6, 6), r.randf() * 360.0, r.randf_range(-6, 6))
		b.cylinder(0.008, 0.003, tall, Vector3(p.x, height_at(p.x, p.y) + tall * 0.5 - 0.05, p.y), reed, lean, 4)
	var pad := Pbr.plain(Color("3f6a32"), 0.45)
	for i in 9:
		var a := r.randf() * TAU
		var p := POND + Vector2(cos(a), sin(a)) * r.randf_range(0.6, 1.8)
		b.cylinder(0.17, 0.17, 0.008, Vector3(p.x, -0.12, p.y), pad, Vector3.ZERO, 14)
	var deck := Pbr.material("timber", Color("b9a48c"))
	for i in 7:
		b.box(Vector3(1.0, 0.05, 0.2), Vector3(-2.9, 0.08, 9.4 + i * 0.22), deck, Vector3(0, r.randf_range(-2, 2), 0))
	for sx in [-1, 1]:
		for sz in [0, 1]:
			b.cylinder(0.06, 0.06, 0.9, Vector3(-2.9 + sx * 0.45, -0.25, 9.35 + sz * 1.3), Pbr.material("bark"), Vector3.ZERO, 8)
	b.commit(self, "Pond")


# --- Paths, cottages, fence ---------------------------------------------------

func _build_cottages() -> void:
	# The two contract houses fill tiles x3..5 and x9..11 over y3..5; doors face the lane at y=6.
	# No yard clutter: every tile around them is walkable.
	_house(Vector3(4, 0, 4), 0.0, {"name": "CottageWest", "plaster": Color("eee5d2"), "shutter": Color("56786f"), "clutter": false})
	_house(Vector3(10, 0, 4), 0.0, {"name": "CottageEast", "plaster": Color("e9d8b9"), "shutter": Color("8a4b3a"), "roof": Color(0.8, 0.84, 0.9), "cupola": true, "clutter": false})


## Places a cottage and records its footprint so grass and scatter avoid it.
func _house(pos: Vector3, yaw: float, o: Dictionary) -> Node3D:
	var root := Buildings.cottage(self, pos, yaw, o)
	var w: float = o.get("w", 2.9) + 0.6
	var d: float = o.get("d", 2.9) + 1.4
	var size := Vector2(w, d) if absf(fmod(yaw, 180.0)) < 45.0 else Vector2(d, w)
	footprints.append(Rect2(Vector2(pos.x, pos.z) - size * 0.5, size))
	var rw: float = o.get("w", 2.9) + 0.76
	var rd: float = o.get("d", 2.9) + 0.76 + (0.44 if o.get("storeys", 1) > 1 else 0.0)
	var rsize := Vector2(rw, rd) if absf(fmod(yaw, 180.0)) < 45.0 else Vector2(rd, rw)
	roofs.append({"rect": Rect2(Vector2(pos.x, pos.z) - rsize * 0.5, rsize), "color": (o.get("roof", Color(0.9, 0.92, 0.96)) as Color) * Color(0.42, 0.45, 0.5)})
	return root


func _build_border() -> void:
	var b := Pbr.Batch.new()
	var mats := Buildings._m()
	var e := 0.75
	var x0 := -e
	var x1 := Grid.WIDTH - 1 + e
	var z0 := -e
	var z1 := Grid.HEIGHT - 1 + e
	var runs := [
		# north and south edges with gaps for the lane at x=7 and the river
		[Vector3(x0, 0, z0), Vector3(6.3, 0, z0)], [Vector3(7.7, 0, z0), Vector3(14.0, 0, z0)], [Vector3(16.0, 0, z0), Vector3(x1, 0, z0)],
		[Vector3(x0, 0, z1), Vector3(6.3, 0, z1)], [Vector3(7.7, 0, z1), Vector3(14.0, 0, z1)], [Vector3(16.0, 0, z1), Vector3(x1, 0, z1)],
		# west and east edges with gaps for the road at y=8
		[Vector3(x0, 0, z0), Vector3(x0, 0, 7.2)], [Vector3(x0, 0, 8.8), Vector3(x0, 0, z1)],
		[Vector3(x1, 0, z0), Vector3(x1, 0, 7.2)], [Vector3(x1, 0, 8.8), Vector3(x1, 0, z1)],
	]
	for r in runs:
		Buildings.fence(b, mats, r[0], r[1], height_at)
	# masonry gate piers where the road and lane pass the fence
	for p in [Vector3(x0, 0, 7.15), Vector3(x0, 0, 8.85), Vector3(x1, 0, 7.15), Vector3(x1, 0, 8.85), Vector3(6.25, 0, z0), Vector3(7.75, 0, z0)]:
		p.y = maxf(height_at(p.x, p.z), 0.0)
		b.box(Vector3(0.36, 1.25, 0.36), p + Vector3(0, 0.55, 0), mats.masonry)
		b.box(Vector3(0.44, 0.08, 0.44), p + Vector3(0, 1.21, 0), mats.masonry)
	b.commit(self, "Fence")


# --- Beyond the playable grid --------------------------------------------------

func _build_beyond() -> void:
	bell = Buildings.bell_tower(self, Vector3(9.5, height_at(9.5, -4.0), -4.0)).get_node("Bell")
	footprints.append(Rect2(7.9, -5.6, 3.2, 3.2))
	roofs.append({"rect": Rect2(8.05, -5.45, 2.9, 2.9), "color": Color(0.36, 0.38, 0.42)})
	var wheel := Buildings.watermill(self, Vector3(17.6, height_at(17.6, -3.2), -3.2), 90.0)
	footprints.append(Rect2(15.8, -5.6, 3.8, 4.8))
	roofs.append({"rect": Rect2(15.6, -5.6, 4.1, 4.9), "color": Color(0.36, 0.38, 0.42)})
	roofs.append({"rect": Rect2(23.1, 0.1, 3.8, 3.8), "color": Color(0.36, 0.38, 0.42), "round": true})
	animated.append({"node": wheel, "axis": Vector3.BACK, "speed": -0.55})
	var sails := Buildings.windmill(self, Vector3(25.0, height_at(25.0, 2.0), 2.0), -70.0)
	animated.append({"node": sails, "axis": Vector3.BACK, "speed": 0.35})
	_house(Vector3(2.6, height_at(2.6, -4.0), -4.0), 0.0, {"name": "SquareWest", "w": 4.0, "d": 3.2, "storeys": 2, "plaster": Color("f0e8d8"), "shutter": Color("3f5d7a"), "lit": true})
	_house(Vector3(12.8, height_at(12.8, -4.6), -4.6), 0.0, {"name": "SquareEast", "w": 3.4, "d": 3.0, "storeys": 2, "plaster": Color("e4cfa8"), "shutter": Color("5d7a4a")})
	_house(Vector3(23.5, height_at(23.5, 12.0), 12.0), -90.0, {"name": "EastFarm", "w": 4.4, "d": 3.6, "storeys": 2, "plaster": Color("ece0c8"), "shutter": Color("7a3f34"), "lit": true})
	_house(Vector3(-3.6, height_at(-3.6, 4.0), 4.0), 90.0, {"name": "WestCroft", "w": 3.6, "d": 3.0, "plaster": Color("e6dcc6"), "shutter": Color("4c6b66")})

	var b := Pbr.Batch.new()
	var mats := Buildings._m()
	Buildings.well(b, mats, Vector3(5.3, 0.0, -2.7))
	obstacles.append(Vector3(5.3, -2.7, 0.8))
	Buildings.market_stall(b, mats, Vector3(11.8, 0.0, -1.95), 180.0, Color("a8382f"))
	obstacles.append(Vector3(11.8, -1.95, 1.2))
	Buildings.market_stall(b, mats, Vector3(5.4, 0.0, -5.2), 90.0, Color("2f6a6c"))
	obstacles.append(Vector3(5.4, -5.2, 0.7))   # counter runs along the lane, 1 m deep
	for p in [Vector3(5.9, 0, -1.05), Vector3(8.1, 0, -1.05), Vector3(4.2, 0, -1.6), Vector3(14.2, 0, -2.4), Vector3(-1.25, 0, 9.4), Vector3(21.3, 0, 6.6)]:
		Buildings.lamp_post(b, mats, p, 90.0)
		obstacles.append(Vector3(p.x, p.z, 0.15))
	for i in 4:
		var bp := Vector3(13.5 + (i % 2) * 0.55, 0, -1.55 - (i / 2) * 0.55)
		Buildings.barrel(b, mats, bp)
		obstacles.append(Vector3(bp.x, bp.z, 0.3))
	Buildings.crate(b, mats, Vector3(4.3, 0, -3.0), 25.0)
	obstacles.append(Vector3(4.3, -3.0, 0.4))
	# fenced field to the south
	Buildings.fence(b, mats, Vector3(0.5, 0, 17.6), Vector3(6.3, 0, 17.6), height_at)
	Buildings.fence(b, mats, Vector3(7.7, 0, 17.6), Vector3(13.5, 0, 17.6), height_at)
	b.commit(self, "Square")
	_scatter_trees()

func _reserved(x: float, z: float, margin: float = 0.0) -> bool:
	if x > -1.4 - margin and x < 21.4 + margin and z > -1.4 - margin and z < 17.4 + margin:
		return true
	var g := ground_at(x, z)
	if g.r > 0.2 or g.g > 0.2 or absf(x - Grid.RIVER_X) < 1.8:
		return true
	if Vector2(x, z).distance_to(POND) < 3.4:
		return true
	if z > 17.0 and z < 25.5 and x > -0.5 and x < 14.5:
		return true
	for f: Rect2 in footprints:
		if f.grow(1.6 + margin).has_point(Vector2(x, z)):
			return true
	if Vector2(x, z).distance_to(Vector2(25, 2)) < 3.6:
		return true
	return false


## Scenery forest beyond the play area: broadleaf groves on the lowland,
## conifers on higher ground, shrubs along the fence and scattered boulders.
func _scatter_trees() -> void:
	var holder := Node3D.new()
	holder.name = "Forest"
	add_child(holder)
	var broad: Array[ArrayMesh] = []
	var tall: Array[ArrayMesh] = []
	for i in 4:
		broad.append(Forest.broadleaf(310 + i))
	for i in 2:
		tall.append(Forest.conifer(420 + i))
	var broad_x: Array = [[], [], [], []]
	var tall_x: Array = [[], []]
	var r := RandomNumberGenerator.new()
	r.seed = 84
	var spots: Array[Vector2] = []
	var tries := 0
	while spots.size() < 120 and tries < 9000:
		tries += 1
		var x := r.randf_range(TERRAIN_MIN.x + 1, TERRAIN_MAX.x - 1)
		var z := r.randf_range(TERRAIN_MIN.y + 1, TERRAIN_MAX.y - 1)
		if _reserved(x, z, 0.8):
			continue
		var dx := maxf(maxf(GRID_MIN.x - x, x - GRID_MAX.x), 0.0)
		var dz := maxf(maxf(GRID_MIN.y - z, z - GRID_MAX.y), 0.0)
		var d := sqrt(dx * dx + dz * dz)
		var density := clampf(0.2 + d * 0.1, 0.0, 1.0) * (0.45 + (noise.get_noise_2d(x * 0.6, z * 0.6) + 1.0) * 0.5)
		if r.randf() > density:
			continue
		var p := Vector2(x, z)
		var crowded := false
		for q in spots:
			if q.distance_squared_to(p) < 3.4 * 3.4:
				crowded = true
				break
		if crowded:
			continue
		spots.append(p)
		var y := height_at(x, z)
		var s := r.randf_range(0.85, 1.2)
		var xf := Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(s, s * r.randf_range(0.92, 1.1), s)), Vector3(x, y - 0.1, z))
		if y > 1.2 or r.randf() < 0.3:
			tall_x[r.randi() % 2].append(xf)
			tree_spots.append(Vector3(x, z, 2.0 * s))
		else:
			broad_x[r.randi() % 4].append(xf)
			tree_spots.append(Vector3(x, z, 2.8 * s))
	for i in 4:
		var list: Array[Transform3D] = []
		list.assign(broad_x[i])
		Forest.plant(holder, broad[i], list, "Broadleaf%d" % i)
	for i in 2:
		var list: Array[Transform3D] = []
		list.assign(tall_x[i])
		Forest.plant(holder, tall[i], list, "Conifer%d" % i)
	# shrubs just outside the fence line, never in a lane, road or river gap
	var shrubs: Array[Transform3D] = []
	for i in 56:
		var t := r.randf()
		var p := Vector3()
		match i % 4:
			0: p = Vector3(lerpf(-1.4, 21.4, t), 0, -1.6)
			1: p = Vector3(lerpf(-1.4, 21.4, t), 0, 17.6)
			2: p = Vector3(-1.6, 0, lerpf(-1.4, 17.4, t))
			3: p = Vector3(21.6, 0, lerpf(-1.4, 17.4, t))
		var g := ground_at(p.x, p.z)
		if g.r > 0.1 or g.g > 0.1 or absf(p.x - Grid.RIVER_X) < 1.6 or absf(p.z - 8.0) < 1.3 or absf(p.x - 7.0) < 1.2:
			continue
		var blocked := false
		for f: Rect2 in footprints:
			if f.grow(0.4).has_point(Vector2(p.x, p.z)):
				blocked = true
		if blocked:
			continue
		p.y = height_at(p.x, p.z)
		var s := r.randf_range(0.8, 1.3)
		shrubs.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * s), p))
	Forest.plant(holder, Forest.bush(530), shrubs, "Shrubs", false)
	# boulders, partly sunk
	var rocks: Array[Transform3D] = []
	for i in 40:
		var x := r.randf_range(TERRAIN_MIN.x + 1, TERRAIN_MAX.x - 1)
		var z := r.randf_range(TERRAIN_MIN.y + 1, TERRAIN_MAX.y - 1)
		if _reserved(x, z, 0.2):
			continue
		var s := r.randf_range(0.6, 1.8)
		rocks.append(Transform3D(Basis.from_euler(Vector3(r.randf_range(-0.2, 0.2), r.randf() * TAU, r.randf_range(-0.2, 0.2))).scaled(Vector3.ONE * s), Vector3(x, height_at(x, z) - 0.12 * s, z)))
	Forest.plant(holder, Forest.boulder(77), rocks, "Boulders")

# --- Grass and flowers -------------------------------------------------------

func _build_ground_detail() -> void:
	var holder := Node3D.new()
	holder.name = "Grass"
	add_child(holder)
	var mat := Meadow.grass_material(grass_maps.albedo, grass_maps.scale)
	var rect := Rect2(Vector2(-7.0, -6.0), Vector2(35.0, 30.0))
	grass_clumps = Meadow.scatter(holder, rect, 15.0, _grass_amount, height_at, mat, 501)


## 0..1 grass amount at a point: none on paths, banks, buildings or water,
## thinning with distance outside the play grid and on steep ground.
func _grass_amount(x: float, z: float) -> float:
	var g := ground_at(x, z)
	var bare := maxf(maxf(g.r, g.g), maxf(g.b, g.a))
	if bare > 0.45 or height_at(x, z) < -0.05:
		return 0.0
	for c: Rect2 in footprints:
		if c.has_point(Vector2(x, z)):
			return 0.0
	if Vector2(x, z).distance_to(POND) < 3.0:
		return 0.0
	var dx := maxf(maxf(GRID_MIN.x - x, x - GRID_MAX.x), 0.0)
	var dz := maxf(maxf(GRID_MIN.y - z, z - GRID_MAX.y), 0.0)
	var outside := sqrt(dx * dx + dz * dz)
	var patch := (noise.get_noise_2d(x * 1.3, z * 1.3) + 1.0) * 0.5
	return (1.0 - bare * 1.6) * clampf(1.0 - outside / 7.0, 0.0, 1.0) * lerpf(0.55, 1.0, patch)

# --- Minimap terrain ------------------------------------------------------------

## Paints a hill-shaded top-down image of ground, water, roofs and tree
## crowns for the HUD minimap, using the same data as the 3D scene.
func _paint_map() -> void:
	var w := int((TERRAIN_MAX.x - TERRAIN_MIN.x) * MAP_PX_PER_M)
	var h := int((TERRAIN_MAX.y - TERRAIN_MIN.y) * MAP_PX_PER_M)
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var light := Vector3(-0.5, 0.75, -0.45).normalized()
	for py in h:
		for px in w:
			var x := TERRAIN_MIN.x + (px + 0.5) / MAP_PX_PER_M
			var z := TERRAIN_MIN.y + (py + 0.5) / MAP_PX_PER_M
			var y := height_at(x, z)
			var g := ground_at(x, z)
			var n := (noise.get_noise_2d(x * 2.0, z * 2.0) + 1.0) * 0.5
			var col := Color(0.33, 0.47, 0.22).lerp(Color(0.42, 0.52, 0.26), n)
			col = col.lerp(Color(0.52, 0.4, 0.28), g.r)
			col = col.lerp(Color(0.62, 0.6, 0.55), g.g)
			col = col.lerp(Color(0.48, 0.47, 0.44), g.b)
			if y < -0.1:
				col = Color(0.2, 0.42, 0.5).lerp(Color(0.12, 0.3, 0.38), clampf((-y - 0.1) * 2.0, 0.0, 1.0))
			else:
				var e := 0.4
				var nrm := Vector3(height_at(x - e, z) - height_at(x + e, z), 2.0 * e, height_at(x, z - e) - height_at(x, z + e)).normalized()
				col = col * (0.72 + 0.4 * maxf(nrm.dot(light), 0.0))
				col = col.lightened(clampf(y * 0.05, 0.0, 0.2))
			img.set_pixel(px, py, col)
	var to_px := func(p: Vector2) -> Vector2: return (p - TERRAIN_MIN) * MAP_PX_PER_M
	# bridge deck
	var bp: Vector2 = to_px.call(Vector2(Grid.BRIDGE) - Vector2(1.45, 0.7))
	img.fill_rect(Rect2i(Vector2i(bp), Vector2i(Vector2(2.9, 1.4) * MAP_PX_PER_M)), Color(0.55, 0.42, 0.3))
	# tree crowns with a darker core
	for t: Vector3 in tree_spots:
		_disc(img, to_px.call(Vector2(t.x, t.y)), t.z * MAP_PX_PER_M, Color(0.16, 0.3, 0.14), Color(0.22, 0.38, 0.18))
	# roofs with drop shadow and ridge line
	for r: Dictionary in roofs:
		var rect: Rect2 = r.rect
		var a: Vector2 = to_px.call(rect.position)
		var s := rect.size * MAP_PX_PER_M
		if r.get("round", false):
			_disc(img, a + s * 0.5 + Vector2(2, 2), s.x * 0.5, Color(0.1, 0.12, 0.08), Color(0.1, 0.12, 0.08))
			_disc(img, a + s * 0.5, s.x * 0.5, r.color, (r.color as Color).lightened(0.2))
			continue
		img.fill_rect(Rect2i(Vector2i(a + Vector2(2, 3)), Vector2i(s)), Color(0.1, 0.12, 0.08))
		img.fill_rect(Rect2i(Vector2i(a), Vector2i(s)), r.color)
		var horizontal := s.x >= s.y
		if horizontal:
			img.fill_rect(Rect2i(Vector2i(a), Vector2i(int(s.x), int(s.y * 0.5))), (r.color as Color).lightened(0.18))
		else:
			img.fill_rect(Rect2i(Vector2i(a), Vector2i(int(s.x * 0.5), int(s.y))), (r.color as Color).lightened(0.18))
	img.generate_mipmaps()
	map_texture = ImageTexture.create_from_image(img)
	map_bounds = Rect2(TERRAIN_MIN, TERRAIN_MAX - TERRAIN_MIN)


func _disc(img: Image, c: Vector2, radius: float, edge: Color, core: Color) -> void:
	var r := int(ceil(radius))
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var d := Vector2(dx, dy).length()
			if d > radius:
				continue
			var px := int(c.x) + dx
			var py := int(c.y) + dy
			if px < 0 or py < 0 or px >= img.get_width() or py >= img.get_height():
				continue
			img.set_pixel(px, py, core.lerp(edge, d / maxf(radius, 0.001)))