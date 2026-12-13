class_name ShopView
extends Node3D
## DEV-037: a trader who serves from a shop porch inside a building block,
## such as Tamsin Rill at the Larkcross counting house. She stands behind the
## counter on her own solid tile, facing the open tile the server walks a
## customer to. Her wares sit on the counter and a carpenter's-square sign
## hangs over her. The porch, counter and pentice belong to WorldBuilder.

const BACK := 0.15   # how far behind the tile centre she stands, clear of the counter

var merchant_id := ""
var tile := Vector2i(-1, -1)
## Toward the open service tile.
var facing := Vector2i(0, -1)
var figure: CharacterView
var _glint: MeshInstance3D


func setup(merchant: Dictionary) -> void:
	merchant_id = str(merchant.id)
	name = "Shop_" + merchant_id
	tile = Vector2i(merchant.x, merchant.y)
	facing = open_side(tile)
	position = Grid.tile_to_world(tile)
	rotation.y = atan2(facing.x, facing.y)   # local +z faces the service tile
	_build_wares()
	_build_figure(str(merchant.get("name", merchant_id.capitalize())))
	_glint = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.42
	ring.outer_radius = 0.48
	ring.rings = 24
	ring.ring_segments = 4
	_glint.mesh = ring
	_glint.scale = Vector3(1, 0.15, 1)
	_glint.position = Vector3(0, 0.03, 1.0)   # on the service tile, where customers stand
	_glint.material_override = Palette.overlay(Color(1.0, 0.86, 0.45, 0.85))
	_glint.visible = false
	add_child(_glint)


## The open neighbour a customer is served from: north first, as the server's
## counter route stops on the street in front of the window.
static func open_side(t: Vector2i) -> Vector2i:
	for d: Vector2i in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
		if Grid.is_walkable(t + d):
			return d
	return Vector2i(0, -1)


## Where hover and clicks aim: over the counter, in front of her.
func aim_point() -> Vector3:
	return Grid.tile_to_world(tile) + Vector3(facing.x, 0, facing.y) * 0.45 + Vector3.UP * 1.1


func set_hovered(on: bool) -> void:
	_glint.visible = on


## Boards, a keg of copper rivets and folded sailcloth on the counter (local
## +z toward the street, the counter top 0.975 m up), and the hanging sign.
func _build_wares() -> void:
	var b := Pbr.Batch.new()
	var mats := Buildings._m()
	var alder := Pbr.material("timber", Color(0.86, 0.66, 0.48))
	var copper := Pbr.plain(Color(0.78, 0.45, 0.3), 0.35, 1.0)
	var cloth := Pbr.material("linen", Color("e8dfc8"))
	const TOP := 0.975
	for k in 3:
		b.box(Vector3(0.52, 0.03, 0.12), Vector3(-0.34 + k * 0.01, TOP + 0.016 + k * 0.031, 0.18 + k * 0.012), alder, Vector3(0, k * 3.0 - 3.0, 0))
	b.cylinder(0.085, 0.085, 0.15, Vector3(0.12, TOP + 0.075, 0.2), mats.oak, Vector3.ZERO, 14)
	for s in [-1, 1]:
		b.cylinder(0.09, 0.09, 0.015, Vector3(0.12, TOP + 0.075 + s * 0.05, 0.2), mats.iron, Vector3.ZERO, 14)
	for i in 7:
		var a := i * TAU / 7.0
		b.cylinder(0.012, 0.012, 0.01, Vector3(0.12 + cos(a) * 0.045, TOP + 0.155, 0.2 + sin(a) * 0.045), copper, Vector3.ZERO, 6)
	for k in 2:
		b.box(Vector3(0.24, 0.035, 0.18), Vector3(0.38, TOP + 0.018 + k * 0.036, 0.18), cloth, Vector3(0, k * 6.0, 0))
	# the sign: an iron arm from the porch plate, a board with a brass square
	b.box(Vector3(0.03, 0.03, 0.42), Vector3(0, 2.5, 0.42), mats.iron)
	for s in [-1, 1]:
		b.box(Vector3(0.012, 0.1, 0.012), Vector3(s * 0.2, 2.44, 0.5), mats.iron)
	b.box(Vector3(0.5, 0.34, 0.04), Vector3(0, 2.22, 0.5), Pbr.material("plaster", Color("39514a"), 2.0))
	for side in [-1, 1]:
		var face: float = 0.5 + side * 0.026
		b.box(Vector3(0.26, 0.045, 0.012), Vector3(0.02, 2.14, face), mats.brass)
		b.box(Vector3(0.045, 0.2, 0.012), Vector3(-0.09, 2.22, face), mats.brass)
	b.commit(self, "Wares")


func _build_figure(display: String) -> void:
	# CharacterView keeps itself on its tile, so it rides on a top-level holder
	# that sets her a little back from the tile centre, behind the counter.
	var holder := Node3D.new()
	holder.name = "Keeper"
	holder.top_level = true
	add_child(holder)
	holder.position = Vector3(-facing.x, 0, -facing.y) * BACK
	figure = CharacterView.new()
	holder.add_child(figure)
	figure.setup(display, false, tile)
	figure.rotation.y = atan2(facing.x, facing.y)
	for c in figure.get_children():
		if c is Label3D:
			(c as Label3D).modulate = Color("f2c96b")   # traders read gold
