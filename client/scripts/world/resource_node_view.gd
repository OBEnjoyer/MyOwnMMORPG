class_name ResourceNodeView
extends Node3D
## A gatherable tree or ore rock. Shows a full model when ready and a stump or
## rubble while regrowing. Readiness always comes from server state.


const Nature := preload("res://assets/nature/harvest.gd")


var node_id := ""
var kind := "tree"
## The look: the kind, or a tier item with its own model (willow, rowan, yew, tin, ...).
var model := "tree"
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


func setup(p_id: String, p_kind: String, p_tile: Vector2i, is_ready: bool, item := "") -> void:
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
	model = item if item in ["willow", "tin", "rowan", "sunstone", "yew", "shale"] else kind
	Nature.place(_full, model, seed_value, false)
	Nature.place(_spent, model, seed_value, true)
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
## cleared(point) -> bool marks where a tree's see-through leaves and bark
## are gone (Occlusion.cleared): the ray cannot touch the tree there.
## max_along is where the ray met the ground; nothing beyond it counts.
func ray_distance(origin: Vector3, dir: Vector3, cleared: Callable = Callable(), max_along: float = INF) -> float:
	var best := INF
	var height := 3.52 if kind == "tree" else 0.94
	if model == "yew":
		height = 2.65   # a low, broad crown
	var leafy := kind in ["tree", "willow", "rowan"]   # rocks and ore never dither away
	if not ready_state:
		height = 0.32
	for i in 10:
		var above := 0.08 + height * i / 9.0
		var p := global_position + Vector3(0, above, 0)
		var to_p := p - origin
		var along := maxf(to_p.dot(dir), 0.0)
		if along > max_along:
			continue   # behind the ground the ray has already met
		var touch := origin + dir * along
		if leafy and cleared.is_valid() and cleared.call(touch):
			continue
		var distance := touch.distance_to(p)
		if kind == "tree" and ready_state and model == "yew" and above >= 0.9:
			distance *= 0.45   # the yew spreads wide from low on its leaders
		elif kind == "tree" and ready_state and above >= 1.82:
			# The lower branches extend beyond the trunk on either side.
			distance *= 0.50 if above < 3.18 else 0.68
		best = minf(best, distance)
	return best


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
	var bm := SphereMesh.new()
	bm.radial_segments = 7
	bm.rings = 4
	bm.radius = 0.047
	bm.height = 0.038
	bm.material = Palette.particle()
	p.mesh = bm
	p.color = Palette.LEAF_B if kind == "tree" else Palette.ORE
	p.position.y = 1.58 if kind == "tree" else 0.51
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.5).timeout.connect(p.queue_free)
