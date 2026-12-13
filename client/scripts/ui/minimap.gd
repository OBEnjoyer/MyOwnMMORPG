class_name Minimap
extends Control
## Round, north-up terrain map centred on the local player. The terrain image
## is painted by WorldBuilder from the same splat, heights, buildings and
## trees as the 3D scene; markers come from server state. Click to walk,
## wheel to zoom. Friends are green, other villagers pale blue.

signal tile_clicked(tile: Vector2i)

const DIAMETER := 216.0
const RING := 7.0
const MIN_RADIUS := 9.0
const MAX_RADIUS := 30.0
const FRIEND := Color("6fe07a")
const PEER := Color("a9d8ff")
const SELF := Color("f2c45a")

var state: WorldState
var path_tiles := {}            # kept for callers; the terrain image shows paths
var route: Array[Vector2i] = []
var friends: PackedStringArray = []
var view_radius := 16.0         # metres from centre to rim
var center := Vector2(10, 8)    # world x/z at the middle of the map

var _terrain: TextureRect
var _markers: Control
var _material: ShaderMaterial


func _init() -> void:
	custom_minimum_size = Vector2(DIAMETER, DIAMETER)
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tooltip_text = "Click to walk there. Wheel to zoom."
	_material = ShaderMaterial.new()
	_material.shader = load("res://shaders/minimap.gdshader")
	_terrain = TextureRect.new()
	_terrain.name = "Terrain"
	_terrain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_terrain.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_terrain.stretch_mode = TextureRect.STRETCH_SCALE
	_terrain.material = _material
	add_child(_terrain)
	_markers = Control.new()
	_markers.name = "Markers"
	_markers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_markers.draw.connect(_draw_markers)
	add_child(_markers)


func _ready() -> void:
	_layout()
	resized.connect(_layout)


func _layout() -> void:
	var inner := Rect2(Vector2.ONE * RING, size - Vector2.ONE * RING * 2.0)
	_terrain.position = inner.position
	_terrain.size = inner.size
	_markers.position = Vector2.ZERO
	_markers.size = size


func set_friends(names: Array) -> void:
	friends = PackedStringArray(names)


func zoom(steps: float) -> void:
	view_radius = clampf(view_radius * pow(1.15, steps), MIN_RADIUS, MAX_RADIUS)


## Pixels per metre at the current zoom.
func scale_px() -> float:
	return (size.x * 0.5 - RING) / view_radius


func world_to_map(p: Vector2) -> Vector2:
	return size * 0.5 + (p - center) * scale_px()


func map_to_world(p: Vector2) -> Vector2:
	return center + (p - size * 0.5) / scale_px()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				if (mb.position - size * 0.5).length() <= size.x * 0.5 - RING:
					var w := map_to_world(mb.position)
					var t := Vector2i(roundi(w.x), roundi(w.y))
					if Grid.in_bounds(t):
						tile_clicked.emit(t)
				accept_event()
			MOUSE_BUTTON_WHEEL_UP:
				zoom(-1.0)
				accept_event()
			MOUSE_BUTTON_WHEEL_DOWN:
				zoom(1.0)
				accept_event()


func _process(delta: float) -> void:
	var goal := center
	if state != null and state.has_state and state.players.has(state.you):
		var me: Dictionary = state.players[state.you]
		goal = Vector2(me.x, me.y)
	center = center.lerp(goal, clampf(delta * 6.0, 0.0, 1.0))
	if WorldBuilder.map_texture != null and _terrain.texture != WorldBuilder.map_texture:
		_terrain.texture = WorldBuilder.map_texture
	var b: Rect2 = WorldBuilder.map_bounds
	if b.size.x > 0.0:
		_material.set_shader_parameter("center_uv", (center - b.position) / b.size)
		_material.set_shader_parameter("radius_uv", Vector2(view_radius, view_radius) / b.size)
	_markers.queue_redraw()
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := size.x * 0.5
	draw_circle(c, r, Color(0.06, 0.05, 0.035, 0.95), true, -1.0, true)


func _visible_at(p: Vector2, margin: float = 3.0) -> bool:
	return (p - size * 0.5).length() <= size.x * 0.5 - RING - margin


func _draw_markers() -> void:
	var m := _markers
	var c := size * 0.5
	var r := size.x * 0.5
	var px := scale_px()
	# planned route
	for i in route.size():
		var p := world_to_map(Vector2(route[i]))
		if _visible_at(p):
			m.draw_circle(p, 1.6 if i < route.size() - 1 else 3.0, Color(1, 0.9, 0.55, 0.95), true, -1.0, true)
	if state != null and state.has_state:
		for nid: String in state.nodes:
			var n: Dictionary = state.nodes[nid]
			var p := world_to_map(Vector2(n.x, n.y))
			if not _visible_at(p):
				continue
			var a := 1.0 if n.ready else 0.45
			var s := clampf(px * 0.45, 3.0, 6.0)
			if n.kind == "tree":
				var tri := PackedVector2Array([p + Vector2(0, -s), p + Vector2(s * 0.9, s * 0.75), p + Vector2(-s * 0.9, s * 0.75)])
				m.draw_colored_polygon(tri, Color(0.16, 0.42, 0.18, a))
				m.draw_polyline(tri + PackedVector2Array([tri[0]]), Color(0.9, 1.0, 0.8, 0.8 * a), 1.0, true)
			else:
				var dia := PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0)])
				m.draw_colored_polygon(dia, Color(0.62, 0.6, 0.56, a))
				m.draw_polyline(dia + PackedVector2Array([dia[0]]), Color(0.2, 0.18, 0.16, a), 1.0, true)
				if n.ready:
					m.draw_circle(p, s * 0.35, Color("e08a3c"), true, -1.0, true)
		for aid: String in state.activities:
			var act: Dictionary = state.activities[aid]
			var p := world_to_map(Vector2(act.x, act.y))
			if not _visible_at(p):
				continue
			var fishing: bool = act.get("skill", "") == "fishing"
			m.draw_circle(p, 4.0, Color(0.1, 0.12, 0.1, 0.8), true, -1.0, true)
			m.draw_circle(p, 3.0, Color("7fc4e8") if fishing else Color("9ccc5a"), true, -1.0, true)
		for pname: String in state.players:
			var pl: Dictionary = state.players[pname]
			var p := world_to_map(Vector2(pl.x, pl.y))
			if pname == state.you or not _visible_at(p):
				continue
			var col := FRIEND if pname in friends else PEER
			m.draw_circle(p, 4.2, Color(0.05, 0.05, 0.05, 0.85), true, -1.0, true)
			m.draw_circle(p, 3.1, col, true, -1.0, true)
	# local player arrow-free dot with a soft halo, always at the centre
	m.draw_circle(c, 7.0, Color(1, 0.85, 0.4, 0.22), true, -1.0, true)
	m.draw_circle(c, 4.6, Color(0.08, 0.06, 0.04), true, -1.0, true)
	m.draw_circle(c, 3.4, SELF, true, -1.0, true)
	# soft inner shade so markers near the edge stay readable against terrain
	for i in 4:
		m.draw_arc(c, r - RING - 1.5 - i * 2.0, 0, TAU, 96, Color(0.03, 0.02, 0.01, 0.22 - i * 0.05), 2.0, true)
	# rim: dark bevel, gold ring, compass ticks, north mark
	m.draw_arc(c, r - RING * 0.5, 0, TAU, 96, Color("2a2015"), RING, true)
	for i in 8:
		var a := float(i) / 8.0 * TAU
		var d := Vector2(sin(a), -cos(a))
		var long := i % 2 == 0
		m.draw_line(c + d * (r - RING + 0.5), c + d * (r - RING + (4.5 if long else 2.5)), Color("c9a25a") if long else Color("8a6a3a"), 1.4, true)
	m.draw_arc(c, r - RING + 0.5, 0, TAU, 96, Color("c9a25a"), 1.6, true)
	m.draw_arc(c, r - 0.8, 0, TAU, 96, Color("8a6a3a"), 1.4, true)
	var top := c + Vector2(0, -r + RING * 0.5)
	m.draw_colored_polygon(PackedVector2Array([top + Vector2(0, -5), top + Vector2(5, 4), top + Vector2(-5, 4)]), Color("e8c77a"))
	m.draw_string(get_theme_default_font(), top + Vector2(-4, 17), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("f6ead2"))
