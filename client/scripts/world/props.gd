class_name Props
extends RefCounted
## Procedural low-poly building blocks for Bellwater: trees, cottages, the
## bell tower, mills, bridge, fences and small set dressing.



# --- Vegetation --------------------------------------------------------------

static func add_alder(trunk: LowPoly, leaves: LowPoly, pos: Vector3, s: float, autumn: bool = false) -> void:
	var r := leaves.rng()
	trunk.add(LowPoly.cyl(0.07 * s, 0.12 * s, 0.8 * s, 5), LowPoly.at(pos + Vector3(0, 0.4 * s, 0)), Palette.TRUNK, 0.01 * s)
	var greens := [Palette.LEAF_A, Palette.LEAF_B, Palette.LEAF_C]
	var blobs := [Vector3(0, 1.05, 0), Vector3(0.22, 0.88, 0.12), Vector3(-0.2, 0.92, -0.1), Vector3(0.02, 1.3, -0.04)]
	var radii := [0.46, 0.34, 0.36, 0.3]
	for i in blobs.size():
		var col: Color = greens[r.randi() % greens.size()]
		if autumn and r.randf() < 0.7:
			col = Palette.LEAF_AUTUMN.lerp(Color("c9a03c"), r.randf())
		leaves.add(LowPoly.ball(radii[i] * s, 6, 4), LowPoly.at(pos + blobs[i] * s, Vector3(0, r.randf() * 360.0, 0)), col, 0.06 * s, 0.06)


static func add_pine(trunk: LowPoly, leaves: LowPoly, pos: Vector3, s: float) -> void:
	var r := leaves.rng()
	trunk.add(LowPoly.cyl(0.06 * s, 0.1 * s, 0.5 * s, 5), LowPoly.at(pos + Vector3(0, 0.25 * s, 0)), Palette.TRUNK)
	var tiers := 3
	for i in tiers:
		var w := (0.62 - i * 0.15) * s
		var h := (0.75 - i * 0.1) * s
		var y := (0.45 + i * 0.42) * s + h * 0.5
		var col := Palette.PINE.lerp(Color("5a9455"), float(i) / tiers * 0.6)
		leaves.add(LowPoly.cone(w, h, 7), LowPoly.at(pos + Vector3(0, y, 0), Vector3(0, r.randf() * 60.0, 0)), col, 0.03 * s, 0.05)


static func add_bush(leaves: LowPoly, pos: Vector3, s: float) -> void:
	var r := leaves.rng()
	for i in 3:
		var off := Vector3(r.randf_range(-0.2, 0.2), 0.12, r.randf_range(-0.2, 0.2)) * s
		leaves.add(LowPoly.ball(r.randf_range(0.18, 0.26) * s, 6, 3), LowPoly.at(pos + off), Palette.LEAF_C.lerp(Palette.LEAF_B, r.randf()), 0.04 * s, 0.05)


static func add_boulder(b: LowPoly, pos: Vector3, s: float) -> void:
	var r := b.rng()
	b.add(LowPoly.ball(0.35 * s, 6, 3), LowPoly.at(pos + Vector3(0, 0.1 * s, 0), Vector3(r.randf() * 20, r.randf() * 360, 0), Vector3(1.2, 0.7, 1.0)), Palette.ROCK.lerp(Palette.ROCK_DARK, r.randf()), 0.08 * s, 0.06)


static func add_flower(b: LowPoly, pos: Vector3, color: Color) -> void:
	b.add(LowPoly.cyl(0.008, 0.008, 0.16, 3), LowPoly.at(pos + Vector3(0, 0.08, 0)), Color("4f8a3a"), 0.0, 0.0)
	b.add(LowPoly.ball(0.04, 5, 2), LowPoly.at(pos + Vector3(0, 0.17, 0)), color, 0.01, 0.05)


static func add_tuft(b: LowPoly, pos: Vector3, color: Color) -> void:
	var r := b.rng()
	for i in 3:
		var a := r.randf() * TAU
		var dir := Vector3(cos(a), 0, sin(a))
		var side := dir.cross(Vector3.UP) * 0.03
		var tip := pos + dir * 0.05 + Vector3(0, r.randf_range(0.12, 0.2), 0)
		b.tri(pos - side, pos + side, tip, color, dir)
		b.tri(pos + side, pos - side, tip, color, -dir)


# --- Fences, lamps, small props ---------------------------------------------

static func add_fence(b: LowPoly, from: Vector3, to: Vector3, step: float = 1.0) -> void:
	var length := from.distance_to(to)
	var dir := (to - from).normalized()
	var yaw := rad_to_deg(atan2(dir.x, dir.z))
	var posts := maxi(1, int(round(length / step)))
	for i in posts + 1:
		var p := from + dir * (length * float(i) / posts)
		b.add(LowPoly.box(Vector3(0.08, 0.5, 0.08)), LowPoly.at(p + Vector3(0, 0.25, 0), Vector3(0, yaw, 0)), Palette.WOOD, 0.01)
	for h in [0.2, 0.4]:
		var mid := (from + to) * 0.5 + Vector3(0, h, 0)
		b.add(LowPoly.box(Vector3(0.05, 0.06, length)), LowPoly.at(mid, Vector3(0, yaw, 0)), Palette.WOOD_LIGHT, 0.005)


static func add_lamp(b: LowPoly, glow: LowPoly, pos: Vector3) -> void:
	b.add(LowPoly.cyl(0.04, 0.05, 1.3, 5), LowPoly.at(pos + Vector3(0, 0.65, 0)), Color("4a4038"))
	b.add(LowPoly.box(Vector3(0.3, 0.05, 0.05)), LowPoly.at(pos + Vector3(0.12, 1.25, 0)), Color("4a4038"))
	glow.add(LowPoly.box(Vector3(0.14, 0.18, 0.14)), LowPoly.at(pos + Vector3(0.24, 1.1, 0)), Palette.WINDOW_GLOW, 0.0, 0.0)
	b.add(LowPoly.cone(0.13, 0.1, 4), LowPoly.at(pos + Vector3(0.24, 1.24, 0), Vector3(0, 45, 0)), Color("3a332c"))


static func add_barrel(b: LowPoly, pos: Vector3) -> void:
	b.add(LowPoly.cyl(0.17, 0.15, 0.42, 7), LowPoly.at(pos + Vector3(0, 0.21, 0)), Palette.WOOD, 0.01)
	for y in [0.08, 0.34]:
		b.add(LowPoly.cyl(0.175, 0.175, 0.03, 7), LowPoly.at(pos + Vector3(0, y, 0)), Color("4d4a46"))


static func add_crate(b: LowPoly, pos: Vector3, yaw: float = 0.0, s: float = 0.32) -> void:
	b.add(LowPoly.box(Vector3(s, s, s)), LowPoly.at(pos + Vector3(0, s * 0.5, 0), Vector3(0, yaw, 0)), Palette.WOOD_LIGHT, 0.01)


# --- Buildings ---------------------------------------------------------------

## A timber-framed Bellwater cottage on a 3x3 tile footprint, door facing +Z
## in local space. variant 1 adds the brass bell cupola that names the village.
static func build_cottage(parent: Node3D, pos: Vector3, yaw: float, roof: Color, variant: int, seed_value: int, plinth_depth: float = 0.6) -> Node3D:
	var root := Node3D.new()
	root.name = "Cottage"
	root.position = pos
	root.rotation_degrees.y = yaw
	parent.add_child(root)
	var b := LowPoly.new(seed_value)
	var g := LowPoly.new(seed_value + 1)
	var wall_top := 1.55
	# plinth, walls
	b.add(LowPoly.box(Vector3(2.85, 0.3 + plinth_depth, 2.85)), LowPoly.at(Vector3(0, 0.15 - plinth_depth * 0.5, 0)), Palette.STONE, 0.03)
	b.add(LowPoly.box(Vector3(2.5, wall_top - 0.3, 2.3)), LowPoly.at(Vector3(0, 0.3 + (wall_top - 0.3) * 0.5, 0)), Palette.WALL if variant == 0 else Palette.WALL_WARM, 0.0, 0.0)
	# timber frame
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			b.add(LowPoly.box(Vector3(0.13, wall_top - 0.3, 0.13)), LowPoly.at(Vector3(1.22 * sx, 0.3 + (wall_top - 0.3) * 0.5, 1.12 * sz)), Palette.TIMBER)
	for sz in [-1, 1]:
		b.add(LowPoly.box(Vector3(2.6, 0.1, 0.08)), LowPoly.at(Vector3(0, 0.95, 1.17 * sz)), Palette.TIMBER)
		b.add(LowPoly.box(Vector3(2.6, 0.12, 0.08)), LowPoly.at(Vector3(0, wall_top - 0.04, 1.17 * sz)), Palette.TIMBER)
	for sx in [-1, 1]:
		b.add(LowPoly.box(Vector3(0.08, 0.1, 2.35)), LowPoly.at(Vector3(1.27 * sx, 0.95, 0)), Palette.TIMBER)
		b.add(LowPoly.box(Vector3(0.07, 0.62, 0.07)), LowPoly.at(Vector3(1.0 * sx, 1.25, 1.18), Vector3(0, 0, 38 * sx)), Palette.TIMBER)
	# gable infill and roof slabs (ridge runs along X)
	b.add(LowPoly.prism(Vector3(2.3, 1.15, 2.42)), LowPoly.at(Vector3(0, wall_top + 0.575, 0), Vector3(0, 90, 0)), Palette.WALL if variant == 0 else Palette.WALL_WARM, 0.0, 0.0)
	var half_span := 1.5
	var rise := 1.25
	var angle := rad_to_deg(atan2(rise, half_span))
	var slope := sqrt(half_span * half_span + rise * rise) + 0.3
	for side in [1, -1]:
		b.add(LowPoly.box(Vector3(3.15, 0.12, slope)), LowPoly.at(Vector3(0, wall_top + rise * 0.5 - 0.02, side * half_span * 0.5), Vector3(angle * side, 0, 0)), roof, 0.015, 0.05)
	b.add(LowPoly.box(Vector3(3.2, 0.14, 0.2)), LowPoly.at(Vector3(0, wall_top + rise + 0.03, 0), Vector3(45, 0, 0)), roof.darkened(0.25))
	# chimney
	b.add(LowPoly.box(Vector3(0.38, 1.3, 0.38)), LowPoly.at(Vector3(0.75, wall_top + 0.9, -0.45)), Palette.STONE_DARK, 0.02)
	b.add(LowPoly.box(Vector3(0.46, 0.08, 0.46)), LowPoly.at(Vector3(0.75, wall_top + 1.56, -0.45)), Palette.STONE)
	# door with arched lintel, step and lantern
	b.add(LowPoly.box(Vector3(0.6, 0.95, 0.08)), LowPoly.at(Vector3(0, 0.3 + 0.475, 1.17)), Palette.WOOD)
	b.add(LowPoly.cyl(0.3, 0.3, 0.08, 8), LowPoly.at(Vector3(0, 1.25, 1.17), Vector3(90, 0, 0)), Palette.TIMBER)
	b.add(LowPoly.box(Vector3(0.8, 0.12, 0.35)), LowPoly.at(Vector3(0, 0.06, 1.55)), Palette.STONE)
	g.add(LowPoly.box(Vector3(0.12, 0.16, 0.12)), LowPoly.at(Vector3(0.48, 1.18, 1.28)), Palette.WINDOW_GLOW, 0.0, 0.0)
	# round windows with cross frames and flower boxes
	for sx in [-1, 1]:
		g.add(LowPoly.cyl(0.22, 0.22, 0.05, 8), LowPoly.at(Vector3(0.78 * sx, 1.0, 1.17), Vector3(90, 0, 0)), Palette.WINDOW_GLOW, 0.0, 0.0)
		b.add(LowPoly.box(Vector3(0.46, 0.04, 0.03)), LowPoly.at(Vector3(0.78 * sx, 1.0, 1.2)), Palette.TIMBER)
		b.add(LowPoly.box(Vector3(0.04, 0.46, 0.03)), LowPoly.at(Vector3(0.78 * sx, 1.0, 1.2)), Palette.TIMBER)
		b.add(LowPoly.box(Vector3(0.5, 0.12, 0.14)), LowPoly.at(Vector3(0.78 * sx, 0.72, 1.25)), Palette.WOOD)
		var flower_cols := [Color("e86a6a"), Color("f2c14e"), Color("c77dd9"), Color("f4f1e8")]
		for k in 4:
			b.add(LowPoly.ball(0.055, 5, 2), LowPoly.at(Vector3(0.78 * sx - 0.18 + k * 0.12, 0.8, 1.27)), flower_cols[(k + seed_value) % 4], 0.01)
		g.add(LowPoly.box(Vector3(0.05, 0.36, 0.36)), LowPoly.at(Vector3(1.26 * sx, 1.05, 0)), Palette.WINDOW_GLOW, 0.0, 0.0)
	if variant == 1:
		_add_cupola(b, Vector3(-0.6, wall_top + rise - 0.05, 0))
	else:
		add_barrel(b, Vector3(-1.05, 0.0, 1.55))
		add_crate(b, Vector3(1.1, 0.0, 1.6), 20)
	Palette.mesh_instance(b.commit(), Palette.solid(), root)
	Palette.mesh_instance(g.commit(), Palette.glow(), root, false)
	_add_smoke(root, Vector3(0.75, wall_top + 1.65, -0.45))
	return root


static func _add_cupola(b: LowPoly, base: Vector3) -> void:
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			b.add(LowPoly.box(Vector3(0.06, 0.42, 0.06)), LowPoly.at(base + Vector3(0.2 * sx, 0.21, 0.2 * sz)), Palette.WALL)
	b.add(LowPoly.box(Vector3(0.52, 0.06, 0.52)), LowPoly.at(base + Vector3(0, 0.44, 0)), Palette.TIMBER)
	b.add(LowPoly.cone(0.42, 0.42, 4), LowPoly.at(base + Vector3(0, 0.67, 0), Vector3(0, 45, 0)), Palette.ROOF_TEAL)
	b.add(LowPoly.cyl(0.05, 0.14, 0.2, 7), LowPoly.at(base + Vector3(0, 0.3, 0)), Palette.BRASS)
	b.add(LowPoly.ball(0.05, 5, 3), LowPoly.at(base + Vector3(0, 0.92, 0)), Palette.BRASS)


static func _add_smoke(parent: Node3D, pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.position = pos
	p.amount = 10
	p.lifetime = 4.0
	p.preprocess = 4.0
	p.direction = Vector3(0.25, 1, 0)
	p.spread = 12.0
	p.gravity = Vector3(0.12, 0.25, 0)
	p.initial_velocity_min = 0.15
	p.initial_velocity_max = 0.3
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(1, 1.6))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.92, 0.9, 0.86, 0.55))
	ramp.set_color(1, Color(0.85, 0.85, 0.85, 0.0))
	p.color_ramp = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2(0.28, 0.28)
	quad.material = Palette.smoke()
	p.mesh = quad
	parent.add_child(p)


## Landmark north of the village: stone bell tower with a teal spire.
static func build_bell_tower(parent: Node3D, pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "BellTower"
	root.position = pos
	parent.add_child(root)
	var b := LowPoly.new(91)
	b.add(LowPoly.box(Vector3(2.0, 0.6, 2.0)), LowPoly.at(Vector3(0, -0.1, 0)), Palette.STONE_DARK, 0.03)
	b.add(LowPoly.cyl(0.75, 0.95, 3.4, 4), LowPoly.at(Vector3(0, 1.9, 0), Vector3(0, 45, 0)), Palette.STONE, 0.04, 0.05)
	for i in 4:
		var y := 0.6 + i * 0.85
		b.add(LowPoly.box(Vector3(1.42 - i * 0.07, 0.07, 1.42 - i * 0.07)), LowPoly.at(Vector3(0, y, 0)), Palette.STONE_DARK)
	b.add(LowPoly.box(Vector3(0.45, 0.8, 0.1)), LowPoly.at(Vector3(0, 0.6, 0.67)), Palette.WOOD)
	b.add(LowPoly.box(Vector3(1.3, 0.12, 1.3)), LowPoly.at(Vector3(0, 3.62, 0)), Palette.TIMBER)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			b.add(LowPoly.box(Vector3(0.16, 1.0, 0.16)), LowPoly.at(Vector3(0.55 * sx, 4.15, 0.55 * sz)), Palette.WALL)
	b.add(LowPoly.box(Vector3(1.45, 0.12, 1.45)), LowPoly.at(Vector3(0, 4.7, 0)), Palette.TIMBER)
	b.add(LowPoly.cone(1.12, 2.0, 4), LowPoly.at(Vector3(0, 5.75, 0), Vector3(0, 45, 0)), Palette.ROOF_TEAL, 0.0, 0.03)
	b.add(LowPoly.cyl(0.02, 0.02, 0.5, 4), LowPoly.at(Vector3(0, 6.95, 0)), Palette.BRASS)
	b.add(LowPoly.ball(0.08, 6, 3), LowPoly.at(Vector3(0, 7.2, 0)), Palette.BRASS)
	Palette.mesh_instance(b.commit(), Palette.solid(), root)
	# swinging bell
	var bell_pivot := Node3D.new()
	bell_pivot.name = "Bell"
	bell_pivot.position = Vector3(0, 4.55, 0)
	root.add_child(bell_pivot)
	var bb := LowPoly.new(92)
	bb.add(LowPoly.cyl(0.14, 0.38, 0.55, 8), LowPoly.at(Vector3(0, -0.32, 0)), Palette.BRASS, 0.0, 0.02)
	bb.add(LowPoly.cyl(0.4, 0.4, 0.06, 8), LowPoly.at(Vector3(0, -0.6, 0)), Palette.BRASS.darkened(0.15))
	bb.add(LowPoly.ball(0.08, 5, 3), LowPoly.at(Vector3(0, -0.66, 0)), Palette.STONE_DARK)
	Palette.mesh_instance(bb.commit(), Palette.solid(), bell_pivot)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 4.2, 0)
	light.light_color = Palette.WINDOW_GLOW
	light.light_energy = 0.6
	light.omni_range = 3.5
	root.add_child(light)
	return root


## Watermill on the east bank; returns the wheel pivot for animation.
static func build_watermill(parent: Node3D, pos: Vector3) -> Node3D:
	var root := build_cottage(parent, pos, -90.0, Palette.ROOF_SLATE, 0, 77, 1.0)
	root.name = "Watermill"
	var wheel := Node3D.new()
	wheel.name = "Wheel"
	wheel.position = Vector3(-0.1, 0.5, 1.62)
	root.add_child(wheel)
	var b := LowPoly.new(78)
	for i in 8:
		var a := i * 45.0
		b.add(LowPoly.box(Vector3(0.08, 1.5, 0.08)), LowPoly.at(Vector3.ZERO, Vector3(0, 0, a)), Palette.WOOD)
		var paddle_pos := Vector3(cos(deg_to_rad(a)), sin(deg_to_rad(a)), 0) * 0.78
		b.add(LowPoly.box(Vector3(0.3, 0.06, 0.4)), LowPoly.at(paddle_pos, Vector3(0, 0, a)), Palette.WOOD_LIGHT)
	b.add(LowPoly.cyl(0.8, 0.8, 0.08, 12), LowPoly.at(Vector3(0, 0, 0.18), Vector3(90, 0, 0)), Palette.TIMBER)
	b.add(LowPoly.cyl(0.8, 0.8, 0.08, 12), LowPoly.at(Vector3(0, 0, -0.18), Vector3(90, 0, 0)), Palette.TIMBER)
	b.add(LowPoly.cyl(0.1, 0.1, 0.6, 6), LowPoly.at(Vector3.ZERO, Vector3(90, 0, 0)), Palette.STONE_DARK)
	Palette.mesh_instance(b.commit(), Palette.solid(), wheel)
	return wheel


## Stone windmill on the eastern hill; returns the sail pivot.
static func build_windmill(parent: Node3D, pos: Vector3, face_yaw: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Windmill"
	root.position = pos
	root.rotation_degrees.y = face_yaw
	parent.add_child(root)
	var b := LowPoly.new(55)
	b.add(LowPoly.cyl(0.95, 1.3, 1.2, 8), LowPoly.at(Vector3(0, -0.2, 0)), Palette.STONE_DARK, 0.03)
	b.add(LowPoly.cyl(0.8, 1.15, 3.2, 8), LowPoly.at(Vector3(0, 2.0, 0)), Palette.WALL, 0.02, 0.03)
	b.add(LowPoly.cone(1.05, 1.3, 8), LowPoly.at(Vector3(0, 4.25, 0)), Palette.ROOF_TERRACOTTA, 0.02, 0.04)
	b.add(LowPoly.box(Vector3(0.55, 0.9, 0.1)), LowPoly.at(Vector3(0, 0.75, 1.1)), Palette.WOOD)
	b.add(LowPoly.cyl(0.18, 0.18, 0.5, 6), LowPoly.at(Vector3(0, 3.7, 0.95), Vector3(90, 0, 0)), Palette.TIMBER)
	Palette.mesh_instance(b.commit(), Palette.solid(), root)
	var g := LowPoly.new(56)
	g.add(LowPoly.cyl(0.18, 0.18, 0.04, 8), LowPoly.at(Vector3(0, 2.4, 0.98), Vector3(90, 0, 0)), Palette.WINDOW_GLOW, 0, 0)
	Palette.mesh_instance(g.commit(), Palette.glow(), root, false)
	var sails := Node3D.new()
	sails.name = "Sails"
	sails.position = Vector3(0, 3.7, 1.25)
	root.add_child(sails)
	var s := LowPoly.new(57)
	for i in 4:
		var a := i * 90.0
		var dir := Vector3(cos(deg_to_rad(a)), sin(deg_to_rad(a)), 0)
		s.add(LowPoly.box(Vector3(0.08, 2.4, 0.06)), LowPoly.at(dir * 1.2, Vector3(0, 0, a - 90)), Palette.TIMBER)
		s.add(LowPoly.box(Vector3(0.5, 1.8, 0.03)), LowPoly.at(dir * 1.4 + dir.cross(Vector3.BACK) * 0.28, Vector3(0, 0, a - 90)), Color("efe6d2"), 0.0, 0.03)
	s.add(LowPoly.ball(0.16, 6, 3), LowPoly.at(Vector3.ZERO), Palette.BRASS)
	Palette.mesh_instance(s.commit(), Palette.solid(), sails)
	return sails


## Arched timber footbridge over the river at the bridge tile.
static func build_bridge(parent: Node3D, center: Vector3) -> void:
	var b := LowPoly.new(33)
	var planks := 7
	var span := 1.9
	for i in planks:
		var t := (i + 0.5) / planks
		var x := -span * 0.5 + t * span
		var y := 0.05 + sin(t * PI) * 0.16
		var slope := cos(t * PI) * 0.16 * PI / span
		b.add(LowPoly.box(Vector3(span / planks + 0.02, 0.07, 1.0)), LowPoly.at(center + Vector3(x, y, 0), Vector3(0, 0, rad_to_deg(atan(slope)))), Palette.WOOD_LIGHT if i % 2 == 0 else Palette.WOOD, 0.006, 0.05)
	for sz in [-1, 1]:
		for i in 4:
			var t := float(i) / 3.0
			var x := -span * 0.5 + 0.1 + t * (span - 0.2)
			var y := 0.05 + sin((x / span + 0.5) * PI) * 0.16
			b.add(LowPoly.box(Vector3(0.07, 0.45, 0.07)), LowPoly.at(center + Vector3(x, y + 0.22, 0.47 * sz)), Palette.TIMBER)
		for i in 3:
			var x0 := -span * 0.5 + 0.1 + i * (span - 0.2) / 3.0
			var x1 := x0 + (span - 0.2) / 3.0
			var y0 := 0.05 + sin((x0 / span + 0.5) * PI) * 0.16 + 0.42
			var y1 := 0.05 + sin((x1 / span + 0.5) * PI) * 0.16 + 0.42
			var mid := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, 0.47 * sz)
			b.add(LowPoly.box(Vector3(x1 - x0 + 0.06, 0.06, 0.06)), LowPoly.at(center + mid, Vector3(0, 0, rad_to_deg(atan2(y1 - y0, x1 - x0)))), Palette.WOOD_LIGHT)
	for sx in [-1, 1]:
		b.add(LowPoly.box(Vector3(0.35, 0.5, 1.15)), LowPoly.at(center + Vector3(sx * 1.0, -0.2, 0)), Palette.STONE, 0.03)
	Palette.mesh_instance(b.commit(), Palette.solid(), parent)


static func build_market_stall(b: LowPoly, pos: Vector3, yaw: float, stripe: Color) -> void:
	var basis := Basis.from_euler(Vector3(0, deg_to_rad(yaw), 0))
	var xf := func(local: Vector3) -> Vector3: return pos + basis * local
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			b.add(LowPoly.box(Vector3(0.07, 1.3, 0.07)), LowPoly.at(xf.call(Vector3(0.7 * sx, 0.65, 0.4 * sz)), Vector3(0, yaw, 0)), Palette.WOOD)
	b.add(LowPoly.box(Vector3(1.5, 0.08, 0.9)), LowPoly.at(xf.call(Vector3(0, 0.62, 0)), Vector3(0, yaw, 0)), Palette.WOOD_LIGHT)
	for i in 5:
		var col := stripe if i % 2 == 0 else Color("f3ead6")
		b.add(LowPoly.box(Vector3(0.32, 0.05, 1.1)), LowPoly.at(xf.call(Vector3(-0.64 + i * 0.32, 1.38, 0)), Vector3(-12, yaw, 0)), col, 0.0, 0.0)
	var goods := [Color("d9534f"), Color("f0ad4e"), Color("8bc34a"), Color("e8d5a3")]
	for i in 6:
		b.add(LowPoly.ball(0.07, 5, 3), LowPoly.at(xf.call(Vector3(-0.5 + i * 0.2, 0.71, 0.1 * ((i % 2) * 2 - 1)))), goods[i % 4], 0.01)


static func build_well(b: LowPoly, pos: Vector3) -> void:
	b.add(LowPoly.cyl(0.45, 0.5, 0.5, 8), LowPoly.at(pos + Vector3(0, 0.25, 0)), Palette.STONE, 0.025)
	b.add(LowPoly.cyl(0.36, 0.36, 0.06, 8), LowPoly.at(pos + Vector3(0, 0.46, 0)), Color("3f6f86"))
	for sx in [-1, 1]:
		b.add(LowPoly.box(Vector3(0.07, 1.0, 0.07)), LowPoly.at(pos + Vector3(0.42 * sx, 0.9, 0)), Palette.WOOD)
	b.add(LowPoly.prism(Vector3(1.1, 0.4, 0.8)), LowPoly.at(pos + Vector3(0, 1.55, 0)), Palette.ROOF_TERRACOTTA, 0.01)
	b.add(LowPoly.cyl(0.05, 0.05, 0.84, 5), LowPoly.at(pos + Vector3(0, 1.2, 0), Vector3(0, 0, 90)), Palette.TIMBER)
