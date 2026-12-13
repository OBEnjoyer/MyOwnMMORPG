class_name Buildings
extends RefCounted
## Realistic-scale Bellwater architecture built from the shared PBR library:
## masonry plinths, lime plaster between oak framing, slate roofs, glazed
## windows with painted shutters, and the bridge, fences, well, stalls, lamps
## and landmarks around the green. Sizes are in metres for 1.82 m villagers.
## Every builder batches its parts into one draw per material.

const PLINTH := 0.45
const FRAME := 0.14


# --- Shared materials ---------------------------------------------------------

static func _m() -> Dictionary:
	return {
		"masonry": Pbr.material("masonry", Color(0.93, 0.91, 0.87)),
		"timber": Pbr.material("timber", Color(0.52, 0.43, 0.36)),
		"oak": Pbr.material("timber", Color(0.72, 0.62, 0.52)),
		"bark": Pbr.material("bark"),
		"glass": Pbr.plain(Color(0.06, 0.08, 0.09), 0.05),
		"lit_glass": Pbr.plain(Color(1.0, 0.72, 0.38), 0.3, 0.0, 1.4),
		"iron": Pbr.plain(Color(0.11, 0.1, 0.095), 0.5, 0.85),
		"brass": Pbr.plain(Color(0.86, 0.66, 0.36), 0.32, 1.0),
		"soil": Pbr.material("earth", Color(0.6, 0.55, 0.5)),
		"leather": Pbr.material("leather"),
	}


# --- Cottage ------------------------------------------------------------------

## A timber-framed house, door facing local +Z, ridge along local X.
## Options: w, d (wall footprint), storeys (1 or 2), plaster, roof, shutter,
## chimney (bool), cupola (bool), lit (bool, warm windows), name.
static func cottage(parent: Node3D, pos: Vector3, yaw: float, o: Dictionary = {}) -> Node3D:
	var w: float = o.get("w", 2.9)
	var d: float = o.get("d", 2.9)
	var storeys: int = o.get("storeys", 1)
	var root := Node3D.new()
	root.name = o.get("name", "Cottage")
	root.position = pos
	root.rotation_degrees.y = yaw
	parent.add_child(root)
	var mats := _m()
	mats["plaster"] = Pbr.material("plaster", o.get("plaster", Color("efe7d6")))
	mats["slate"] = Pbr.material("slate", o.get("roof", Color(0.9, 0.92, 0.96)))
	# painted boards: the plaster set gives a brushed, matte paint surface
	mats["paint"] = Pbr.material("plaster", o.get("shutter", Color("5d7f78")), 2.0)
	var b := Pbr.Batch.new()
	var lit: bool = o.get("lit", false)
	# Plinth sinks into the ground so slopes never show a gap.
	b.box(Vector3(w + 0.16, PLINTH + 0.35, d + 0.16), Vector3(0, (PLINTH - 0.35) * 0.5, 0), mats.masonry)
	var y0 := PLINTH
	var top := y0
	var level_d := d
	for s in storeys:
		var h := 2.35 if s == 0 else 2.2
		var jetty := 0.0 if s == 0 else 0.22
		level_d = d + jetty * 2.0
		if s > 0:
			# joist ends carry the jettied upper floor
			var n := int(w / 0.42)
			for i in n + 1:
				var x := -w * 0.5 + 0.1 + (w - 0.2) * i / n
				for sz in [-1, 1]:
					b.box(Vector3(0.1, 0.12, jetty + 0.12), Vector3(x, y0 - 0.06, sz * (d * 0.5 + jetty * 0.5)), mats.timber)
		b.box(Vector3(w, h, level_d), Vector3(0, y0 + h * 0.5, 0), mats.plaster)
		_frame_level(b, mats, w, level_d, y0, h, s == 0, lit)
		y0 += h
		top = y0
	_roof(b, mats, w, level_d, top, o.get("pitch", 47.0))
	if o.get("chimney", true):
		var rise := level_d * 0.5 * tan(deg_to_rad(o.get("pitch", 47.0)))
		var cx := w * 0.28
		var cz := -level_d * 0.22
		var ch_top := top + rise + 0.75
		b.box(Vector3(0.62, ch_top - PLINTH, 0.62), Vector3(cx, PLINTH + (ch_top - PLINTH) * 0.5, cz), mats.masonry)
		b.box(Vector3(0.74, 0.1, 0.74), Vector3(cx, ch_top + 0.05, cz), mats.masonry)
		for i in 2:
			b.cylinder(0.09, 0.08, 0.32, Vector3(cx - 0.13 + i * 0.26, ch_top + 0.26, cz), Pbr.material("earth", Color(0.75, 0.48, 0.38)), Vector3.ZERO, 10)
		_smoke(root, Vector3(cx, ch_top + 0.5, cz))
	if o.get("cupola", false):
		_cupola(b, mats, Vector3(-w * 0.25, top + level_d * 0.5 * tan(deg_to_rad(o.get("pitch", 47.0))) - 0.05, 0))
	# Flush threshold slab (never a step onto walkable tiles) and yard clutter.
	b.box(Vector3(1.2, 0.1, 0.36), Vector3(0, 0.0, d * 0.5 + 0.2), mats.masonry)
	if o.get("clutter", true):
		barrel(b, mats, Vector3(-w * 0.5 + 0.15, 0, d * 0.5 + 0.45))
		crate(b, mats, Vector3(w * 0.5 - 0.1, 0, d * 0.5 + 0.4), 14.0)
		woodpile(b, mats, Vector3(-w * 0.5 - 0.3, 0, -d * 0.1), 90.0)
	b.commit(root, root.name)
	return root


## Framing, openings and details for one storey. Faces are walked in local
## 2D (u along the face, v up) and mapped onto each wall.
static func _frame_level(b: Pbr.Batch, mats: Dictionary, w: float, d: float, y0: float, h: float, ground: bool, lit: bool) -> void:
	var faces := [
		{"o": Vector3(0, 0, d * 0.5), "u": Vector3.RIGHT, "n": Vector3.BACK, "len": w, "front": true},
		{"o": Vector3(0, 0, -d * 0.5), "u": Vector3.LEFT, "n": Vector3.FORWARD, "len": w, "front": false},
		{"o": Vector3(w * 0.5, 0, 0), "u": Vector3.FORWARD, "n": Vector3.RIGHT, "len": d, "front": false},
		{"o": Vector3(-w * 0.5, 0, 0), "u": Vector3.BACK, "n": Vector3.LEFT, "len": d, "front": false},
	]
	for f: Dictionary in faces:
		var half: float = f.len * 0.5
		var at := func(u: float, v: float, out: float) -> Vector3:
			return (f.o as Vector3) + (f.u as Vector3) * u + Vector3.UP * (y0 + v) + (f.n as Vector3) * out
		var openings := []
		if f.front and ground:
			openings.append({"u": 0.0, "w": 0.9, "b": 0.0, "h": 1.95, "door": true})
			if f.len > 2.4:
				for s in [-1, 1]:
					openings.append({"u": s * f.len * 0.33, "w": 0.5, "b": 0.9, "h": 0.72, "door": false})
		elif f.front or f.len > 2.6:
			for s in ([-1, 1] if f.len > 3.4 else [0]):
				openings.append({"u": s * f.len * 0.27, "w": 0.62, "b": 0.85, "h": 0.8, "door": false})
		else:
			openings.append({"u": 0.0, "w": 0.55, "b": 0.95, "h": 0.7, "door": false})
		# corner posts, sill, mid rail and wall plate
		for s in [-1, 1]:
			b.box(Vector3(FRAME, h, FRAME), at.call(s * (half - FRAME * 0.5), h * 0.5, 0.02), mats.timber)
		b.beam(at.call(-half, 0.08, 0.03), at.call(half, 0.08, 0.03), 0.12, mats.timber, 0.1)
		b.beam(at.call(-half, h - 0.07, 0.03), at.call(half, h - 0.07, 0.03), 0.13, mats.timber, 0.1)
		b.beam(at.call(-half, h * 0.47, 0.03), at.call(half, h * 0.47, 0.03), 0.1, mats.timber, 0.08)
		# corner braces in the lower panels
		for s in [-1, 1]:
			var clear := true
			for op: Dictionary in openings:
				if absf(op.u - s * (half - 0.45)) < op.w * 0.5 + 0.35:
					clear = false
			if clear:
				b.beam(at.call(s * (half - 0.12), 0.14, 0.03), at.call(s * (half - 0.72), h * 0.45, 0.03), 0.09, mats.timber, 0.07, f.u)
		for op: Dictionary in openings:
			_opening(b, mats, at, op, h, lit, f.u)


static func _opening(b: Pbr.Batch, mats: Dictionary, at: Callable, op: Dictionary, h: float, lit: bool, ax: Vector3) -> void:
	var u: float = op.u
	var hw: float = op.w * 0.5
	var bot: float = op.b
	var top: float = op.b + op.h
	# jambs and head
	for s in [-1, 1]:
		b.beam(at.call(u + s * (hw + 0.05), maxf(bot - 0.06, 0.0), 0.035), at.call(u + s * (hw + 0.05), top + 0.06, 0.035), 0.1, mats.timber, 0.08, ax)
	b.beam(at.call(u - hw - 0.1, top + 0.06, 0.04), at.call(u + hw + 0.1, top + 0.06, 0.04), 0.13, mats.timber, 0.1)
	if op.door:
		# boarded oak door with strap hinges and a ring pull
		b.beam(at.call(u, 0.02, 0.02), at.call(u, top, 0.02), op.w, mats.oak, 0.06, ax)
		for i in 4:
			var x: float = u - hw + op.w * (i + 0.5) / 4.0
			b.beam(at.call(x, 0.03, 0.05), at.call(x, top - 0.02, 0.05), 0.012, mats.timber, 0.012, ax)
		for y in [0.35, 1.55]:
			b.beam(at.call(u - hw + 0.05, y, 0.06), at.call(u + hw * 0.4, y, 0.06), 0.05, mats.iron, 0.015)
		b.cylinder(0.035, 0.035, 0.02, at.call(u + hw - 0.14, 1.0, 0.07), mats.brass, Vector3(90, 0, 0), 10)
		return
	# glazing behind a mullion cross; lit windows glow softly
	b.beam(at.call(u, bot, 0.012), at.call(u, top, 0.012), op.w, mats.lit_glass if lit else mats.glass, 0.01, ax)
	b.beam(at.call(u, bot, 0.035), at.call(u, top, 0.035), 0.04, mats.timber, 0.03, ax)
	b.beam(at.call(u - hw, (bot + top) * 0.5, 0.035), at.call(u + hw, (bot + top) * 0.5, 0.035), 0.04, mats.timber, 0.03)
	# sill and open painted shutters
	b.beam(at.call(u - hw - 0.12, bot - 0.05, 0.07), at.call(u + hw + 0.12, bot - 0.05, 0.07), 0.07, mats.oak, 0.14)
	for s in [-1, 1]:
		var cx: float = u + s * (hw + 0.08 + hw * 0.5)
		b.beam(at.call(cx, bot, 0.05), at.call(cx, top, 0.05), hw, mats.paint, 0.035, ax)
		b.beam(at.call(cx - hw * 0.35, bot + 0.05, 0.075), at.call(cx + hw * 0.35, bot + 0.05, 0.075), 0.03, mats.paint, 0.02)
	# flower box under ground-floor windows
	if bot < 1.2:
		b.beam(at.call(u - hw, bot - 0.2, 0.16), at.call(u + hw, bot - 0.2, 0.16), 0.16, mats.timber, 0.18)
		var cols := [Color("c8433a"), Color("e8c34f"), Color("f1ece2"), Color("b06ac2")]
		for i in 5:
			var x: float = u - hw + 0.08 + (op.w - 0.16) * i / 4.0
			b.cylinder(0.05, 0.05, 0.05, at.call(x, bot - 0.06, 0.16), Pbr.plain(cols[(i + int(absf(u) * 10.0)) % 4], 0.6), Vector3.ZERO, 8)
			b.cylinder(0.035, 0.035, 0.08, at.call(x + 0.05, bot - 0.09, 0.2), Pbr.plain(Color("3f5f2c"), 0.7), Vector3.ZERO, 6)


static func _roof(b: Pbr.Batch, mats: Dictionary, w: float, d: float, eave: float, pitch_deg: float) -> void:
	var pitch := deg_to_rad(pitch_deg)
	var hd := d * 0.5
	var ov := 0.38
	var gable_ov := 0.28
	var rise := hd * tan(pitch)
	var run := hd + ov
	var length := run / cos(pitch) + 0.06
	var thick := 0.12
	for s in [-1, 1]:
		var mid := Vector3(0, eave + rise - run * tan(pitch) * 0.5 + thick * 0.5 / cos(pitch), s * run * 0.5)
		b.box(Vector3(w + gable_ov * 2.0, thick, length), mid, mats.slate, Vector3(rad_to_deg(pitch) * s, 0, 0))
		# rafter tails under the eave
		var n := int(w / 0.5)
		for i in n + 1:
			var x := -w * 0.5 + w * i / n
			b.beam(Vector3(x, eave - 0.02, s * (hd - 0.05)), Vector3(x, eave - ov * tan(pitch) + 0.02, s * (hd + ov - 0.04)), 0.07, mats.timber, 0.11)
		# bargeboards on both gables
		for gx in [-1, 1]:
			b.beam(Vector3(gx * (w * 0.5 + gable_ov), eave - ov * tan(pitch) + 0.02, s * (hd + ov)), Vector3(gx * (w * 0.5 + gable_ov), eave + rise + 0.06, 0), 0.06, mats.timber, 0.24)
	# ridge cap
	b.box(Vector3(w + gable_ov * 2.0 + 0.04, 0.16, 0.16), Vector3(0, eave + rise + 0.07, 0), mats.slate, Vector3(45, 0, 0))
	# plastered gables with king post and collar
	for gx in [-1, 1]:
		var prism := PrismMesh.new()
		prism.size = Vector3(d, rise, 0.18)
		b.add(prism, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(gx * (w * 0.5 - 0.09), eave + rise * 0.5, 0)), mats.plaster)
		b.beam(Vector3(gx * (w * 0.5 + 0.0), eave, 0), Vector3(gx * (w * 0.5 + 0.0), eave + rise - 0.05, 0), 0.12, mats.timber, 0.12)
		b.beam(Vector3(gx * (w * 0.5 + 0.0), eave + rise * 0.45, -hd * 0.55), Vector3(gx * (w * 0.5 + 0.0), eave + rise * 0.45, hd * 0.55), 0.1, mats.timber, 0.12)


static func _cupola(b: Pbr.Batch, mats: Dictionary, base: Vector3) -> void:
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			b.box(Vector3(0.1, 0.75, 0.1), base + Vector3(0.32 * sx, 0.37, 0.32 * sz), mats.oak)
	b.box(Vector3(0.86, 0.1, 0.86), base + Vector3(0, 0.78, 0), mats.timber)
	b.cylinder(0.0, 0.7, 0.75, base + Vector3(0, 1.2, 0), mats.slate, Vector3(0, 45, 0), 4)
	b.cylinder(0.09, 0.22, 0.34, base + Vector3(0, 0.5, 0), mats.brass, Vector3.ZERO, 16)
	b.cylinder(0.015, 0.015, 0.35, base + Vector3(0, 1.72, 0), mats.brass, Vector3.ZERO, 6)


static func _smoke(parent: Node3D, pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.name = "Smoke"
	p.position = pos
	p.amount = 14
	p.lifetime = 6.0
	p.preprocess = 6.0
	p.direction = Vector3(0.2, 1, 0.05)
	p.spread = 10.0
	p.gravity = Vector3(0.18, 0.12, 0.05)
	p.initial_velocity_min = 0.25
	p.initial_velocity_max = 0.45
	p.angular_velocity_min = -20.0
	p.angular_velocity_max = 20.0
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.3
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.35))
	curve.add_point(Vector2(1, 2.4))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.85, 0.84, 0.82, 0.0))
	ramp.add_point(0.12, Color(0.8, 0.79, 0.77, 0.32))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.82, 0.82, 0.82, 0.0))
	p.color_ramp = ramp
	var puff := GradientTexture2D.new()
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(0.5, 0.0)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	puff.gradient = g
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = puff
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.roughness = 1.0
	var quad := QuadMesh.new()
	quad.size = Vector2(0.55, 0.55)
	quad.material = m
	p.mesh = quad
	parent.add_child(p)


# --- Small props -------------------------------------------------------------

static func barrel(b: Pbr.Batch, mats: Dictionary, pos: Vector3) -> void:
	b.cylinder(0.25, 0.25, 0.72, pos + Vector3(0, 0.36, 0), mats.oak, Vector3.ZERO, 18)
	b.cylinder(0.28, 0.28, 0.22, pos + Vector3(0, 0.36, 0), mats.oak, Vector3.ZERO, 18)
	for y in [0.08, 0.3, 0.42, 0.64]:
		b.cylinder(0.27 if y in [0.3, 0.42] else 0.255, 0.27 if y in [0.3, 0.42] else 0.255, 0.035, pos + Vector3(0, y, 0), mats.iron, Vector3.ZERO, 18)


static func crate(b: Pbr.Batch, mats: Dictionary, pos: Vector3, yaw: float = 0.0, s: float = 0.5) -> void:
	var rot := Vector3(0, yaw, 0)
	b.box(Vector3(s, s, s), pos + Vector3(0, s * 0.5, 0), mats.oak, rot)
	var basis := Basis.from_euler(rot * (PI / 180.0))
	for sy in [0.06, s - 0.06]:
		for side in [Vector3(0, 0, s * 0.5 + 0.01), Vector3(0, 0, -s * 0.5 - 0.01)]:
			b.box(Vector3(s + 0.02, 0.07, 0.02), pos + basis * (side + Vector3(0, sy, 0)), mats.timber, rot)


static func woodpile(b: Pbr.Batch, mats: Dictionary, pos: Vector3, yaw: float) -> void:
	var basis := Basis(Vector3.UP, deg_to_rad(yaw))
	var r := RandomNumberGenerator.new()
	r.seed = int(pos.x * 31.0 + pos.z * 7.0)
	for row in 4:
		for i in 6 - row:
			var p := Vector3(-0.5 + i * 0.19 + row * 0.095, 0.09 + row * 0.16, 0)
			b.cylinder(0.085, 0.085, 0.62 + r.randf_range(-0.06, 0.06), pos + basis * p, mats.bark, Vector3(90, yaw + r.randf_range(-4, 4), 0), 9)


static func lamp_post(b: Pbr.Batch, mats: Dictionary, pos: Vector3, yaw: float = 0.0) -> void:
	var basis := Basis(Vector3.UP, deg_to_rad(yaw))
	b.cylinder(0.06, 0.045, 2.5, pos + Vector3(0, 1.25, 0), mats.iron, Vector3.ZERO, 10)
	b.cylinder(0.12, 0.12, 0.2, pos + Vector3(0, 0.1, 0), mats.masonry, Vector3.ZERO, 10)
	b.beam(pos + Vector3(0, 2.35, 0), pos + basis * Vector3(0.45, 2.35, 0), 0.035, mats.iron)
	var lantern := pos + basis * Vector3(0.45, 2.12, 0)
	b.box(Vector3(0.2, 0.28, 0.2), lantern, mats.lit_glass)
	b.cylinder(0.0, 0.17, 0.12, lantern + Vector3(0, 0.2, 0), mats.iron, Vector3(0, 45, 0), 4)
	b.box(Vector3(0.22, 0.03, 0.22), lantern - Vector3(0, 0.15, 0), mats.iron)


## Split-rail fence between two ground points, posts every ~2 m.
static func fence(b: Pbr.Batch, mats: Dictionary, from: Vector3, to: Vector3, ground: Callable = Callable()) -> void:
	var length := from.distance_to(to)
	var n := maxi(1, int(round(length / 2.0)))
	var r := RandomNumberGenerator.new()
	r.seed = int(from.x * 13.0 + from.z * 17.0 + to.x)
	var pts: Array[Vector3] = []
	for i in n + 1:
		var p := from.lerp(to, float(i) / n)
		if ground.is_valid():
			p.y = maxf(ground.call(p.x, p.z), 0.0)
		pts.append(p)
		b.cylinder(0.065, 0.055, 1.15, p + Vector3(0, 0.5, 0), mats.bark, Vector3(r.randf_range(-3, 3), r.randf() * 360.0, r.randf_range(-3, 3)), 8)
	for i in n:
		for hgt in [0.42, 0.85]:
			var sag := r.randf_range(-0.03, 0.03)
			b.beam(pts[i] + Vector3(0, hgt + sag, 0), pts[i + 1] + Vector3(0, hgt - sag, 0), 0.07, mats.oak, 0.05)


# --- Bridge -------------------------------------------------------------------

## Oak footbridge over the river with masonry abutments. The deck crown sits
## at the bridge tile's walking height (Grid.tile_to_world).
static func bridge(parent: Node3D, center: Vector3, node_name := "Bridge") -> void:
	var mats := _m()
	var deck := Pbr.material("timber", Color(0.78, 0.7, 0.6))
	var b := Pbr.Batch.new()
	var span := 2.9
	var crown := Grid.tile_to_world(Grid.BRIDGE).y
	var deck_y := func(x: float) -> float:
		return crown - 0.03 - 0.12 * pow(x / (span * 0.5), 2.0)
	for sx in [-1, 1]:
		# abutments stay flush with the ground and inside the bridge tile rows
		b.box(Vector3(0.9, 1.1, 1.5), center + Vector3(sx * 1.55, -0.56, 0), mats.masonry)
		b.box(Vector3(1.0, 0.1, 1.56), center + Vector3(sx * 1.55, -0.02, 0), mats.masonry)
	var planks := 13
	for i in planks:
		var x := -span * 0.5 + (i + 0.5) * span / planks
		var slope := -0.24 * x / pow(span * 0.5, 2.0)
		b.box(Vector3(span / planks - 0.015, 0.06, 1.4), center + Vector3(x, deck_y.call(x), 0), deck, Vector3(0, 0, rad_to_deg(atan(slope))))
	for sz in [-1, 1]:
		var steps := 10
		for i in steps:
			var x0 := -span * 0.5 + span * i / steps
			var x1 := -span * 0.5 + span * (i + 1) / steps
			b.beam(center + Vector3(x0, deck_y.call(x0) - 0.13, sz * 0.5), center + Vector3(x1, deck_y.call(x1) - 0.13, sz * 0.5), 0.12, mats.timber, 0.2)
			b.beam(center + Vector3(x0, deck_y.call(x0) + 0.92, sz * 0.66), center + Vector3(x1, deck_y.call(x1) + 0.92, sz * 0.66), 0.08, mats.oak, 0.1)
			b.beam(center + Vector3(x0, deck_y.call(x0) + 0.5, sz * 0.66), center + Vector3(x1, deck_y.call(x1) + 0.5, sz * 0.66), 0.05, mats.oak, 0.06)
		for i in 5:
			var x := -span * 0.5 + 0.08 + (span - 0.16) * i / 4.0
			b.box(Vector3(0.1, 1.0, 0.1), center + Vector3(x, deck_y.call(x) + 0.47, sz * 0.66), mats.timber)
	b.commit(parent, node_name)


# --- Village square -------------------------------------------------------------

static func well(b: Pbr.Batch, mats: Dictionary, pos: Vector3) -> void:
	b.cylinder(0.72, 0.78, 0.75, pos + Vector3(0, 0.3, 0), mats.masonry, Vector3.ZERO, 24)
	b.cylinder(0.56, 0.56, 0.02, pos + Vector3(0, 0.55, 0), Pbr.plain(Color(0.03, 0.05, 0.05), 0.05), Vector3.ZERO, 24)
	b.cylinder(0.76, 0.76, 0.08, pos + Vector3(0, 0.7, 0), mats.masonry, Vector3.ZERO, 24)
	for sx in [-1, 1]:
		b.box(Vector3(0.12, 1.8, 0.12), pos + Vector3(sx * 0.66, 1.25, 0), mats.timber)
	b.cylinder(0.07, 0.07, 1.25, pos + Vector3(0, 1.55, 0), mats.oak, Vector3(0, 0, 90), 12)
	b.cylinder(0.14, 0.12, 0.2, pos + Vector3(0.2, 1.1, 0), mats.oak, Vector3.ZERO, 12)
	var slate := Pbr.material("slate")
	for s in [-1, 1]:
		b.box(Vector3(1.7, 0.06, 0.75), pos + Vector3(0, 2.3, s * 0.3), slate, Vector3(s * 38.0, 0, 0))


static func market_stall(b: Pbr.Batch, mats: Dictionary, pos: Vector3, yaw: float, stripe: Color) -> void:
	var basis := Basis(Vector3.UP, deg_to_rad(yaw))
	var at := func(local: Vector3) -> Vector3: return pos + basis * local
	var rot := Vector3(0, yaw, 0)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			b.box(Vector3(0.1, 2.3 if sz < 0 else 2.0, 0.1), at.call(Vector3(sx * 0.95, 1.15 if sz < 0 else 1.0, sz * 0.55)), mats.timber, rot)
	b.box(Vector3(2.1, 0.08, 1.0), at.call(Vector3(0, 0.85, 0.05)), mats.oak, rot)
	b.box(Vector3(2.0, 0.7, 0.04), at.call(Vector3(0, 0.45, 0.55)), mats.oak, rot)
	var plain_linen := Pbr.material("linen", Color("efe6d2"))
	var coloured := Pbr.material("linen", stripe)
	for i in 6:
		var x := -1.0 + (i + 0.5) * 2.1 / 6.0
		b.box(Vector3(2.1 / 6.0 + 0.005, 0.025, 1.45), at.call(Vector3(x, 2.15, 0.05)), coloured if i % 2 == 0 else plain_linen, Vector3(-12, yaw, 0))
	var goods := [Color("b8322c"), Color("e0a23a"), Color("7d9a3c"), Color("d9c690")]
	for i in 12:
		var p := Vector3(-0.8 + (i % 6) * 0.32, 0.95, -0.15 + (i / 6) * 0.3)
		b.cylinder(0.06, 0.06, 0.09, at.call(p), Pbr.plain(goods[i % 4], 0.55), Vector3.ZERO, 10)
	crate(b, mats, at.call(Vector3(1.25, 0, 0.3)), yaw + 8.0, 0.42)
	crate(b, mats, at.call(Vector3(-1.3, 0, 0.1)), yaw - 12.0, 0.46)


# --- Landmarks ---------------------------------------------------------------

## Stone bell tower with an open belfry and slate spire. Returns the root;
## its child "Bell" swings.
static func bell_tower(parent: Node3D, pos: Vector3) -> Node3D:
	var mats := _m()
	var root := Node3D.new()
	root.name = "BellTower"
	root.position = pos
	parent.add_child(root)
	var b := Pbr.Batch.new()
	var slate := Pbr.material("slate")
	b.box(Vector3(3.1, 0.9, 3.1), Vector3(0, 0.1, 0), mats.masonry)
	b.box(Vector3(2.6, 6.2, 2.6), Vector3(0, 3.6, 0), mats.masonry)
	for y in [2.2, 4.4, 6.7]:
		b.box(Vector3(2.78, 0.16, 2.78), Vector3(0, y, 0), mats.masonry)
	b.box(Vector3(1.0, 2.0, 0.1), Vector3(0, 1.45, 1.32), mats.oak)
	b.box(Vector3(1.2, 0.14, 0.18), Vector3(0, 2.5, 1.33), mats.timber)
	# belfry: four oak posts with arched openings implied by heavy lintels
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			b.box(Vector3(0.42, 2.0, 0.42), Vector3(sx * 1.08, 7.75, sz * 1.08), mats.masonry)
	for s in [-1, 1]:
		b.box(Vector3(2.6, 0.3, 0.42), Vector3(0, 8.9, s * 1.08), mats.masonry)
		b.box(Vector3(0.42, 0.3, 2.6), Vector3(s * 1.08, 8.9, 0), mats.masonry)
		b.box(Vector3(2.2, 0.9, 0.12), Vector3(0, 7.15, s * 1.12), mats.masonry)
		b.box(Vector3(0.12, 0.9, 2.2), Vector3(s * 1.12, 7.15, 0), mats.masonry)
	b.box(Vector3(2.9, 0.16, 2.9), Vector3(0, 9.1, 0), mats.timber)
	b.cylinder(2.15, 0.0, 3.6, Vector3(0, 10.98, 0), slate, Vector3(0, 45, 0), 4)   # broad over the belfry, rising to the finial
	b.cylinder(0.03, 0.03, 0.9, Vector3(0, 13.1, 0), mats.brass, Vector3.ZERO, 8)
	b.cylinder(0.11, 0.11, 0.05, Vector3(0, 12.95, 0), mats.brass, Vector3.ZERO, 12)
	b.beam(Vector3(-1.0, 8.5, 0), Vector3(1.0, 8.5, 0), 0.16, mats.timber)
	b.commit(root, "BellTower")
	var pivot := Node3D.new()
	pivot.name = "Bell"
	pivot.position = Vector3(0, 8.4, 0)
	root.add_child(pivot)
	var bb := Pbr.Batch.new()
	bb.cylinder(0.5, 0.2, 0.75, Vector3(0, -0.45, 0), mats.brass, Vector3.ZERO, 28)
	bb.cylinder(0.53, 0.53, 0.08, Vector3(0, -0.84, 0), mats.brass, Vector3.ZERO, 28)
	bb.cylinder(0.21, 0.21, 0.12, Vector3(0, -0.05, 0), mats.brass, Vector3.ZERO, 16)
	bb.cylinder(0.025, 0.025, 0.6, Vector3(0, -0.6, 0), mats.iron, Vector3.ZERO, 6)
	bb.cylinder(0.07, 0.07, 0.1, Vector3(0, -0.92, 0), mats.iron, Vector3.ZERO, 10)
	bb.commit(pivot, "Bell")
	return root


## DEV-035 Larkcross belfry: a 2.6 m ashlar shaft with pale quoins on a
## 3 m footing, an arched oak door on local +Z, a clock on each face, a
## louvred bell stage and an octagonal slate spire with a lark weathervane.
## Returns the root; its "Bell" child swings and set_clock() turns the hands.
const BELFRY_TOP := 13.5   # vane tip above the footing
const BELFRY_HALF := 1.3   # half the shaft width

static func town_belfry(parent: Node3D, pos: Vector3, yaw: float) -> Node3D:
	var mats := _m()
	var root := Node3D.new()
	root.name = "TownBelfry"
	root.position = pos
	root.rotation_degrees.y = yaw
	parent.add_child(root)
	var b := Pbr.Batch.new()
	var ashlar := Pbr.material("masonry", Color(0.8, 0.76, 0.68))
	var quoin := Pbr.material("masonry", Color(0.99, 0.97, 0.92))
	var slate := Pbr.material("slate", Color(0.62, 0.66, 0.72))
	var dial_paint := Pbr.plain(Color(0.9, 0.86, 0.74), 0.55)
	var h := BELFRY_HALF
	b.box(Vector3(2.98, 0.8, 2.98), Vector3(0, 0.0, 0), mats.masonry)
	b.box(Vector3(2.6, 6.5, 2.6), Vector3(0, 3.65, 0), ashlar)
	for y in [2.4, 4.9, 6.85]:
		b.box(Vector3(2.74, 0.14, 2.74), Vector3(0, y, 0), quoin)
	# quoins: long and short blocks alternating up each corner
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			for k in 12:
				var long: bool = (k % 2 == 0) == (sx * sz > 0)
				var size := Vector3(0.5 if long else 0.32, 0.46, 0.32 if long else 0.5)
				b.box(size, Vector3(sx * (h - size.x * 0.5 + 0.03), 0.66 + k * 0.52, sz * (h - size.z * 0.5 + 0.03)), quoin)
	# round-headed oak door in a stone arch with a keystone
	b.box(Vector3(1.0, 2.1, 0.24), Vector3(0, 1.45, h + 0.01), mats.oak)
	b.cylinder(0.5, 0.5, 0.24, Vector3(0, 2.5, h + 0.01), mats.oak, Vector3(90, 0, 0), 16)
	b.cylinder(0.72, 0.72, 0.16, Vector3(0, 2.5, h + 0.03), quoin, Vector3(90, 0, 0), 16)
	for s in [-1, 1]:
		b.box(Vector3(0.22, 2.1, 0.16), Vector3(s * 0.61, 1.45, h + 0.03), quoin)
	b.box(Vector3(0.24, 0.34, 0.2), Vector3(0, 3.18, h + 0.05), quoin)
	b.box(Vector3(0.06, 0.06, 0.06), Vector3(0.3, 1.45, h + 0.15), mats.iron)
	for f in 4:
		var n := Vector3(sin(f * PI * 0.5), 0, cos(f * PI * 0.5)).round()
		var u := Vector3(n.z, 0, -n.x)
		var frame := Basis(u, Vector3.UP, n)   # x along the face, z out of it
		# a slit window with sill and head
		var slit := n * h + Vector3(0, 4.1, 0)
		_face_box(b, mats.glass, frame, Vector3(0.2, 0.8, 0.05), slit)
		for s in [-1, 1]:
			_face_box(b, quoin, frame, Vector3(0.42, 0.08, 0.1), slit + Vector3(0, s * 0.46, 0))
		# clock dial with twelve marks, set in a quoin ring
		var dial := n * (h + 0.02) + Vector3(0, 5.85, 0)
		var disc := frame * Basis(Vector3.RIGHT, PI * 0.5)   # cylinder axis out of the face
		b.add(_disc_mesh(0.62, 0.06), Transform3D(disc, dial), quoin)
		b.add(_disc_mesh(0.52, 0.07), Transform3D(disc, dial + n * 0.01), dial_paint)
		for m in 12:
			var a := m * TAU / 12.0
			var mark := BoxMesh.new()
			mark.size = Vector3(0.04, 0.1 if m % 3 == 0 else 0.06, 0.02)
			b.add(mark, Transform3D(frame * Basis(Vector3.BACK, -a), dial + frame * Vector3(sin(a) * 0.44, cos(a) * 0.44, 0.05)), mats.iron)
		var pivot := Node3D.new()
		pivot.name = "Clock%d" % f
		pivot.basis = frame
		pivot.position = dial + n * 0.06
		root.add_child(pivot)
		for hand in 2:
			var arm := Node3D.new()
			arm.name = "Hour" if hand == 0 else "Minute"
			pivot.add_child(arm)
			var hb := Pbr.Batch.new()
			var length := 0.28 if hand == 0 else 0.42
			hb.box(Vector3(0.05 if hand == 0 else 0.032, length, 0.016), Vector3(0, length * 0.5 - 0.05, hand * 0.014), mats.iron)
			hb.commit(arm, arm.name, false)
		# louvred bell opening between the corner piers, slats shedding outward
		for k in 4:
			_face_box(b, mats.timber, frame, Vector3(1.5, 0.05, 0.26), n * (h - 0.16) + Vector3(0, 7.45 + k * 0.36, 0), 30.0)
		_face_box(b, quoin, frame, Vector3(1.7, 0.22, 0.3), n * (h - 0.1) + Vector3(0, 8.95, 0))
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			b.box(Vector3(0.5, 2.2, 0.5), Vector3(sx * 1.05, 8.0, sz * 1.05), ashlar)
	b.box(Vector3(3.0, 0.22, 3.0), Vector3(0, 9.2, 0), quoin)
	b.cylinder(1.62, 0.04, 3.5, Vector3(0, 9.31 + 1.75, 0), slate, Vector3(0, 22.5, 0), 8)
	b.cylinder(0.035, 0.03, 0.62, Vector3(0, 13.05, 0), mats.brass, Vector3.ZERO, 8)
	b.cylinder(0.09, 0.09, 0.12, Vector3(0, 12.95, 0), mats.brass, Vector3.ZERO, 12)
	# the lark: body, tail fan and swept wings, a flat brass silhouette
	b.box(Vector3(0.36, 0.08, 0.025), Vector3(0.02, 13.3, 0), mats.brass)
	b.box(Vector3(0.12, 0.1, 0.02), Vector3(-0.2, 13.32, 0), mats.brass, Vector3(0, 0, 18))
	b.box(Vector3(0.14, 0.05, 0.02), Vector3(0.24, 13.33, 0), mats.brass, Vector3(0, 0, -12))
	b.box(Vector3(0.2, 0.025, 0.18), Vector3(0.04, 13.35, 0), mats.brass, Vector3(0, 0, -8))
	b.commit(root, "TownBelfry")
	var bell := Node3D.new()
	bell.name = "Bell"
	bell.position = Vector3(0, 8.75, 0)
	root.add_child(bell)
	var bb := Pbr.Batch.new()
	bb.cylinder(0.42, 0.17, 0.62, Vector3(0, -0.4, 0), mats.brass, Vector3.ZERO, 28)
	bb.cylinder(0.45, 0.45, 0.07, Vector3(0, -0.73, 0), mats.brass, Vector3.ZERO, 28)
	bb.cylinder(0.18, 0.18, 0.1, Vector3(0, -0.05, 0), mats.brass, Vector3.ZERO, 16)
	bb.beam(Vector3(-0.95, 0.06, 0), Vector3(0.95, 0.06, 0), 0.14, mats.timber)
	bb.commit(bell, "Bell")
	return root


## Turns every clock on a belfry to a time of day in minutes (0..1440).
static func set_clock(belfry: Node3D, minute: float) -> void:
	for f in 4:
		var pivot := belfry.get_node_or_null("Clock%d" % f)
		if pivot == null:
			continue
		(pivot.get_node("Hour") as Node3D).rotation.z = -TAU * fmod(minute, 720.0) / 720.0
		(pivot.get_node("Minute") as Node3D).rotation.z = -TAU * fmod(minute, 60.0) / 60.0


## A box laid out on a wall: size along the face, up and out of it, tilted
## about the face axis so its outer edge drops by tilt_deg.
static func _face_box(b: Pbr.Batch, mat: Material, frame: Basis, size: Vector3, pos: Vector3, tilt_deg := 0.0) -> void:
	var m := BoxMesh.new()
	m.size = size
	b.add(m, Transform3D(frame * Basis(Vector3.RIGHT, deg_to_rad(tilt_deg)), pos), mat)


## A flat disc along local Y (a short cylinder), for dials.
static func _disc_mesh(radius: float, thickness: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = thickness
	m.radial_segments = 28
	m.rings = 1
	return m


## Watermill: a two-storey house whose wheel turns at its back (local -Z),
## so the door faces away from the water.
## Returns the wheel pivot.
static func watermill(parent: Node3D, pos: Vector3, yaw: float) -> Node3D:
	var root := cottage(parent, pos, yaw, {"name": "Watermill", "w": 4.2, "d": 3.2, "storeys": 2, "plaster": Color("e8dcc4"), "roof": Color(0.82, 0.86, 0.9), "shutter": Color("6f5a3e"), "clutter": false})
	var mats := _m()
	var wheel := Node3D.new()
	wheel.name = "Wheel"
	wheel.position = Vector3(0.4, 1.0, -(1.6 + 0.45))
	root.add_child(wheel)
	var b := Pbr.Batch.new()
	var radius := 1.25
	var seg := 20
	for side in [-0.22, 0.22]:
		for i in seg:
			var a0 := TAU * i / seg
			var a1 := TAU * (i + 1) / seg
			b.beam(Vector3(cos(a0) * radius, sin(a0) * radius, side), Vector3(cos(a1) * radius, sin(a1) * radius, side), 0.09, mats.timber, 0.07)
	for i in 8:
		var a := TAU * i / 8.0
		for side in [-0.22, 0.22]:
			b.beam(Vector3.ZERO + Vector3(0, 0, side), Vector3(cos(a) * radius, sin(a) * radius, side), 0.07, mats.timber, 0.05)
	for i in seg:
		var a := TAU * (i + 0.5) / seg
		b.box(Vector3(0.36, 0.04, 0.5), Vector3(cos(a), sin(a), 0) * (radius + 0.02), mats.oak, Vector3(0, 0, rad_to_deg(a) + 90.0))
	b.cylinder(0.12, 0.12, 0.8, Vector3.ZERO, mats.iron, Vector3(90, 0, 0), 12)
	b.commit(wheel, "Wheel")
	var frame := Pbr.Batch.new()
	frame.box(Vector3(0.3, 1.0, 0.3), Vector3(0.4, 0.35, -(1.6 + 0.85)), mats.masonry)
	frame.commit(root, "WheelPier")
	return wheel


## Tower windmill with linen sails; returns the sail pivot.
static func windmill(parent: Node3D, pos: Vector3, face_yaw: float) -> Node3D:
	var mats := _m()
	var root := Node3D.new()
	root.name = "Windmill"
	root.position = pos
	root.rotation_degrees.y = face_yaw
	parent.add_child(root)
	var b := Pbr.Batch.new()
	b.cylinder(2.0, 2.2, 1.0, Vector3(0, 0.0, 0), mats.masonry, Vector3.ZERO, 32)
	b.cylinder(1.45, 1.95, 6.4, Vector3(0, 3.6, 0), Pbr.material("plaster", Color("ece3cf")), Vector3.ZERO, 32)
	for y in [2.0, 4.2]:
		b.cylinder(1.86 - y * 0.08, 1.86 - y * 0.08, 0.14, Vector3(0, y, 0), mats.timber, Vector3.ZERO, 32)
	b.cylinder(0.0, 1.8, 1.9, Vector3(0, 7.75, 0), Pbr.material("slate"), Vector3.ZERO, 32)
	b.box(Vector3(0.95, 1.95, 0.12), Vector3(0, 1.4, 2.0), mats.oak)
	for y in [3.4, 5.2]:
		b.box(Vector3(0.5, 0.62, 0.1), Vector3(0, y, 1.82 - y * 0.06), mats.glass)
	b.cylinder(0.2, 0.2, 1.1, Vector3(0, 7.2, 1.4), mats.timber, Vector3(90, 0, 0), 12)
	b.commit(root, "Windmill")
	var sails := Node3D.new()
	sails.name = "Sails"
	sails.position = Vector3(0, 7.2, 2.0)
	root.add_child(sails)
	var s := Pbr.Batch.new()
	var cloth := Pbr.material("linen", Color("efe4cc"))
	for i in 4:
		var a := TAU * i / 4.0
		var dir := Vector3(cos(a), sin(a), 0)
		var side := dir.cross(Vector3.BACK)
		s.beam(Vector3.ZERO, dir * 4.6, 0.14, mats.timber, 0.1)
		for k in 6:
			var r0 := 1.0 + k * 0.6
			s.beam(dir * r0, dir * r0 + side * 0.85, 0.05, mats.timber, 0.04)
		s.beam(dir * 1.0 + side * 0.85, dir * 4.4 + side * 0.85, 0.05, mats.timber, 0.04)
		var mid := dir * 2.7 + side * 0.44 + Vector3(0, 0, 0.04)
		s.box(Vector3(0.8, 3.4, 0.02), mid, cloth, Vector3(0, 0, rad_to_deg(a) - 90.0))
	s.cylinder(0.26, 0.26, 0.3, Vector3.ZERO, mats.iron, Vector3(90, 0, 0), 14)
	s.commit(sails, "Sails")
	return sails
