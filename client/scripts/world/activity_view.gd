class_name ActivityView
extends Node3D
## A repeatable activity spot from state.activities: a fishing pool in the
## river or a patch of meadow herbs. Readiness comes from the server.

var activity_id := ""
var display := ""
var skill := ""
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


func ray_distance(origin: Vector3, dir: Vector3) -> float:
	var p := global_position + Vector3(0, 0.15, 0)
	var along := maxf((p - origin).dot(dir), 0.0)
	return (origin + dir * along).distance_to(p)


func _process(delta: float) -> void:
	_time += delta
	if _fish != null:
		var cycle := fmod(_time, 3.2)
		_fish.visible = ready_state and cycle < 0.7
		if _fish.visible:
			var t := cycle / 0.7
			_fish.position = Vector3(lerpf(-0.25, 0.25, t), -0.1 + sin(t * PI) * 0.35, 0.1)
			_fish.rotation.z = lerpf(0.9, -0.9, t)
	for c in _content.get_children():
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
	var b := LowPoly.new(hash(activity_id))
	b.add(LowPoly.ball(0.1, 8, 5), LowPoly.at(Vector3.ZERO, Vector3.ZERO, Vector3(1.8, 0.7, 0.6)), Color("b9cfd8"), 0.0, 0.0)
	b.add(LowPoly.cone(0.07, 0.12, 4), LowPoly.at(Vector3(-0.2, 0, 0), Vector3(0, 0, 90)), Color("8fb0be"), 0.0, 0.0)
	Palette.mesh_instance(b.commit(), Palette.solid(), _fish, false)


## A spring-fed pond inside its own tile (the terrain dips there, see
## WorldBuilder.height_at): still water, a rim of flat stones and reeds.
func _build_pond() -> void:
	var water := MeshInstance3D.new()
	water.name = "PondWater"
	var disc := CylinderMesh.new()
	disc.top_radius = 0.42
	disc.bottom_radius = 0.42
	disc.height = 0.01
	disc.radial_segments = 28
	water.mesh = disc
	water.position.y = -0.07
	water.material_override = Palette.water()
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
	var b := LowPoly.new(hash(activity_id) + 7)
	var r := b.rng()
	for i in 11:
		var a := i * TAU / 11.0 + r.randf_range(-0.1, 0.1)
		var p := Vector3(cos(a), 0, sin(a)) * 0.43
		b.add(LowPoly.ball(r.randf_range(0.05, 0.075), 6, 3), LowPoly.at(p + Vector3(0, 0.0, 0), Vector3(0, r.randf() * 180.0, 0), Vector3(1.4, 0.55, 1.0)), Color("8d8679").lerp(Color("a49c8c"), r.randf()), 0.0, 0.0)
	for i in 7:
		var a := r.randf() * TAU
		var p := Vector3(cos(a), 0, sin(a)) * r.randf_range(0.36, 0.44)
		var tall := r.randf_range(0.35, 0.6)
		var dir := Vector3(r.randf_range(-0.08, 0.08), 1.0, r.randf_range(-0.08, 0.08)).normalized()
		var side := dir.cross(Vector3.FORWARD).normalized() * 0.012
		b.tri(p - side, p + side, p + dir * tall, Color("6f7f45"), Vector3.FORWARD)
		b.tri(p + side, p - side, p + dir * tall, Color("5f6f3a"), Vector3.BACK)
	Palette.mesh_instance(b.commit(), Palette.foliage(), self)


func _build_herbs() -> void:
	var b := LowPoly.new(hash(activity_id))
	var r := b.rng()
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
