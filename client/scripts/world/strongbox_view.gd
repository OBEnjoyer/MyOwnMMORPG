class_name StrongboxView
extends Node3D
## The character's strongbox (DEV-008): an iron-bound oak chest set against
## the cottage wall beside the server's bank tile, so the tile itself stays
## clear for the character to stand on. Purely visual; each character sees
## only their own contents through the panel.

var tile := Vector2i(-1, -1)
var _glint: MeshInstance3D
var _hovered := false


func setup(p_tile: Vector2i) -> void:
	name = "Strongbox"
	tile = p_tile
	var back := back_direction(tile)
	position = Grid.tile_to_world(tile) + Vector3(back.x, 0, back.y) * 0.34
	rotation.y = atan2(-back.x, -back.y)   # the lid's front faces the tile
	var oak := Pbr.material("timber", Color(0.78, 0.6, 0.42))
	var iron := Pbr.plain(Color(0.12, 0.11, 0.1), 0.5, 0.85)
	var brass := Pbr.plain(Color(0.85, 0.64, 0.3), 0.3, 0.9)
	var b := Pbr.Batch.new()
	b.box(Vector3(0.56, 0.3, 0.32), Vector3(0, 0.17, 0), oak)
	b.cylinder(0.16, 0.16, 0.56, Vector3(0, 0.32, 0), oak, Vector3(0, 0, 90), 14)   # rounded lid
	for x: float in [-0.22, 0.0, 0.22]:
		b.box(Vector3(0.035, 0.31, 0.335), Vector3(x, 0.17, 0), iron)
		b.cylinder(0.168, 0.168, 0.035, Vector3(x, 0.32, 0), iron, Vector3(0, 0, 90), 14)
	b.box(Vector3(0.6, 0.04, 0.36), Vector3(0, 0.02, 0), iron)   # plinth band
	b.box(Vector3(0.08, 0.1, 0.02), Vector3(0, 0.3, 0.17), brass)   # hasp
	b.cylinder(0.022, 0.022, 0.02, Vector3(0, 0.25, 0.175), brass, Vector3(90, 0, 0), 8)   # lock plate
	b.commit(self, "Chest")
	_glint = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.4
	ring.outer_radius = 0.46
	ring.rings = 24
	ring.ring_segments = 4
	_glint.mesh = ring
	_glint.scale = Vector3(1, 0.15, 1)
	_glint.position.y = 0.03
	_glint.material_override = Palette.overlay(Color(1.0, 0.86, 0.45, 0.85))
	_glint.visible = false
	add_child(_glint)


## Which way the chest sits from the tile centre: against an adjacent
## cottage wall if there is one, else at the tile's north edge.
static func back_direction(t: Vector2i) -> Vector2:
	for d: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		if Grid.is_house(t + d):
			return Vector2(d)
	return Vector2(0, -1)


func set_hovered(on: bool) -> void:
	_hovered = on
	_glint.visible = on


func aim_point() -> Vector3:
	return global_position + Vector3.UP * 0.28
