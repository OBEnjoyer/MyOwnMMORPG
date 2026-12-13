class_name ResourceNodeView
extends Node3D
## A gatherable tree or ore rock. Shows a full model when ready and a stump or
## rubble while regrowing. Readiness always comes from server state.


var node_id := ""
var kind := "tree"
var tile := Vector2i.ZERO
var ready_state := true
var hovered := false

var _full: Node3D
var _spent: Node3D
var _ring: MeshInstance3D
var _pulse := 0.0
var _shake := 0.0


static func display_name(node_kind: String) -> String:
	return "Bellwood alder" if node_kind == "tree" else "Russet ore vein"


static func verb(node_kind: String) -> String:
	return "Chop" if node_kind == "tree" else "Mine"


func setup(p_id: String, p_kind: String, p_tile: Vector2i, is_ready: bool) -> void:
	node_id = p_id
	kind = p_kind
	tile = p_tile
	name = "Node_%s" % p_id
	position = Grid.tile_to_world(tile)
	var seed_value := hash(p_id)
	_full = Node3D.new()
	_spent = Node3D.new()
	add_child(_full)
	add_child(_spent)
	if kind == "tree":
		_build_tree(seed_value)
	else:
		_build_rock(seed_value)
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.48
	torus.outer_radius = 0.56
	torus.rings = 24
	torus.ring_segments = 4
	_ring.mesh = torus
	_ring.scale = Vector3(1, 0.15, 1)
	_ring.position.y = 0.03
	_ring.material_override = Palette.overlay(Color(1.0, 0.86, 0.45, 0.85))
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	add_child(_ring)
	set_ready_state(is_ready, false)


func set_ready_state(is_ready: bool, animate: bool = true) -> void:
	var changed := is_ready != ready_state
	ready_state = is_ready
	_full.visible = is_ready
	_spent.visible = not is_ready
	if animate and changed:
		var target := _full if is_ready else _spent
		target.scale = Vector3.ONE * 0.2
		var tw := create_tween()
		tw.tween_property(target, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if not is_ready:
			_burst()


func set_hovered(on: bool) -> void:
	hovered = on
	_ring.visible = on


## Called while someone is gathering here, for a little feedback shake.
func nudge() -> void:
	_shake = 0.25


func _process(delta: float) -> void:
	if hovered:
		_pulse += delta * 4.0
		_ring.scale = Vector3(1.0 + sin(_pulse) * 0.05, 0.15, 1.0 + sin(_pulse) * 0.05)
	if _shake > 0.0:
		_shake = maxf(_shake - delta, 0.0)
		_full.rotation.z = sin(_shake * 60.0) * _shake * 0.12
	else:
		_full.rotation.z = 0.0


## Distance from a ray to this node's vertical axis, for mouse picking.
func ray_distance(origin: Vector3, dir: Vector3) -> float:
	var best := INF
	for i in 6:
		var p := global_position + Vector3(0, 0.15 + i * 0.22, 0)
		var to_p := p - origin
		var along := maxf(to_p.dot(dir), 0.0)
		best = minf(best, (origin + dir * along).distance_to(p))
	return best


func _build_tree(seed_value: int) -> void:
	var trunk := LowPoly.new(seed_value)
	var leaves := LowPoly.new(seed_value + 1)
	Props.add_alder(trunk, leaves, Vector3.ZERO, 1.25)
	# roots
	for i in 3:
		var a := i * 120.0 + 20.0
		trunk.add(LowPoly.box(Vector3(0.08, 0.06, 0.3)), LowPoly.at(Vector3(sin(deg_to_rad(a)) * 0.12, 0.03, cos(deg_to_rad(a)) * 0.12), Vector3(0, a, 0)), Palette.TRUNK)
	Palette.mesh_instance(trunk.commit(), Palette.solid(), _full)
	Palette.mesh_instance(leaves.commit(), Palette.foliage(), _full)
	var stump := LowPoly.new(seed_value + 2)
	stump.add(LowPoly.cyl(0.14, 0.16, 0.22, 6), LowPoly.at(Vector3(0, 0.11, 0)), Palette.TRUNK)
	stump.add(LowPoly.cyl(0.13, 0.13, 0.02, 6), LowPoly.at(Vector3(0, 0.225, 0)), Palette.WOOD_LIGHT)
	stump.add(LowPoly.cone(0.08, 0.2, 5), LowPoly.at(Vector3(0.18, 0.1, 0.08)), Palette.LEAF_B)
	stump.add(LowPoly.box(Vector3(0.12, 0.06, 0.28)), LowPoly.at(Vector3(-0.22, 0.03, 0.12), Vector3(0, 30, 0)), Palette.WOOD_LIGHT)
	Palette.mesh_instance(stump.commit(), Palette.solid(), _spent)


func _build_rock(seed_value: int) -> void:
	var b := LowPoly.new(seed_value)
	var r := b.rng()
	b.add(LowPoly.ball(0.38, 6, 4), LowPoly.at(Vector3(0, 0.25, 0), Vector3(0, r.randf() * 90, 0), Vector3(1.15, 0.9, 1.0)), Palette.ROCK, 0.07)
	b.add(LowPoly.ball(0.24, 6, 3), LowPoly.at(Vector3(0.3, 0.14, 0.15), Vector3(0, r.randf() * 90, 0)), Palette.ROCK_DARK, 0.05)
	b.add(LowPoly.ball(0.2, 6, 3), LowPoly.at(Vector3(-0.28, 0.12, -0.12)), Palette.ROCK.lightened(0.05), 0.05)
	var g := LowPoly.new(seed_value + 3)
	for i in 7:
		var a := float(i) / 7.0 * TAU + r.randf_range(-0.3, 0.3)
		var p := Vector3(cos(a) * 0.3, r.randf_range(0.3, 0.55), sin(a) * 0.26)
		var tilt := Vector3(sin(a), 0.0, -cos(a)) * 35.0
		g.add(LowPoly.cone(0.09, 0.3, 4), LowPoly.at(p, Vector3(tilt.z, r.randf() * 90, tilt.x)), Palette.ORE, 0.0, 0.1)
	g.add(LowPoly.cone(0.1, 0.36, 4), LowPoly.at(Vector3(0.02, 0.62, 0.0)), Palette.ORE.lightened(0.1))
	Palette.mesh_instance(b.commit(), Palette.solid(), _full)
	Palette.mesh_instance(g.commit(), Palette.glow(Palette.ORE, 0.6), _full)
	var rubble := LowPoly.new(seed_value + 4)
	for i in 6:
		var a := r.randf() * TAU
		rubble.add(LowPoly.ball(r.randf_range(0.08, 0.15), 5, 3), LowPoly.at(Vector3(cos(a) * 0.25, 0.05, sin(a) * 0.25), Vector3.ZERO, Vector3(1, 0.6, 1)), Palette.ROCK_DARK, 0.03)
	rubble.add(LowPoly.ball(0.22, 6, 3), LowPoly.at(Vector3(0, 0.08, 0), Vector3.ZERO, Vector3(1.2, 0.5, 1)), Palette.ROCK, 0.04)
	Palette.mesh_instance(rubble.commit(), Palette.solid(), _spent)


func _burst() -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 18
	p.lifetime = 0.9
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 2.4
	p.gravity = Vector3(0, -5.5, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * 0.08
	bm.material = Palette.particle()
	p.mesh = bm
	p.color = Palette.LEAF_B if kind == "tree" else Palette.ORE
	p.position.y = 0.8 if kind == "tree" else 0.35
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.5).timeout.connect(p.queue_free)
