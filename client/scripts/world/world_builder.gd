class_name WorldBuilder
extends Node3D
## Builds the static Bellwater scenery: sky and light, terrain, river, pond,
## paths, the two contract cottages, bridge, border fence and the village
## beyond the playable grid. Everything inside the 21x17 grid that blocks
## movement looks solid; decorations on walkable tiles stay ankle-high.

const GRID_MIN := Vector2(-0.5, -0.5)
const GRID_MAX := Vector2(20.5, 16.5)
const POND := Vector2(-5.0, 11.0)
const TERRAIN_MIN := Vector2(-16.0, -14.0)
const TERRAIN_MAX := Vector2(36.0, 30.0)
const CELL := 0.5

var noise := FastNoiseLite.new()
var path_tiles := {}
var animated: Array[Dictionary] = []   # {node, axis, speed} spinning parts
var bell: Node3D
var sun: DirectionalLight3D
var _time := 0.0


func build() -> void:
	noise.seed = 1207
	noise.frequency = 0.07
	noise.fractal_octaves = 3
	_define_paths()
	_build_environment()
	_build_terrain()
	_build_water()
	_build_path_stones()
	_build_cottages()
	Props.build_bridge(self, Vector3(Grid.BRIDGE.x, 0, Grid.BRIDGE.y))
	_build_border()
	_build_beyond()
	_build_ground_detail()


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
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("4f8fd0")
	sky_mat.sky_horizon_color = Color("f3d6ae")
	sky_mat.ground_horizon_color = Color("e9cfa8")
	sky_mat.ground_bottom_color = Color("5f7552")
	sky_mat.sun_angle_max = 20.0
	sky_mat.sky_curve = 0.12
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.ambient_light_sky_contribution = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color("f1dcc0")
	env.fog_density = 0.006
	env.fog_aerial_perspective = 0.35
	env.fog_sky_affect = 0.25
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.04
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color("ffe2b8")
	sun.light_energy = 1.25
	sun.rotation_degrees = Vector3(-42, -38, 0)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.4
	sun.directional_shadow_max_distance = 45.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.name = "SkyFill"
	fill.light_color = Color("a9c8ff")
	fill.light_energy = 0.22
	fill.rotation_degrees = Vector3(-60, 140, 0)
	add_child(fill)


# --- Terrain -----------------------------------------------------------------

func _build_terrain() -> void:
	var b := LowPoly.new(5)
	var nx := int((TERRAIN_MAX.x - TERRAIN_MIN.x) / CELL)
	var nz := int((TERRAIN_MAX.y - TERRAIN_MIN.y) / CELL)
	var heights := PackedFloat32Array()
	heights.resize((nx + 1) * (nz + 1))
	for iz in nz + 1:
		for ix in nx + 1:
			var x := TERRAIN_MIN.x + ix * CELL
			var z := TERRAIN_MIN.y + iz * CELL
			heights[iz * (nx + 1) + ix] = height_at(x, z)
	var r := b.rng()
	for iz in nz:
		for ix in nx:
			var x0 := TERRAIN_MIN.x + ix * CELL
			var z0 := TERRAIN_MIN.y + iz * CELL
			var v00 := Vector3(x0, heights[iz * (nx + 1) + ix], z0)
			var v10 := Vector3(x0 + CELL, heights[iz * (nx + 1) + ix + 1], z0)
			var v01 := Vector3(x0, heights[(iz + 1) * (nx + 1) + ix], z0 + CELL)
			var v11 := Vector3(x0 + CELL, heights[(iz + 1) * (nx + 1) + ix + 1], z0 + CELL)
			var flip := (ix + iz) % 2 == 0
			var tris := [[v00, v10, v11], [v00, v11, v01]] if flip else [[v00, v10, v01], [v10, v11, v01]]
			for t in tris:
				var c: Vector3 = (t[0] + t[1] + t[2]) / 3.0
				var n: Vector3 = (t[1] - t[0]).cross(t[2] - t[0]).normalized()
				if n.y < 0:
					n = -n
				b.tri(t[0], t[1], t[2], _ground_color(c, n, r), Vector3.UP)
	var mi := Palette.mesh_instance(b.commit(), Palette.solid(), self)
	mi.name = "Terrain"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED


func _ground_color(c: Vector3, n: Vector3, r: RandomNumberGenerator) -> Color:
	var jitter := r.randf_range(-0.035, 0.035)
	var col: Color
	if c.y < -0.18:
		col = Palette.RIVERBED
	elif c.y < -0.04 or (absf(c.x - Grid.RIVER_X) < 1.0 and absf(c.x - Grid.RIVER_X) > 0.45 and c.y < 0.25):
		col = Palette.SAND
	elif is_path(c.x, c.z) and c.y < 0.6:
		col = Palette.PATH.lerp(Palette.PATH_DARK, (noise.get_noise_2d(c.x * 3.0, c.z * 3.0) + 1.0) * 0.35)
	elif c.z > 17.6 and c.z < 23.4 and c.x > 0.6 and c.x < 13.4:
		col = Palette.WHEAT if int(floor(c.x)) % 2 == 0 else Palette.CROP_GREEN
		col = col.darkened(0.06) if int(floor(c.z * 2.0)) % 2 == 0 else col
	elif n.y < 0.72:
		col = Palette.CLIFF.lerp(Palette.GRASS_FAR, 0.25)
	else:
		var t := (noise.get_noise_2d(c.x * 1.7, c.z * 1.7) + 1.0) * 0.5
		col = Palette.GRASS_A.lerp(Palette.GRASS_B, t)
		if c.y > 1.2:
			col = col.lerp(Palette.GRASS_FAR, clampf((c.y - 1.2) / 2.5, 0.0, 0.8))
		if t > 0.78:
			col = col.lerp(Palette.MEADOW, 0.5)
	return col.lightened(jitter) if jitter > 0.0 else col.darkened(-jitter)


# --- Water -------------------------------------------------------------------

func _build_water() -> void:
	var river := PlaneMesh.new()
	river.size = Vector2(2.2, TERRAIN_MAX.y - TERRAIN_MIN.y)
	river.subdivide_width = 4
	river.subdivide_depth = 120
	var mi := Palette.mesh_instance(river, Palette.water(), self, false)
	mi.name = "River"
	mi.position = Vector3(Grid.RIVER_X, -0.13, (TERRAIN_MIN.y + TERRAIN_MAX.y) * 0.5)
	var pond := PlaneMesh.new()
	pond.size = Vector2(6.0, 6.0)
	pond.subdivide_width = 24
	pond.subdivide_depth = 24
	var pm := Palette.mesh_instance(pond, Palette.water(), self, false)
	pm.name = "Pond"
	pm.position = Vector3(POND.x, -0.13, POND.y)
	# reeds, lily pads and a little jetty
	var b := LowPoly.new(61)
	var r := b.rng()
	for i in 26:
		var a := r.randf() * TAU
		var p := POND + Vector2(cos(a), sin(a)) * r.randf_range(2.1, 2.6)
		b.add(LowPoly.cone(0.03, r.randf_range(0.35, 0.6), 3), LowPoly.at(Vector3(p.x, height_at(p.x, p.y) + 0.2, p.y), Vector3(r.randf_range(-8, 8), 0, r.randf_range(-8, 8))), Color("6c9a46"))
	for i in 7:
		var a := r.randf() * TAU
		var p := POND + Vector2(cos(a), sin(a)) * r.randf_range(0.6, 1.7)
		b.add(LowPoly.cyl(0.16, 0.16, 0.02, 7), LowPoly.at(Vector3(p.x, -0.11, p.y)), Color("4f8f43"))
		if i % 3 == 0:
			b.add(LowPoly.ball(0.05, 5, 2), LowPoly.at(Vector3(p.x, -0.07, p.y)), Color("f6d1e4"))
	for i in 5:
		b.add(LowPoly.box(Vector3(0.9, 0.06, 0.22)), LowPoly.at(Vector3(-3.0 - 0.12 * i, 0.08, 9.6 + i * 0.24), Vector3(0, 0, 0)), Palette.WOOD_LIGHT if i % 2 else Palette.WOOD)
	for sx in [-1, 1]:
		b.add(LowPoly.cyl(0.05, 0.05, 0.6, 5), LowPoly.at(Vector3(-3.0 + sx * 0.4, -0.1, 10.6)), Palette.TIMBER)
	Palette.mesh_instance(b.commit(), Palette.foliage(), self)


# --- Paths, cottages, fence ---------------------------------------------------

func _build_path_stones() -> void:
	var b := LowPoly.new(21)
	var r := b.rng()
	for t: Vector2i in path_tiles:
		if t == Grid.BRIDGE or (t.x == Grid.RIVER_X):
			continue
		var count := r.randi_range(1, 3)
		for i in count:
			var p := Vector3(t.x + r.randf_range(-0.35, 0.35), 0.0, t.y + r.randf_range(-0.35, 0.35))
			p.y = height_at(p.x, p.z) + 0.005
			b.add(LowPoly.cyl(r.randf_range(0.09, 0.16), r.randf_range(0.11, 0.18), 0.04, 6), LowPoly.at(p, Vector3(0, r.randf() * 60, 0)), Palette.STONE.lerp(Palette.PATH_DARK, r.randf() * 0.5), 0.01)
	var mi := Palette.mesh_instance(b.commit(), Palette.solid(), self, false)
	mi.name = "PathStones"


func _build_cottages() -> void:
	# The two contract houses occupy x3..5 and x9..11 over y3..5; doors face the lane at y=6.
	Props.build_cottage(self, Vector3(4, 0, 4), 0.0, Palette.ROOF_TEAL, 0, 11)
	Props.build_cottage(self, Vector3(10, 0, 4), 0.0, Palette.ROOF_TERRACOTTA, 1, 12)


func _build_border() -> void:
	var b := LowPoly.new(41)
	var e := 0.75
	var x0 := -e
	var x1 := Grid.WIDTH - 1 + e
	var z0 := -e
	var z1 := Grid.HEIGHT - 1 + e
	# north and south edges with gaps for the lanes at x=7 and the river
	_fence_run(b, Vector3(x0, 0, z0), Vector3(6.4, 0, z0))
	_fence_run(b, Vector3(7.6, 0, z0), Vector3(14.2, 0, z0))
	_fence_run(b, Vector3(15.8, 0, z0), Vector3(x1, 0, z0))
	_fence_run(b, Vector3(x0, 0, z1), Vector3(6.4, 0, z1))
	_fence_run(b, Vector3(7.6, 0, z1), Vector3(14.2, 0, z1))
	_fence_run(b, Vector3(15.8, 0, z1), Vector3(x1, 0, z1))
	# west and east edges with gaps for the road at y=8
	_fence_run(b, Vector3(x0, 0, z0), Vector3(x0, 0, 7.4))
	_fence_run(b, Vector3(x0, 0, 8.6), Vector3(x0, 0, z1))
	_fence_run(b, Vector3(x1, 0, z0), Vector3(x1, 0, 7.4))
	_fence_run(b, Vector3(x1, 0, 8.6), Vector3(x1, 0, z1))
	# gate posts with lanterns
	var glow := LowPoly.new(42)
	for p in [Vector3(x0, 0, 7.3), Vector3(x0, 0, 8.7), Vector3(x1, 0, 7.3), Vector3(x1, 0, 8.7), Vector3(6.3, 0, z0), Vector3(7.7, 0, z0)]:
		b.add(LowPoly.box(Vector3(0.18, 0.8, 0.18)), LowPoly.at(p + Vector3(0, 0.4, 0)), Palette.STONE, 0.02)
		glow.add(LowPoly.box(Vector3(0.12, 0.12, 0.12)), LowPoly.at(p + Vector3(0, 0.87, 0)), Palette.WINDOW_GLOW, 0, 0)
	Palette.mesh_instance(b.commit(), Palette.solid(), self).name = "Fence"
	Palette.mesh_instance(glow.commit(), Palette.glow(), self, false)


func _fence_run(b: LowPoly, from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	var steps := maxi(1, int(round(length / 1.6)))
	for i in steps:
		var a := from.lerp(to, float(i) / steps)
		var c := from.lerp(to, float(i + 1) / steps)
		a.y = maxf(height_at(a.x, a.z), 0.0)
		c.y = maxf(height_at(c.x, c.z), 0.0)
		Props.add_fence(b, a, c, 1.6)


# --- Beyond the playable grid --------------------------------------------------

func _build_beyond() -> void:
	bell = Props.build_bell_tower(self, Vector3(9.5, height_at(9.5, -4.0), -4.0)).get_node("Bell")
	var wheel := Props.build_watermill(self, Vector3(17.6, height_at(17.6, -3.2), -3.2))
	animated.append({"node": wheel, "axis": Vector3.BACK, "speed": -0.6})
	var sails := Props.build_windmill(self, Vector3(25.0, height_at(25.0, 2.0), 2.0), -70.0)
	animated.append({"node": sails, "axis": Vector3.BACK, "speed": 0.5})
	Props.build_cottage(self, Vector3(3.0, height_at(3.0, -3.8), -3.8), 0.0, Palette.ROOF_SLATE, 0, 13, 1.2)
	Props.build_cottage(self, Vector3(23.5, height_at(23.5, 12.0), 12.0), -90.0, Palette.ROOF_TEAL, 1, 14, 1.4)
	Props.build_cottage(self, Vector3(-3.6, height_at(-3.6, 4.0), 4.0), 90.0, Palette.ROOF_TERRACOTTA, 0, 15, 1.4)
	Props.build_cottage(self, Vector3(13.6, height_at(13.6, -4.4), -4.4), 0.0, Palette.ROOF_TEAL, 0, 16, 1.2)

	var b := LowPoly.new(71)
	var glow := LowPoly.new(72)
	Props.build_well(b, Vector3(6.0, 0.0, -2.4))
	Props.build_market_stall(b, Vector3(11.8, 0.0, -2.0), 180.0, Color("c2483d"))
	Props.build_market_stall(b, Vector3(5.2, 0.0, -5.2), 90.0, Color("2f7378"))
	for p in [Vector3(6.0, 0, -0.9), Vector3(8.6, 0, -0.9), Vector3(4.5, 0, -2.5), Vector3(14.4, 0, -2.5)]:
		Props.add_lamp(b, glow, p)
	for i in 4:
		Props.add_barrel(b, Vector3(12.9 + (i % 2) * 0.38, 0, -2.6 - (i / 2) * 0.38))
	# field fences and haystacks to the south
	Props.add_fence(b, Vector3(0.5, 0, 17.4), Vector3(6.4, 0, 17.4))
	Props.add_fence(b, Vector3(7.6, 0, 17.4), Vector3(13.5, 0, 17.4))
	for p in [Vector3(3.0, 0, 24.2), Vector3(10.5, 0, 24.5)]:
		b.add(LowPoly.cyl(0.45, 0.6, 0.8, 8), LowPoly.at(p + Vector3(0, 0.4, 0)), Palette.WHEAT, 0.03)
		b.add(LowPoly.cone(0.45, 0.4, 8), LowPoly.at(p + Vector3(0, 1.0, 0)), Palette.WHEAT.darkened(0.1), 0.02)
	Palette.mesh_instance(b.commit(), Palette.solid(), self).name = "Square"
	Palette.mesh_instance(glow.commit(), Palette.glow(), self, false)
	_scatter_trees()


func _reserved(x: float, z: float) -> bool:
	if x > -1.4 and x < 21.4 and z > -1.4 and z < 17.4:
		return true
	if is_path(x, z) or absf(x - Grid.RIVER_X) < 1.6:
		return true
	if Vector2(x, z).distance_to(POND) < 3.2:
		return true
	if z > 17.0 and z < 25.5 and x > -0.5 and x < 14.5:
		return true
	for c in [Vector2(9.5, -4), Vector2(17.6, -3.2), Vector2(25, 2), Vector2(3, -3.8), Vector2(23.5, 12), Vector2(-3.6, 4), Vector2(13.6, -4.4)]:
		if Vector2(x, z).distance_to(c) < 2.6:
			return true
	return false


func _scatter_trees() -> void:
	var trunk := LowPoly.new(81)
	var leaves := LowPoly.new(82)
	var rocks := LowPoly.new(83)
	var r := RandomNumberGenerator.new()
	r.seed = 84
	var placed := 0
	var tries := 0
	while placed < 260 and tries < 6000:
		tries += 1
		var x := r.randf_range(TERRAIN_MIN.x + 1, TERRAIN_MAX.x - 1)
		var z := r.randf_range(TERRAIN_MIN.y + 1, TERRAIN_MAX.y - 1)
		if _reserved(x, z):
			continue
		var dx := maxf(maxf(GRID_MIN.x - x, x - GRID_MAX.x), 0.0)
		var dz := maxf(maxf(GRID_MIN.y - z, z - GRID_MAX.y), 0.0)
		var d := sqrt(dx * dx + dz * dz)
		var density := clampf(0.25 + d * 0.12, 0.0, 1.0) * (0.55 + (noise.get_noise_2d(x * 0.8, z * 0.8) + 1.0) * 0.45)
		if r.randf() > density:
			continue
		var y := height_at(x, z)
		var s := r.randf_range(0.8, 1.35) * (1.0 + clampf(d * 0.03, 0.0, 0.5))
		if y > 1.4 or r.randf() < 0.35:
			Props.add_pine(trunk, leaves, Vector3(x, y - 0.05, z), s)
		else:
			Props.add_alder(trunk, leaves, Vector3(x, y - 0.05, z), s, r.randf() < 0.12)
		if r.randf() < 0.2:
			Props.add_boulder(rocks, Vector3(x + r.randf_range(-0.8, 0.8), y, z + r.randf_range(-0.8, 0.8)), r.randf_range(0.6, 1.4))
		placed += 1
	# a few hedges and bushes just outside the fence line
	for i in 40:
		var side := i % 4
		var t := r.randf()
		var p := Vector3()
		match side:
			0: p = Vector3(lerpf(-1.2, 21.2, t), 0, -1.35)
			1: p = Vector3(lerpf(-1.2, 21.2, t), 0, 17.35)
			2: p = Vector3(-1.35, 0, lerpf(-1.2, 17.2, t))
			3: p = Vector3(21.35, 0, lerpf(-1.2, 17.2, t))
		if is_path(p.x, p.z) or absf(p.x - Grid.RIVER_X) < 1.2 or absf(p.z - 8.0) < 1.0:
			continue
		p.y = height_at(p.x, p.z)
		Props.add_bush(leaves, p, r.randf_range(0.8, 1.3))
	Palette.mesh_instance(trunk.commit(), Palette.solid(), self).name = "Trunks"
	Palette.mesh_instance(leaves.commit(), Palette.foliage(), self).name = "Foliage"
	Palette.mesh_instance(rocks.commit(), Palette.solid(), self).name = "Boulders"


# --- Grass and flowers on walkable tiles ---------------------------------------

func _build_ground_detail() -> void:
	var b := LowPoly.new(91)
	var r := b.rng()
	var flower_cols := [Color("f5f0e1"), Color("f2c14e"), Color("e86a8a"), Color("b48ee0"), Color("7fc4e8")]
	for x in range(-4, Grid.WIDTH + 4):
		for y in range(-4, Grid.HEIGHT + 4):
			var t := Vector2i(x, y)
			if path_tiles.has(t) or Grid.is_terrain_blocked(t) or absi(x - Grid.RIVER_X) < 1:
				continue
			if Vector2(x, y).distance_to(POND) < 3.0 or (y > 17 and y < 24 and x >= 0 and x <= 14):
				continue
			for i in r.randi_range(2, 4):
				var p := Vector3(x + r.randf_range(-0.45, 0.45), 0, y + r.randf_range(-0.45, 0.45))
				p.y = height_at(p.x, p.z)
				Props.add_tuft(b, p, Palette.GRASS_B.lerp(Palette.LEAF_B, r.randf()).darkened(r.randf() * 0.15))
			if r.randf() < 0.22:
				var fp := Vector3(x + r.randf_range(-0.4, 0.4), 0, y + r.randf_range(-0.4, 0.4))
				fp.y = height_at(fp.x, fp.z)
				Props.add_flower(b, fp, flower_cols[r.randi() % flower_cols.size()])
	var mi := Palette.mesh_instance(b.commit(), Palette.foliage(), self, false)
	mi.name = "Grass"
