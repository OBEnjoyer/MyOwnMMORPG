class_name ActivityView
extends Node3D
## A repeatable activity spot from state.activities: a fishing pool in the
## river or a patch of meadow herbs. Readiness comes from the server.

var activity_id := ""
var display := ""
var skill := ""
## The server's item for this spot, which picks a look of its own (eel, myrtle).
var item := ""
var tile := Vector2i.ZERO
var ready_state := true
var hovered := false

var _ring: MeshInstance3D
var _content: Node3D
var _time := 0.0
var _fish: Node3D


func setup(a: Dictionary) -> void:
	activity_id = a.id
	display = a.name
	skill = a.skill
	item = str(a.get("item", ""))
	tile = Vector2i(a.x, a.y)
	name = "Activity_%s" % activity_id
	position = Grid.tile_to_world(tile)
	_content = Node3D.new()
	add_child(_content)
	if skill == "fishing":
		_build_pool()
	else:
		_build_herbs()
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.48
	torus.outer_radius = 0.56
	torus.rings = 24
	torus.ring_segments = 4
	_ring.mesh = torus
	_ring.scale = Vector3(1, 0.15, 1)
	_ring.position.y = 0.03 if skill != "fishing" else -0.08
	_ring.material_override = Palette.overlay(Color(0.6, 0.9, 1.0, 0.85))
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	add_child(_ring)
	set_ready_state(a.ready)


## The intent this spot accepts: "fish" or "forage".
func intent() -> String:
	return "fish" if skill == "fishing" else "forage"


func verb() -> String:
	return "Fish at" if skill == "fishing" else "Forage"


func set_ready_state(is_ready: bool) -> void:
	ready_state = is_ready
	for c in _content.get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).transparency = 0.0 if is_ready else 0.65


func set_hovered(on: bool) -> void:
	hovered = on
	_ring.visible = on


## Distance from a ray to the spot, or INF when the spot lies beyond
## max_along, where the ray already met the ground.
func ray_distance(origin: Vector3, dir: Vector3, max_along: float = INF) -> float:
	var p := global_position + Vector3(0, 0.15, 0)
	var along := maxf((p - origin).dot(dir), 0.0)
	if along > max_along:
		return INF
	return (origin + dir * along).distance_to(p)


func _process(delta: float) -> void:
	_time += delta
	if _fish != null:
		var cycle := fmod(_time, 3.2)
		_fish.visible = ready_state and cycle < 0.7
		if _fish.visible:
			var t := cycle / 0.7
			var leap := 0.14 if item == "eel" else 0.35   # an eel rolls at the surface, a fish leaps
			_fish.position = Vector3(lerpf(-0.25, 0.25, t), -0.1 + sin(t * PI) * leap, 0.1)
			_fish.rotation.z = lerpf(0.9, -0.9, t) * (0.4 if item == "eel" else 1.0)
	for c in _content.get_children():
		if c.name.begins_with("Glow"):
			(c as Node3D).scale = Vector3.ONE * (0.75 + 0.25 * sin(_time * 1.7 + float(c.get_meta("offset")) * TAU))
		if c.name.begins_with("Ripple"):
			var phase := fmod(_time * 0.6 + float(c.get_meta("offset")), 1.0)
			(c as Node3D).scale = Vector3.ONE * (0.3 + phase * 1.1)
			(c as GeometryInstance3D).transparency = phase


## True for a fishing spot away from the river: it gets its own small pond.
func has_own_pond() -> bool:
	return skill == "fishing" and tile.x != Grid.RIVER_X


func _build_pool() -> void:
	if has_own_pond():
		_build_pond()
	for i in 3:
		var ripple := MeshInstance3D.new()
		ripple.name = "Ripple%d" % i
		var torus := TorusMesh.new()
		torus.inner_radius = 0.34
		torus.outer_radius = 0.38
		torus.rings = 28
		torus.ring_segments = 3
		ripple.mesh = torus
		ripple.scale = Vector3.ONE
		ripple.position.y = -0.1
		ripple.set_meta("offset", i / 3.0)
		ripple.material_override = Palette.overlay(Color(0.92, 0.98, 1.0, 0.7))
		ripple.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_content.add_child(ripple)
	_fish = Node3D.new()
	add_child(_fish)
	if item == "eel":
		_build_eel()
		return
	var b := LowPoly.new(hash(activity_id))
	b.add(LowPoly.ball(0.1, 8, 5), LowPoly.at(Vector3.ZERO, Vector3.ZERO, Vector3(1.8, 0.7, 0.6)), Color("b9cfd8"), 0.0, 0.0)
	b.add(LowPoly.cone(0.07, 0.12, 4), LowPoly.at(Vector3(-0.2, 0, 0), Vector3(0, 0, 90)), Color("8fb0be"), 0.0, 0.0)
	Palette.mesh_instance(b.commit(), Palette.solid(), _fish, false)


## A spring-fed pond inside its own tile (the terrain dips there, see
## WorldBuilder.height_at): still water, a bank of rounded fieldstones half
## sunk in the turf, wet pebbles at the waterline, reed clumps with bulrush
## heads and a few lily pads. The bank keeps to its own tile (a stone may
## overhang its edge by a few centimetres).
const POND_RADIUS := 0.42

static var _pebble_mesh: SphereMesh


func _build_pond() -> void:
	var water := MeshInstance3D.new()
	water.name = "PondWater"
	var disc := CylinderMesh.new()
	disc.top_radius = POND_RADIUS
	disc.bottom_radius = POND_RADIUS
	disc.height = 0.01
	disc.radial_segments = 48
	water.mesh = disc
	water.position.y = -0.07
	water.material_override = Palette.water()
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
	if _pebble_mesh == null:
		_pebble_mesh = SphereMesh.new()
		_pebble_mesh.radius = 1.0
		_pebble_mesh.height = 2.0
		_pebble_mesh.radial_segments = 16
		_pebble_mesh.rings = 8
	var b := Pbr.Batch.new()
	var r := RandomNumberGenerator.new()
	r.seed = hash(activity_id) + 7
	# Fieldstones: flattened, turned to follow the bank, a few mossy.
	var rock := Pbr.material("rock", Color(0.94, 0.92, 0.87), 2.5)
	var mossy := Pbr.material("rock", Color(0.7, 0.8, 0.6), 2.5)
	var count := 13
	for i in count:
		var a := i * TAU / count + r.randf_range(-0.1, 0.1)
		var out := Vector3(cos(a), 0.0, sin(a))
		var size := r.randf_range(0.05, 0.08)
		var radii := Vector3(size * r.randf_range(1.25, 1.6), size * r.randf_range(0.45, 0.65), size)
		var frame := Basis(Vector3.UP, -a + PI * 0.5 + r.randf_range(-0.35, 0.35))
		frame = Basis(out.cross(Vector3.UP).normalized(), r.randf_range(-0.22, 0.08)) * frame   # lean toward the water
		var center := out * r.randf_range(0.42, 0.45) + Vector3(0.0, radii.y * 0.3 - 0.035, 0.0)
		b.add(_pebble_mesh, Transform3D(frame.scaled_local(radii), center), mossy if r.randf() < 0.3 else rock)
	# Wet pebbles just under the waterline.
	var wet := Pbr.plain(Color("5f5a52"), 0.3)
	for i in 14:
		var a := r.randf() * TAU
		var s := r.randf_range(0.012, 0.022)
		var p := Vector3(cos(a), 0.0, sin(a)) * r.randf_range(0.35, 0.41) + Vector3(0.0, -0.072, 0.0)
		b.add(_pebble_mesh, Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled_local(Vector3(s * 1.3, s * 0.6, s)), p), wet)
	# Reed clumps on one side of the pond, leaving the angler's side open.
	var stem := Pbr.plain(Color("74834b"), 0.7)
	var blade := Pbr.plain(Color("5d6e37"), 0.74)
	var head := Pbr.plain(Color("5b3e25"), 0.92)
	var side := r.randf() * TAU
	for c in 3:
		var a := side + (c - 1) * 0.75 + r.randf_range(-0.15, 0.15)
		var base := Vector3(cos(a), 0.0, sin(a)) * r.randf_range(0.36, 0.41)
		for k in r.randi_range(5, 7):
			var foot := base + Vector3(r.randf_range(-0.04, 0.04), -0.06, r.randf_range(-0.04, 0.04))
			var tall := r.randf_range(0.42, 0.74)
			var tip := foot + Vector3(r.randf_range(-0.05, 0.05), tall, r.randf_range(-0.05, 0.05))
			_stalk(b, foot, tip, 0.006, 0.002, stem)
			if k % 3 == 0:   # a bulrush head below the tip
				var dir := (tip - foot).normalized()
				var at := foot + dir * tall * 0.8
				b.add(_pebble_mesh, Transform3D(_along(dir).scaled_local(Vector3(0.011, 0.045, 0.011)), at), head)
			else:   # a long blade arching away from the clump
				var away := Vector3(foot.x - base.x, 0.0, foot.z - base.z)
				if away.length() < 0.01:
					away = Vector3(base.x, 0.0, base.z)
				away = away.normalized()
				var mid := foot + Vector3(0, tall * 0.45, 0) + away * 0.05
				_stalk(b, foot, mid, 0.007, 0.004, blade)
				_stalk(b, mid, mid + away * 0.09 + Vector3(0, tall * 0.2, 0), 0.004, 0.0008, blade)
	# Lily pads of varied size and one pale flower, away from the reeds.
	var pad := Pbr.plain(Color("3e6a33"), 0.4)
	var pad_mesh := CylinderMesh.new()
	pad_mesh.top_radius = 0.05
	pad_mesh.bottom_radius = 0.05
	pad_mesh.height = 0.004
	pad_mesh.radial_segments = 18
	for i in 3:
		var a := side + PI + r.randf_range(-0.9, 0.9)
		var p := Vector3(cos(a), 0.0, sin(a)) * r.randf_range(0.12, 0.27) + Vector3(0.0, -0.063, 0.0)
		var s := r.randf_range(0.8, 1.2)
		b.add(pad_mesh, Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled_local(Vector3(s, 1.0, s)), p), pad)
		if i == 0:
			b.add(_pebble_mesh, Transform3D(Basis().scaled_local(Vector3(0.018, 0.012, 0.018)), p + Vector3(0.0, 0.012, 0.0)), Pbr.plain(Color("f3eee4"), 0.5))
	b.commit(self, "PondBank")


## A tapered round stalk from one point to another.
func _stalk(b: Pbr.Batch, from: Vector3, to: Vector3, r0: float, r1: float, mat: Material) -> void:
	var d := to - from
	if d.length() < 0.001:
		return
	var m := CylinderMesh.new()
	m.bottom_radius = r0
	m.top_radius = r1
	m.height = d.length()
	m.radial_segments = 6
	m.rings = 1
	b.add(m, Transform3D(_along(d.normalized()), (from + to) * 0.5), mat)


## A basis whose local up points along dir.
static func _along(dir: Vector3) -> Basis:
	var side := dir.cross(Vector3.FORWARD if absf(dir.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT).normalized()
	return Basis(side, dir, side.cross(dir).normalized())


func _build_herbs() -> void:
	var b := LowPoly.new(hash(activity_id))
	var r := b.rng()
	if item == "myrtle":
		_build_myrtle()
		return
	var heather := display.to_lower().contains("heather") or activity_id == "herbs3"
	for i in 9:
		var a := r.randf() * TAU
		var d := r.randf_range(0.05, 0.32)
		var p := Vector3(cos(a) * d, 0, sin(a) * d)
		for k in 4:
			var la := r.randf() * TAU
			var dir := Vector3(cos(la), 0, sin(la))
			var tip := p + dir * 0.12 + Vector3(0, r.randf_range(0.18, 0.32), 0)
			var side := dir.cross(Vector3.UP) * 0.035
			b.tri(p - side, p + side, tip, Color("6aa443").lerp(Color("8cc455"), r.randf()), dir)
			b.tri(p + side, p - side, tip, Color("5a9439"), -dir)
		if heather:   # dense purple bells along every stem
			for k in 3:
				b.add(LowPoly.ball(0.028, 6, 3), LowPoly.at(p + Vector3(r.randf_range(-0.05, 0.05), r.randf_range(0.14, 0.3), r.randf_range(-0.05, 0.05))), Color("a65fb5").lerp(Color("d58fcf"), r.randf()), 0.0, 0.05)
		elif i % 2 == 0:
			b.add(LowPoly.ball(0.04, 6, 3), LowPoly.at(p + Vector3(0, r.randf_range(0.26, 0.34), 0)), Color("c77dd9") if i % 4 == 0 else Color("f4f1e8"), 0.0, 0.05)
	Palette.mesh_instance(b.commit(), Palette.foliage(), _content)


## Lantern eel: a slim, tapering, slate-blue body in a lazy S with pale
## glowing spots along both flanks, and a few faint blue lights pulsing
## just under the water.
func _build_eel() -> void:
	var b := Pbr.Batch.new()
	var skin := Pbr.plain(Color("2e5378"), 0.24)
	var lamp := Pbr.plain(Color("b4ecff"), 0.3, 0.0, 2.4)
	var pts: Array[Vector3] = []
	for k in 9:
		var t := k / 8.0
		pts.append(Vector3(lerpf(0.28, -0.3, t), sin(t * 5.0) * 0.025, 0))
	var radius := func(k: int) -> float: return lerpf(0.036, 0.008, k / 8.0)
	var joint := SphereMesh.new()
	joint.radial_segments = 12
	joint.rings = 6
	for k in 8:
		var d: Vector3 = pts[k + 1] - pts[k]
		b.cylinder(radius.call(k), radius.call(k + 1), d.length(), (pts[k] + pts[k + 1]) * 0.5, skin, Vector3(0, 0, rad_to_deg(atan2(d.y, d.x)) - 90.0), 12)
		var r: float = radius.call(k)
		b.add(joint, Transform3D(Basis().scaled(Vector3.ONE * r * 2.0 * (1.3 if k == 0 else 1.0)), pts[k]), skin)
		if k % 2 == 1 and k < 7:
			for side: float in [-1.0, 1.0]:
				b.add(joint, Transform3D(Basis().scaled(Vector3.ONE * 0.016), pts[k] + Vector3(0, r * 0.35, side * r * 0.85)), lamp)
	b.commit(_fish, "Eel", false)
	var glow := Pbr.plain(Color("8fd0ff"), 0.4, 0.0, 1.6)
	var r := RandomNumberGenerator.new()
	r.seed = hash(activity_id)
	for i in 3:
		var light := MeshInstance3D.new()
		light.name = "Glow%d" % i
		var bead := SphereMesh.new()
		bead.radius = 0.028
		bead.height = 0.02
		bead.radial_segments = 10
		bead.rings = 5
		light.mesh = bead
		light.material_override = glow
		light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		light.position = Vector3(r.randf_range(-0.3, 0.3), -0.17, r.randf_range(-0.3, 0.3))
		light.set_meta("offset", i / 3.0)
		_content.add_child(light)


## Bog myrtle: a knee-high woody shrub of red-brown stems clothed along their
## upper half in broad, glossy grey-green leaves, each a blade folded along
## its midrib and seen from both sides, with golden catkins at the tips.
func _build_myrtle() -> void:
	var b := Pbr.Batch.new()
	var r := RandomNumberGenerator.new()
	r.seed = hash(activity_id)
	var stem := Pbr.plain(Color("6b4436"), 0.8)
	var leaves := [_leaf_material(Color("5f7a45")), _leaf_material(Color("7f9361"))]
	var catkin := Pbr.plain(Color("b8833f"), 0.85)
	var bead := SphereMesh.new()
	bead.radial_segments = 10
	bead.rings = 5
	var blade := _leaf_blade()
	for i in 9:
		var a := i * 2.4 + r.randf() * 0.5
		var out := Vector3(cos(a), 0, sin(a))
		var foot := out * r.randf_range(0.03, 0.15)
		var top := foot + out * r.randf_range(0.06, 0.16) + Vector3.UP * r.randf_range(0.32, 0.5)
		_stalk(b, foot, top, 0.012, 0.005, stem)
		for k in 10:
			var at := foot.lerp(top, 0.38 + k * 0.064)
			var turn := a + k * 2.4   # alternate leaves spiral round the stem
			var dir := Vector3(cos(turn), r.randf_range(0.35, 0.8), sin(turn)).normalized()
			var size := r.randf_range(0.055, 0.075) * (1.0 - k * 0.03)
			var frame := Basis.looking_at(dir).rotated(dir, r.randf_range(-0.4, 0.4)).scaled_local(Vector3.ONE * size)
			b.add(blade, Transform3D(frame, at), leaves[(i + k) % 2])
		for k in 2:
			var tip := top + Vector3(r.randf_range(-0.02, 0.02), 0.012 + k * 0.022, r.randf_range(-0.02, 0.02))
			b.add(bead, Transform3D(Basis().scaled(Vector3(0.022, 0.05, 0.022)), tip), catkin)
	b.commit(_content, "Myrtle")


static var _blade: ArrayMesh
static var _leaf_mats := {}


## A unit leaf blade from its stalk at the origin to its tip at -Z: broadest
## past the middle, a gentle V along the midrib and a slight downward curl.
static func _leaf_blade() -> ArrayMesh:
	if _blade != null:
		return _blade
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rib := [Vector3(0, 0, 0), Vector3(0, 0.0, -0.25), Vector3(0, -0.01, -0.5), Vector3(0, -0.04, -0.75), Vector3(0, -0.08, -1.0)]
	var half := [0.0, 0.2, 0.31, 0.25, 0.0]
	for side: float in [-1.0, 1.0]:
		for i in 4:
			var a: Vector3 = rib[i]
			var c: Vector3 = rib[i + 1]
			var ea: Vector3 = a + Vector3(side * float(half[i]), 0.05 * float(half[i]) / 0.31, 0)
			var ec: Vector3 = c + Vector3(side * float(half[i + 1]), 0.05 * float(half[i + 1]) / 0.31, 0)
			for p: Vector3 in ([a, ec, ea, a, c, ec] if side > 0.0 else [a, ea, ec, a, ec, c]):
				st.set_normal(Vector3(-side * 0.15, 1.0, 0).normalized())
				st.set_uv(Vector2(0.5 + p.x, -p.z))
				st.add_vertex(p)
	_blade = st.commit()
	return _blade


## Leaves are thin: lit from both sides, a little glossy.
static func _leaf_material(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if not _leaf_mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.45
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.backlight_enabled = true
		m.backlight = Color(0.25, 0.32, 0.12)
		_leaf_mats[key] = m
	return _leaf_mats[key]
