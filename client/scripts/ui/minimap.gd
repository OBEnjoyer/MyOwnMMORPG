class_name Minimap
extends Control
## Top-down map of the playable grid drawn from server state. Click to walk.

signal tile_clicked(tile: Vector2i)

const CELL := 10.0

var state: WorldState
var path_tiles := {}
var route: Array[Vector2i] = []


func _init() -> void:
	custom_minimum_size = Vector2(Grid.WIDTH, Grid.HEIGHT) * CELL
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tooltip_text = "Click the map to walk there"


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var t := Vector2i(int(event.position.x / CELL), int(event.position.y / CELL))
		if Grid.in_bounds(t):
			tile_clicked.emit(t)
		accept_event()


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	for x in Grid.WIDTH:
		for y in Grid.HEIGHT:
			var t := Vector2i(x, y)
			var col := Color("7fb257") if (x + y) % 2 == 0 else Color("78ab51")
			if path_tiles.has(t):
				col = Color("d2b78a")
			if Grid.is_river(t):
				col = Color("4f9fb0")
			elif t == Grid.BRIDGE:
				col = Color("a7774a")
			draw_rect(Rect2(Vector2(x, y) * CELL, Vector2.ONE * CELL), col)
	for i in Grid.HOUSES.size():
		var r: Rect2i = Grid.HOUSES[i]
		var rr := Rect2(Vector2(r.position) * CELL + Vector2(1, 1), Vector2(r.size) * CELL - Vector2(2, 2))
		draw_rect(rr, Palette.ROOF_TEAL if i == 0 else Palette.ROOF_TERRACOTTA)
		draw_rect(rr, Color(0, 0, 0, 0.35), false, 1.0)
	for i in route.size():
		draw_circle((Vector2(route[i]) + Vector2(0.5, 0.5)) * CELL, 1.6 if i < route.size() - 1 else 2.6, Color(1, 0.88, 0.5, 0.9))
	if state == null or not state.has_state:
		return
	for nid: String in state.nodes:
		var n: Dictionary = state.nodes[nid]
		var c := (Vector2(n.x, n.y) + Vector2(0.5, 0.5)) * CELL
		var alpha := 1.0 if n.ready else 0.4
		if n.kind == "tree":
			var tri := PackedVector2Array([c + Vector2(0, -4.5), c + Vector2(4, 3.5), c + Vector2(-4, 3.5)])
			draw_colored_polygon(tri, Color(0.2, 0.5, 0.22, alpha))
			if not n.ready:
				draw_polyline(tri + PackedVector2Array([tri[0]]), Color(0.1, 0.25, 0.1), 1.0)
		else:
			var dia := PackedVector2Array([c + Vector2(0, -4), c + Vector2(4, 0), c + Vector2(0, 4), c + Vector2(-4, 0)])
			draw_colored_polygon(dia, Color(0.55, 0.53, 0.5, alpha))
			if n.ready:
				draw_circle(c, 1.5, Palette.ORE)
	for pname: String in state.players:
		var p: Dictionary = state.players[pname]
		var c := (Vector2(p.x, p.y) + Vector2(0.5, 0.5)) * CELL
		if pname == state.you:
			draw_circle(c, 4.2, Color.WHITE)
			draw_circle(c, 3.0, Color("e0a43a"))
		else:
			draw_circle(c, 3.0, Color("2a2a2a"))
			draw_circle(c, 2.2, Color("9fd3ff"))
	draw_rect(Rect2(Vector2.ZERO, Vector2(Grid.WIDTH, Grid.HEIGHT) * CELL), Color("c9a25a"), false, 1.5)
