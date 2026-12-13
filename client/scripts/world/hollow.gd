class_name Hollow
extends Node3D
## DEV-031 Bellglass Hollow: the cave under the eastern hills of Lowmere.
## WorldBuilder carves the floor flat and raises the hill around it; this
## node adds what a height field cannot: the rock wall down x = 33 with its
## dark arched mouth, a curtain of bellglass strands that draws up for
## characters the server lets through, a rock roof with a shadow-only twin
## (hidden while the local villager is inside, so the camera sees in and the
## floor stays in shade), ten pillars, glowing bellglass and dark pools.
## Only the wall and pillar tiles are solid (obstacles feed the manifest).

const ROOF_MIN := Vector2(32.25, 18.0)
const ROOF_MAX := Vector2(43.25, 28.0)
const ROOF_STEP := 0.5
const GLASS := Color("bfe6ff")
const GLOW := Color("8fcfff")
## Inside the hollow once past the mouth (the villager's x in world metres).
const INSIDE_X := 33.45

var roof: MeshInstance3D
var roof_shadow: MeshInstance3D
var veil: Node3D
var strands: Array[Node3D] = []
var lights: Array[OmniLight3D] = []
var pillars: Array[Node3D] = []
const PILLAR_HALF := 0.45   # the ground square a pillar and its crystals stand in
const PILLAR_TOP := 4.3
var glints: Array[MeshInstance3D] = []
var _open := false
var _swing := 0.0
var _time := 0.0
var _glint_material: StandardMaterial3D
var _inside := false
var _cut := 0.0   # 0 = roof drawn, 1 = cut away for the camera
const CUT_SECONDS := 0.35


## Builds every part. obstacles receives (x, z, radius) for each solid tile.
func build(obstacles: Array[Vector3], noise: FastNoiseLite, occlusion: Occlusion = null) -> void:
	name = "BellglassHollow"
	var b := Pbr.Batch.new()
	var r := RandomNumberGenerator.new()
	r.seed = 3133
	var wall := Pbr.material("rock", Color(0.5, 0.5, 0.52))
	var dark := Pbr.material("rock", Color(0.3, 0.31, 0.34))
	var glass := Pbr.plain(GLASS, 0.08, 0.0, 2.2)
	var rocks: Array[ArrayMesh] = []
	for i in 4:
		rocks.append(rock_mesh(3140 + i))
	for t: Vector2i in Grid.permanent_solids():
		if Grid.is_hollow_rock(t):
			obstacles.append(Vector3(t.x, t.y, 0.45))
	_build_wall(b, r, rocks, wall)
	_build_mouth(b, r, dark)
	for p: Vector2i in Grid.HOLLOW_PILLARS:
		var node := _pillar(r, wall, glass, Vector3(p.x, 0, p.y))
		pillars.append(node)
		if occlusion != null:   # fades like a cottage when it stands between the camera and the villager
			occlusion.add(node, Rect2(p.x - PILLAR_HALF, p.y - PILLAR_HALF, PILLAR_HALF * 2.0, PILLAR_HALF * 2.0), PILLAR_TOP)
			occlusion.entries[-1]["column"] = true
	_build_glass(b, r, glass)
	b.commit(self, "Hollow")
	_build_roof(noise)
	_build_veil(r, glass)
	_build_pools(r)
	_build_lights()
	set_gate_open(false)


## A rough rock of about one metre, as a closed displaced sphere with
## tangents for the library's normal maps.
static func rock_mesh(seed_value: int) -> ArrayMesh:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.frequency = 1.4
	n.fractal_octaves = 3
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 9
	var segs := 14
	for j in rings + 1:
		var phi := (float(j) / rings - 0.5) * PI
		for i in segs + 1:
			var th := TAU * i / segs
			var d := Vector3(cos(phi) * cos(th), sin(phi), cos(phi) * sin(th))
			var k := 1.0 + 0.28 * n.get_noise_3dv(d * 1.2)   # i = segs repeats i = 0, so the seam closes
			st.set_uv(Vector2(float(i) / segs * 2.0, float(j) / rings))
			st.add_vertex(d * 0.5 * k)
	for j in rings:
		for i in segs:
			var a := j * (segs + 1) + i
			var c := a + segs + 1
			for idx in [a, a + 1, c, a + 1, c + 1, c]:
				st.add_index(idx)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


## Rock masses on every wall tile: each column a stack of three boulders,
## kept inside x 32.5..33.5 and rising into the roof.
func _build_wall(b: Pbr.Batch, r: RandomNumberGenerator, rocks: Array[ArrayMesh], mat: Material) -> void:
	var x := float(Grid.HOLLOW.position.x)
	for y in range(Grid.HOLLOW.position.y, Grid.HOLLOW.end.y):
		var t := Vector2i(int(x), y)
		if not Grid.is_hollow_rock(t):
			continue
		var lift := 0.0
		for k in 3:
			var size := Vector3(r.randf_range(0.82, 0.95), r.randf_range(1.6, 2.0), r.randf_range(0.95, 1.15))
			if Grid.is_hollow_rock(t + Vector2i(0, 1)) == false and Grid.in_bounds(t + Vector2i(0, 1)):
				size.z = 0.9   # beside the mouth: keep the opening clear
			if Grid.is_hollow_rock(t + Vector2i(0, -1)) == false and Grid.in_bounds(t + Vector2i(0, -1)):
				size.z = 0.9
			var c := Vector3(x + r.randf_range(-0.03, 0.03), lift + size.y * 0.42, y + r.randf_range(-0.04, 0.04))
			var frame := Basis(Vector3.UP, r.randf_range(-0.12, 0.12) + (PI if r.randf() < 0.5 else 0.0))
			b.add(rocks[r.randi() % rocks.size()], Transform3D(frame.scaled_local(size), c), mat)
			lift += size.y * 0.78


## The mouth at Grid.HOLLOW_GATE: a dark slate threshold flush with the
## floor and an arch of dark voussoirs under the roof's edge.
func _build_mouth(b: Pbr.Batch, r: RandomNumberGenerator, dark: Material) -> void:
	var g := Vector3(Grid.HOLLOW_GATE.x, 0, Grid.HOLLOW_GATE.y)
	b.box(Vector3(1.0, 0.03, 0.96), g + Vector3(0, 0.005, 0), Pbr.plain(Color("23272c"), 0.6))
	var stone := SphereMesh.new()
	stone.radius = 1.0
	stone.height = 2.0
	stone.radial_segments = 10
	stone.rings = 5
	var count := 9
	for i in count:
		var a := PI * float(i) / (count - 1)   # 0 = south jamb, PI = north jamb
		var c := g + Vector3(-0.38, 3.2 + sin(a) * 0.9, cos(a) * 0.62)
		var out := Vector3(0, sin(a), cos(a))
		var frame := Basis(Vector3.RIGHT, out, Vector3.RIGHT.cross(out)).orthonormalized()
		var radii := Vector3(0.34, r.randf_range(0.22, 0.28), 0.16)
		b.add(stone, Transform3D(frame.scaled_local(radii), c), dark)
	b.box(Vector3(0.5, 0.18, 1.7), g + Vector3(-0.32, 4.2, 0), dark)   # lintel under the roof edge


## One pillar as its own node, so it can fade for the camera: a single
## weathered column, flared at the foot, narrowing to a waist and spreading
## again into the roof, with bellglass growing from one flank.
func _pillar(r: RandomNumberGenerator, mat: Material, glass: Material, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = "Pillar%d_%d" % [roundi(at.x), roundi(at.z)]
	add_child(node)
	var b := Pbr.Batch.new()
	b.add(column_mesh(3170 + r.randi() % 997, PILLAR_TOP), Transform3D(Basis(Vector3.UP, r.randf() * TAU), at), mat)
	var side := Vector3.FORWARD.rotated(Vector3.UP, r.randf() * TAU)
	var y := r.randf_range(0.7, 2.2)
	_cluster(b, r, glass, at + side * (column_radius(y / PILLAR_TOP) - 0.04) + Vector3(0, y, 0), 0.55)
	b.commit(node, "Pillar")
	return node


## Radius of a pillar at height share v (0 floor, 1 roof) before weathering.
static func column_radius(v: float) -> float:
	return 0.27 + 0.2 * (1.0 - smoothstep(0.0, 0.2, v)) + 0.26 * smoothstep(0.72, 1.0, v)


## A lathed column of the given height, displaced by noise for a worn,
## faintly bedded surface, with tangents for the library's normal maps.
static func column_mesh(seed_value: int, height: float) -> ArrayMesh:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.frequency = 0.9
	n.fractal_octaves = 3
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 22
	var segs := 16
	for j in rings + 1:
		var v := float(j) / rings
		var y := v * height
		for i in segs + 1:
			var th := TAU * i / segs
			var d := Vector3(cos(th), 0.0, sin(th))
			var worn := n.get_noise_3d(d.x * 1.3, y * 0.8, d.z * 1.3)   # i = segs repeats i = 0, so the seam closes
			var bed := 0.035 * sin(y * 7.0 + worn * 4.0)
			var rad := column_radius(v) * (1.0 + 0.24 * worn + bed)
			st.set_uv(Vector2(float(i) / segs * 2.0, y * 0.6))
			st.add_vertex(d * rad + Vector3(0, y, 0))
	for j in rings:
		for i in segs:
			var a := j * (segs + 1) + i
			var c := a + segs + 1
			for idx in [a, a + 1, c, a + 1, c + 1, c]:
				st.add_index(idx)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


## Bellglass growing from the cliff face around the floor and in the roof.
func _build_glass(b: Pbr.Batch, r: RandomNumberGenerator, glass: Material) -> void:
	for p: Vector3 in [Vector3(35.0, 0.3, 18.35), Vector3(39.6, 0.5, 18.35), Vector3(42.65, 0.4, 20.8), Vector3(42.65, 0.2, 25.6),
			Vector3(37.2, 0.4, 27.65), Vector3(41.0, 0.6, 27.65), Vector3(34.4, 3.6, 21.0), Vector3(39.0, 3.7, 23.9), Vector3(41.6, 3.6, 19.6)]:
		_cluster(b, r, glass, p, 1.0 if p.y < 3.0 else -1.0)


## A spray of thin six-sided glass prisms from base, upward (or hanging
## from the roof when up < 0).
func _cluster(b: Pbr.Batch, r: RandomNumberGenerator, glass: Material, base: Vector3, up: float) -> void:
	for i in r.randi_range(4, 7):
		var reach := r.randf_range(0.18, 0.5) * absf(up)
		var tilt := Vector3(r.randf_range(-35, 35), r.randf() * 360.0, r.randf_range(-35, 35))
		if up < 0.0:
			tilt.x += 180.0
		var dir := Basis.from_euler(tilt * (PI / 180.0)) * Vector3.UP
		b.cylinder(r.randf_range(0.025, 0.05), 0.0, reach, base + dir * reach * 0.5, glass, tilt, 6)


## The roof: a rock slab over the floor and the wall, its underside hung
## with knobs, its crown blending into the hill. A shadow-only twin keeps
## the floor shaded while the visible slab is hidden for the camera.
func _build_roof(noise: FastNoiseLite) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := int(round((ROOF_MAX.x - ROOF_MIN.x) / ROOF_STEP))
	var nz := int(round((ROOF_MAX.y - ROOF_MIN.y) / ROOF_STEP))
	var tops: Array[Vector3] = []
	var bottoms: Array[Vector3] = []
	for j in nz + 1:
		for i in nx + 1:
			var x := ROOF_MIN.x + i * ROOF_STEP
			var z := ROOF_MIN.y + j * ROOF_STEP
			var n := (noise.get_noise_2d(x * 1.7 + 90.0, z * 1.7) + 1.0) * 0.5
			var edge := minf(minf(x - ROOF_MIN.x, ROOF_MAX.x - x), minf(z - ROOF_MIN.y, ROOF_MAX.y - z))
			var crown := smoothstep(0.0, 3.0, edge)
			tops.append(Vector3(x, WorldBuilder.HOLLOW_CLIFF + 0.25 + crown * (0.5 + n * 0.5), z))
			bottoms.append(Vector3(x, WorldBuilder.HOLLOW_ROOF - n * 0.3 * smoothstep(0.4, 1.2, edge), z))
	var row := nx + 1
	for j in nz:
		for i in nx:
			var a := j * row + i
			_quad(st, tops[a], tops[a + 1], tops[a + row + 1], tops[a + row])   # crown faces up
			_quad(st, bottoms[a], bottoms[a + row], bottoms[a + row + 1], bottoms[a + 1])   # underside faces down
	for i in nx:   # the four edges close the slab
		_quad(st, bottoms[i], bottoms[i + 1], tops[i + 1], tops[i])
		var s := nz * row + i
		_quad(st, bottoms[s + 1], bottoms[s], tops[s], tops[s + 1])
	for j in nz:
		var w := j * row
		_quad(st, bottoms[w + row], bottoms[w], tops[w], tops[w + row])
		var e := j * row + nx
		_quad(st, bottoms[e], bottoms[e + row], tops[e + row], tops[e])
	st.generate_normals()
	st.generate_tangents()
	var mesh := st.commit()
	roof = MeshInstance3D.new()
	roof.name = "Roof"
	roof.mesh = mesh
	roof.material_override = Pbr.material("rock", Color(0.46, 0.46, 0.44))
	roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(roof)
	roof_shadow = MeshInstance3D.new()
	roof_shadow.name = "RoofShadow"
	roof_shadow.mesh = mesh
	roof_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(roof_shadow)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for p: Vector3 in [a, b, c, a, c, d]:
		st.set_uv(Vector2(p.x + p.y * 0.5, p.z + p.y * 0.5) * 0.5)
		st.add_vertex(p)


## A curtain of bellglass beads across the mouth on the Lowmere side. Each
## strand hangs from the lintel; opening draws them up into the arch.
func _build_veil(r: RandomNumberGenerator, glass: Material) -> void:
	veil = Node3D.new()
	veil.name = "HollowVeil"
	add_child(veil)
	var cord := Pbr.plain(Color("3a4148"), 0.5, 0.4)
	var g := Vector3(Grid.HOLLOW_GATE.x - 0.42, 3.55, Grid.HOLLOW_GATE.y)
	var count := 9
	for i in count:
		var strand := Node3D.new()
		strand.name = "Strand%d" % i
		strand.position = g + Vector3(0, 0, lerpf(-0.4, 0.4, float(i) / (count - 1)))
		veil.add_child(strand)
		var sb := Pbr.Batch.new()
		var drop := r.randf_range(3.0, 3.3)
		sb.cylinder(0.006, 0.006, drop, Vector3(0, -drop * 0.5, 0), cord, Vector3.ZERO, 4)
		var beads := 8
		for k in beads:
			var y := -drop * (k + 0.6) / beads
			var bead := SphereMesh.new()
			bead.radius = r.randf_range(0.022, 0.034)
			bead.height = bead.radius * 2.0
			bead.radial_segments = 8
			bead.rings = 4
			sb.add(bead, Transform3D(Basis(), Vector3(r.randf_range(-0.01, 0.01), y, 0)), glass)
		sb.commit(strand, "Beads", false)
		strands.append(strand)


## Two dark still pools on the floor, flush and walkable, with motes of
## light that wink on the water.
func _build_pools(r: RandomNumberGenerator) -> void:
	_glint_material = StandardMaterial3D.new()
	_glint_material.albedo_color = GLOW
	_glint_material.emission_enabled = true
	_glint_material.emission = GLOW
	_glint_material.emission_energy_multiplier = 3.0
	_glint_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var water := Pbr.plain(Color("0a1620"), 0.04, 0.0)
	for c: Vector2 in [Vector2(35.4, 19.6), Vector2(41.5, 26.5), Vector2(34.6, 26.3)]:
		var disc := MeshInstance3D.new()
		var m := CylinderMesh.new()
		m.top_radius = r.randf_range(0.36, 0.48)
		m.bottom_radius = m.top_radius
		m.height = 0.01
		m.radial_segments = 24
		disc.mesh = m
		disc.material_override = water
		disc.position = Vector3(c.x, 0.008, c.y)
		disc.scale = Vector3(1.0, 1.0, r.randf_range(0.65, 0.9))
		disc.rotation.y = r.randf() * TAU
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		disc.name = "Pool"
		add_child(disc)
		for k in 5:
			var mote := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2.ONE * 0.025
			mote.mesh = q
			mote.material_override = _glint_material
			mote.rotation.x = -PI * 0.5
			mote.position = Vector3(c.x + r.randf_range(-0.25, 0.25), 0.016, c.y + r.randf_range(-0.18, 0.18))
			mote.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mote.set_meta("phase", r.randf() * TAU)
			mote.name = "Glint"
			add_child(mote)
			glints.append(mote)


## Cold light from the glass. Quality presets without lamps keep the glow
## but no light sources (see set_lights).
func _build_lights() -> void:
	for p: Vector3 in [Vector3(35.0, 1.2, 19.0), Vector3(39.6, 1.4, 19.0), Vector3(42.0, 1.3, 23.0), Vector3(38.0, 1.2, 27.0)]:
		var l := OmniLight3D.new()
		l.light_color = GLOW
		l.light_energy = 1.3
		l.omni_range = 4.6
		l.shadow_enabled = false
		l.position = p
		l.name = "GlassLight"
		add_child(l)
		lights.append(l)


func set_lights(enabled: bool) -> void:
	for l in lights:
		l.visible = enabled


## Opens or closes the bellglass curtain (from state.map.hollow_gate).
func set_gate_open(open: bool) -> void:
	_open = open


func gate_swing() -> float:
	return _swing


## Fades the visible roof out while the villager is inside, so the camera
## sees the floor, and back in outside; the shadow-only twin stays.
func set_inside(inside: bool) -> void:
	_inside = inside


## Whether the roof counts as drawn (for sight): until it is half faded.
func roof_shown() -> bool:
	return roof != null and _cut < 0.5


func _process(delta: float) -> void:
	_time += delta
	_cut = move_toward(_cut, 1.0 if _inside else 0.0, delta / CUT_SECONDS)
	roof.transparency = _cut   # opaque at 0: only the fade itself is transparent
	roof.visible = _cut < 0.999
	_swing = move_toward(_swing, 1.0 if _open else 0.0, delta * 0.6)
	var eased := smoothstep(0.0, 1.0, _swing)
	for i in strands.size():
		var s := strands[i]
		s.scale.y = lerpf(1.0, 0.1, eased)
		s.rotation.x = sin(_time * 0.9 + i * 0.7) * 0.025 * (1.0 - eased)   # the cold draught stirs them
	for m in glints:
		var a := 0.5 + 0.5 * sin(_time * 2.3 + float(m.get_meta("phase")))
		m.scale = Vector3.ONE * lerpf(0.3, 1.2, a * a)
