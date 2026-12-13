class_name ClothierView
extends Node3D
## Iven Pell's window on the cottage wall beside the clothier tile (DEV-026):
## a framed casement with its shutters folded back, a deep sill used as a
## counter with folded lengths of every colour, a striped awning and dyed
## cloth drying on an arm beside the window. Iven stands at the corner of
## the wall, just off the tile, which stays clear for the customer.

const WALL := 0.55   # tile centre to the cottage wall
const COLOURS := {"home": "d8cdb4", "kingfisher": "2b78a6", "madder": "9e3b2f", "saffron": "d29c2c"}

var tile := Vector2i(-1, -1)
var figure: CharacterView
var _glint: MeshInstance3D
## DEV-040: the millrace stage at this window for the local character: a single
## blue thread unravelling from the drying Kingfisher length while the story is
## open; after it, a fringe of reclaimed thread on the sill and a blue length
## left out on the arm.
var millrace_stage := ""
var _stray: Node3D
var _mended: Node3D


func setup(clothier: Dictionary) -> void:
	name = "Clothier"
	tile = Vector2i(clothier.x, clothier.y)
	var back := StrongboxView.back_direction(tile)
	position = Grid.tile_to_world(tile)
	rotation.y = atan2(-back.x, -back.y)   # local +z faces out of the wall, toward the tile
	_build_window()
	_build_figure(str(clothier.get("name", "Iven Pell")), back)
	_glint = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.42
	ring.outer_radius = 0.48
	ring.rings = 24
	ring.ring_segments = 4
	_glint.mesh = ring
	_glint.scale = Vector3(1, 0.15, 1)
	_glint.position = Vector3(0, 0.03, 0)
	_glint.material_override = Palette.overlay(Color(1.0, 0.86, 0.45, 0.85))
	_glint.visible = false
	add_child(_glint)


func _build_window() -> void:
	var b := Pbr.Batch.new()
	var oak := Pbr.material("timber", Color(0.62, 0.46, 0.32))
	var paint := Pbr.material("timber", Color("8a4b3a"))   # the east cottage's shutters
	var glass := Pbr.plain(Color(0.08, 0.1, 0.12), 0.08)
	var iron := Pbr.plain(Color(0.12, 0.11, 0.1), 0.5, 0.85)
	var z := -WALL
	# Casement: dark panes behind a timber surround with a glazing bar.
	b.box(Vector3(0.78, 0.66, 0.02), Vector3(0, 1.32, z + 0.012), glass)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(0.07, 0.8, 0.06), Vector3(side * 0.43, 1.32, z + 0.03), oak)
	b.box(Vector3(0.93, 0.08, 0.07), Vector3(0, 1.73, z + 0.035), oak)   # head
	b.box(Vector3(0.03, 0.66, 0.03), Vector3(0, 1.32, z + 0.03), oak)    # mullion
	b.box(Vector3(0.78, 0.03, 0.03), Vector3(0, 1.36, z + 0.03), oak)    # transom
	# The sill runs out as a counter on two braced brackets.
	b.box(Vector3(1.04, 0.045, 0.26), Vector3(0, 0.95, z + 0.13), oak)
	for side: float in [-1.0, 1.0]:
		b.beam(Vector3(side * 0.4, 0.62, z + 0.01), Vector3(side * 0.4, 0.93, z + 0.22), 0.045, oak)
		b.box(Vector3(0.045, 0.34, 0.04), Vector3(side * 0.4, 0.78, z + 0.02), oak)
	# Shutters folded back against the wall, ledged, on strap hinges.
	for side: float in [-1.0, 1.0]:
		var at := Vector3(side * 0.69, 1.32, z + 0.05)
		b.box(Vector3(0.4, 0.74, 0.03), at, paint, Vector3(0, side * -12.0, 0))
		for y: float in [-0.24, 0.24]:
			b.box(Vector3(0.36, 0.05, 0.02), at + Vector3(0, y, 0.022), paint, Vector3(0, side * -12.0, 0))
			b.box(Vector3(0.3, 0.025, 0.012), at + Vector3(side * -0.06, y, 0.035), iron, Vector3(0, side * -12.0, 0))
	# Folded lengths on the counter, one of every colour, and a bolt.
	var x := -0.36
	for id: String in ["kingfisher", "madder", "saffron", "home"]:
		var cloth := Pbr.material("linen", Color(COLOURS[id]))
		for k in 3:
			b.box(Vector3(0.17, 0.028, 0.15), Vector3(x + k * 0.006, 0.988 + k * 0.03, z + 0.15), cloth, Vector3(0, k * 4.0 - 4.0, 0))
		x += 0.2
	b.cylinder(0.045, 0.045, 0.3, Vector3(0.38, 1.02, z + 0.2), Pbr.material("linen", Color(COLOURS.kingfisher)), Vector3(0, 0, 90), 14)
	# Striped awning on two iron stays.
	var stripes := [Pbr.material("linen", Color("efe6d2")), Pbr.material("linen", Color(COLOURS.madder))]
	for i in 6:
		b.box(Vector3(0.19, 0.012, 0.5), Vector3(-0.475 + i * 0.19, 1.98, z + 0.22), stripes[i % 2], Vector3(28, 0, 0))
	for side: float in [-1.0, 1.0]:
		b.beam(Vector3(side * 0.5, 1.72, z + 0.01), Vector3(side * 0.5, 1.87, z + 0.42), 0.018, iron)
	# Dyed cloth drying on an arm beside the window, out of the walkway.
	b.beam(Vector3(-0.98, 1.86, z + 0.01), Vector3(-0.98, 1.86, z + 0.36), 0.03, oak)
	var hang := 0.06
	for id: String in ["saffron", "kingfisher", "madder"]:
		b.box(Vector3(0.012, 0.62, 0.1), Vector3(-0.98, 1.54, z + hang), Pbr.material("linen", Color(COLOURS[id])), Vector3(0, 0, 3.0 * (hang * 10.0 - 2.0)))
		hang += 0.11
	b.commit(self, "Window")


func _build_figure(display: String, back: Vector2) -> void:
	# CharacterView keeps itself on its tile, so it rides on a holder offset
	# to the wall corner: just off the clothier tile, beside the window.
	# The holder is top level so the window's rotation does not turn it.
	var side := Vector2(-back.y, back.x)
	var spot := Vector2(back) * 0.3 + side * 0.64   # from the tile centre
	var holder := Node3D.new()
	holder.name = "Iven"
	holder.top_level = true
	add_child(holder)
	holder.position = Vector3(spot.x, 0, spot.y)
	figure = CharacterView.new()
	holder.add_child(figure)
	figure.setup(display, false, tile)
	var look := -Vector2(back) * 0.7 - spot   # toward a customer at the window
	figure.rotation.y = atan2(look.x, look.y)
	for c in figure.get_children():
		if c is Label3D:
			(c as Label3D).modulate = Color("f2c96b")   # villagers who trade read gold


func set_millrace(stage: String) -> void:
	millrace_stage = stage
	if _stray == null:
		_build_millrace()
	_stray.visible = stage == "open" or stage == "found"
	_mended.visible = stage == "done"


func _build_millrace() -> void:
	var z := -WALL
	var blue := Pbr.plain(Color(COLOURS.kingfisher), 0.5, 0.0, 0.3)
	var b := Pbr.Batch.new()
	# From the foot of the drying blue length, down the wall and off along the
	# ground toward the river: one thread, unpicked, never cut.
	var path: Array[Vector3] = [Vector3(-0.98, 1.24, z + 0.18), Vector3(-0.96, 0.72, z + 0.24), Vector3(-0.93, 0.02, z + 0.33), Vector3(-1.2, 0.01, z + 0.62), Vector3(-1.45, 0.01, z + 0.78)]
	for i in path.size() - 1:
		b.beam(path[i], path[i + 1], 0.008, blue)
	_stray = Node3D.new()
	_stray.name = "StrayThread"
	add_child(_stray)
	b.commit(_stray, "StrayThread", false)
	var m := Pbr.Batch.new()
	var cloth := Pbr.material("linen", Color(COLOURS.kingfisher))
	for k in 13:
		var x := -0.48 + k * 0.08
		m.beam(Vector3(x, 0.93, z + 0.262), Vector3(x + 0.01, 0.86 - (k % 3) * 0.012, z + 0.265), 0.008, blue)
	m.beam(Vector3(-0.98, 1.86, z + 0.34), Vector3(-0.98, 1.86, z + 0.48), 0.026, Pbr.material("timber", Color(0.62, 0.46, 0.32)))   # a peg added to the arm
	m.box(Vector3(0.012, 0.6, 0.1), Vector3(-0.98, 1.55, z + 0.41), cloth, Vector3(0, 0, 2.0))
	_mended = Node3D.new()
	_mended.name = "MendedThread"
	add_child(_mended)
	m.commit(_mended, "MendedThread", false)


func set_hovered(on: bool) -> void:
	_glint.visible = on


func aim_point() -> Vector3:
	return global_position + global_basis.z * -0.42 + Vector3.UP * 1.1
