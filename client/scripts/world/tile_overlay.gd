class_name TileOverlay
extends Node3D
## Ground feedback: hover square (or a cross on blocked tiles), the predicted
## walking route as dots, and a pulse where the player clicked.

const WALK := Color(1.0, 0.97, 0.85, 0.7)
const BLOCKED := Color(0.95, 0.35, 0.3, 0.75)
const ROUTE := Color(1.0, 0.86, 0.45, 0.85)

var _hover: MeshInstance3D
var _cross: MeshInstance3D
var _dots: Array[MeshInstance3D] = []
var _route: Array[Vector2i] = []


func _ready() -> void:
	_hover = _frame_mesh()
	_hover.material_override = Palette.overlay(WALK)
	add_child(_hover)
	_cross = _cross_mesh()
	_cross.material_override = Palette.overlay(BLOCKED)
	add_child(_cross)
	hide_hover()


func show_hover(t: Vector2i, walkable: bool) -> void:
	var pos := Grid.tile_to_world(t) + Vector3(0, 0.03, 0)
	_hover.visible = walkable
	_cross.visible = not walkable
	_hover.position = pos
	_cross.position = pos


func hide_hover() -> void:
	_hover.visible = false
	_cross.visible = false


func set_route(route: Array[Vector2i]) -> void:
	_route = route.duplicate()
	_rebuild_dots()


## Removes route points the player has reached.
func trim_route(current: Vector2i) -> void:
	var idx := _route.find(current)
	if idx >= 0:
		_route = _route.slice(idx + 1)
		_rebuild_dots()


func clear_route() -> void:
	if _route.is_empty():
		return
	_route.clear()
	_rebuild_dots()


func pulse(t: Vector2i, color: Color) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.36
	torus.outer_radius = 0.44
	torus.rings = 24
	torus.ring_segments = 3
	ring.mesh = torus
	ring.material_override = Palette.overlay(color).duplicate()
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = Grid.tile_to_world(t) + Vector3(0, 0.04, 0)
	ring.scale = Vector3(1.4, 0.1, 1.4)
	add_child(ring)
	var tw := ring.create_tween().set_parallel()
	tw.tween_property(ring, "scale", Vector3(0.5, 0.1, 0.5), 0.5).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring.material_override, "albedo_color:a", 0.0, 0.5)
	tw.chain().tween_callback(ring.queue_free)


func _rebuild_dots() -> void:
	for d in _dots:
		d.queue_free()
	_dots.clear()
	for i in _route.size():
		var dot := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		var last := i == _route.size() - 1
		cyl.top_radius = 0.14 if last else 0.06
		cyl.bottom_radius = cyl.top_radius
		cyl.height = 0.02
		cyl.radial_segments = 8
		dot.mesh = cyl
		dot.material_override = Palette.overlay(ROUTE)
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dot.position = Grid.tile_to_world(_route[i]) + Vector3(0, 0.03, 0)
		add_child(dot)
		_dots.append(dot)


func _frame_mesh() -> MeshInstance3D:
	var b := LowPoly.new(1)
	var s := 0.46
	var w := 0.06
	for side in 4:
		var rot := side * 90.0
		b.add(LowPoly.box(Vector3(s * 2.0, 0.01, w)), LowPoly.at(Vector3(0, 0, 0).rotated(Vector3.UP, deg_to_rad(rot)) + Vector3(sin(deg_to_rad(rot)), 0, cos(deg_to_rad(rot))) * (s - w * 0.5), Vector3(0, rot, 0)), Color.WHITE, 0.0, 0.0)
	var mi := MeshInstance3D.new()
	mi.mesh = b.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _cross_mesh() -> MeshInstance3D:
	var b := LowPoly.new(2)
	for a in [45.0, -45.0]:
		b.add(LowPoly.box(Vector3(0.9, 0.01, 0.09)), LowPoly.at(Vector3.ZERO, Vector3(0, a, 0)), Color.WHITE, 0.0, 0.0)
	var mi := MeshInstance3D.new()
	mi.mesh = b.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
