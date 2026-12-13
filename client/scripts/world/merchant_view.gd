class_name MerchantView
extends Node3D
## A travelling trader at their server tile: a villager figure with a gold
## name tag, a small loaded hand-cart and a pennant, all inside the trader's
## own solid tile so no walkway is blocked.

var merchant_id := ""
var tile := Vector2i(-1, -1)
var figure: CharacterView


func setup(merchant: Dictionary) -> void:
	merchant_id = str(merchant.id)
	name = "Merchant_" + merchant_id
	tile = Vector2i(merchant.x, merchant.y)
	figure = CharacterView.new()
	add_child(figure)
	figure.setup(str(merchant.name), false, tile)
	for c in figure.get_children():
		if c is Label3D:
			(c as Label3D).modulate = Color("f2c96b")   # traders read gold, friends green
	_build_cart()


## Keeps the figure on the server tile when the trader moves.
func refresh(merchant: Dictionary) -> void:
	var t := Vector2i(merchant.x, merchant.y)
	if t != tile:
		tile = t
		figure.set_server_state(t, "idle")
		var cart := get_node_or_null("Cart") as Node3D
		if cart != null:
			cart.position = Grid.tile_to_world(t)


func aim_point() -> Vector3:
	return figure.global_position + Vector3(0, 1.1, 0)


func _build_cart() -> void:
	var holder := Node3D.new()
	holder.name = "Cart"
	holder.position = Grid.tile_to_world(tile)
	add_child(holder)
	var b := Pbr.Batch.new()
	var mats := Buildings._m()
	var plank := Pbr.material("timber", Color(0.66, 0.52, 0.38))
	# small cart in the tile's back corner, clear of the trader: bed, sides, wheels
	var at := Vector3(-0.27, 0, -0.29)
	b.box(Vector3(0.42, 0.05, 0.3), at + Vector3(0, 0.36, 0), plank)
	for sx in [-1.0, 1.0]:
		b.box(Vector3(0.42, 0.12, 0.03), at + Vector3(0, 0.44, sx * 0.14), plank)
		b.cylinder(0.15, 0.15, 0.04, at + Vector3(0.05, 0.15, sx * 0.17), mats.timber, Vector3(90, 0, 0), 14)
	b.cylinder(0.025, 0.025, 0.38, at + Vector3(0.05, 0.15, 0), mats.iron, Vector3(90, 0, 0), 8)
	# wares: a sack, a small crate and a bundle of reed staves
	b.cylinder(0.1, 0.07, 0.2, at + Vector3(-0.1, 0.49, 0.05), Pbr.material("linen", Color("d9c9a3")), Vector3.ZERO, 10)
	b.box(Vector3(0.16, 0.13, 0.16), at + Vector3(0.1, 0.45, -0.06), mats.oak, Vector3(0, 12, 0))
	for k in 3:
		b.beam(at + Vector3(-0.2 + k * 0.03, 0.4, 0.12), at + Vector3(0.18 + k * 0.03, 0.62, 0.1), 0.018, Pbr.plain(Color("7fa889"), 0.35, 0.0))
	# pennant on a pole so the trader is easy to spot across the village
	b.cylinder(0.02, 0.018, 1.7, at + Vector3(-0.19, 0.85, -0.12), mats.timber, Vector3.ZERO, 8)
	b.box(Vector3(0.32, 0.18, 0.01), at + Vector3(-0.02, 1.58, -0.12), Pbr.material("linen", Color("b5452f")))
	b.commit(holder, "Cart")
