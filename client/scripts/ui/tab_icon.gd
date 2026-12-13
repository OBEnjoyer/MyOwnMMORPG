class_name TabIcon
extends Control
## Original vector icons for the side panel tabs: a buckled satchel, a
## breastplate, rising skill bars with a spark and a sealed scroll. Each has a
## distinct silhouette so the tab reads without colour, and every icon is
## drawn in code at any size (no bitmap assets, nothing borrowed).

const KINDS := ["bag", "gear", "skills", "quests", "chevron_up", "chevron_down", "warning"]

const LEATHER := Color("8a5a34")
const LEATHER_DARK := Color("5a3a22")
const BRASS := Color("e2b664")
const STEEL := Color("b9c3c8")
const STEEL_DARK := Color("6d7880")
const PARCHMENT := Color("eedcb0")
const PARCHMENT_DARK := Color("b89a66")
const SEAL := Color("b8453a")
## The kingfisher blue of the repaired bell pull and the dyer's linen.
const KINGFISHER := Color("2f8fc4")
const OUTLINE := Color(0.06, 0.04, 0.03, 0.9)

var kind := "bag":
	set(v):
		kind = v
		queue_redraw()
## Draws the icon dimmer when its tab is not selected.
var dim := false:
	set(v):
		dim = v
		queue_redraw()


func _init(p_kind: String = "bag", p_size: float = 28.0) -> void:
	kind = p_kind
	custom_minimum_size = Vector2(p_size, p_size)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := size * 0.5
	match kind:
		"bag":
			_bag(c, s)
		"gear":
			_gear(c, s)
		"skills":
			_skills(c, s)
		"quests":
			_quests(c, s)
		"warning":
			# a pale triangle with a dark bar and dot: a shape, not just a colour
			var tri := PackedVector2Array([c + Vector2(0, -s * 0.4), c + Vector2(s * 0.42, s * 0.34), c + Vector2(-s * 0.42, s * 0.34)])
			draw_colored_polygon(tri, _tint(Color("f6d48a")))
			draw_polyline(tri + PackedVector2Array([tri[0]]), _tint(OUTLINE), maxf(1.4, s * 0.06), true)
			draw_line(c + Vector2(0, -s * 0.16), c + Vector2(0, s * 0.1), _tint(OUTLINE), maxf(2.0, s * 0.11), true)
			draw_circle(c + Vector2(0, s * 0.22), maxf(1.2, s * 0.06), _tint(OUTLINE), true, -1.0, true)
		"chevron_up", "chevron_down":
			var d := -1.0 if kind == "chevron_up" else 1.0
			var pts := PackedVector2Array([c + Vector2(-s * 0.28, -s * 0.12 * d), c + Vector2(0, s * 0.14 * d), c + Vector2(s * 0.28, -s * 0.12 * d)])
			draw_polyline(pts, _tint(Hud.INK), maxf(2.0, s * 0.1), true)
		_:
			draw_circle(c, s * 0.15, _tint(Hud.INK_DIM), true, -1.0, true)


func _tint(col: Color) -> Color:
	if not dim:
		return col
	var g := col.lerp(Color(col.get_luminance(), col.get_luminance(), col.get_luminance(), col.a), 0.45)
	return Color(g.r * 0.78, g.g * 0.78, g.b * 0.78, col.a)


func _poly(pts: PackedVector2Array, fill: Color, line: Color = OUTLINE, width: float = 1.5) -> void:
	draw_colored_polygon(pts, _tint(fill))
	draw_polyline(pts + PackedVector2Array([pts[0]]), _tint(line), width, true)


## A soft, rounded satchel: body, fold-over flap with stitching, brass clasp
## and a short carrying strap.
func _bag(c: Vector2, s: float) -> void:
	var body := PackedVector2Array()
	var w := s * 0.4
	var top := c.y - s * 0.12
	var bottom := c.y + s * 0.36
	body.append(Vector2(c.x - w, top))
	body.append(Vector2(c.x + w, top))
	for i in 9:   # rounded base
		var a := float(i) / 8.0 * PI
		body.append(Vector2(c.x + cos(a) * w, bottom - s * 0.1 + sin(a) * s * 0.1))
	_poly(body, LEATHER, OUTLINE, maxf(1.2, s * 0.05))
	draw_arc(c + Vector2(0, -s * 0.18), s * 0.2, PI, TAU, 14, _tint(LEATHER_DARK), maxf(1.6, s * 0.07), true)
	# worn, lighter leather where the satchel rubs the hip
	draw_arc(Vector2(c.x, bottom - s * 0.1), w * 0.92, deg_to_rad(30), deg_to_rad(80), 8, _tint(Color(0.78, 0.55, 0.35, 0.7)), maxf(1.0, s * 0.04), true)
	var flap := PackedVector2Array([Vector2(c.x - w - s * 0.02, top), Vector2(c.x + w + s * 0.02, top), Vector2(c.x + w * 0.7, c.y + s * 0.12), Vector2(c.x, c.y + s * 0.18), Vector2(c.x - w * 0.7, c.y + s * 0.12)])
	_poly(flap, LEATHER.lightened(0.12), OUTLINE, maxf(1.2, s * 0.05))
	for i in 5:
		var t := float(i) / 4.0
		var p := Vector2(lerpf(c.x - w * 0.62, c.x + w * 0.62, t), top + s * 0.06)
		draw_line(p, p + Vector2(s * 0.05, 0), _tint(PARCHMENT_DARK), maxf(1.0, s * 0.03))
	draw_circle(Vector2(c.x, c.y + s * 0.15), s * 0.07, _tint(BRASS), true, -1.0, true)
	draw_circle(Vector2(c.x, c.y + s * 0.15), s * 0.07, _tint(OUTLINE), false, maxf(1.0, s * 0.03), true)


## A breastplate with shoulder guards, a centre ridge and a belt.
func _gear(c: Vector2, s: float) -> void:
	var plate := PackedVector2Array([
		c + Vector2(-s * 0.2, -s * 0.34), c + Vector2(-s * 0.06, -s * 0.24), c + Vector2(s * 0.06, -s * 0.24), c + Vector2(s * 0.2, -s * 0.34),
		c + Vector2(s * 0.3, -s * 0.18), c + Vector2(s * 0.26, s * 0.3), c + Vector2(0, s * 0.38), c + Vector2(-s * 0.26, s * 0.3), c + Vector2(-s * 0.3, -s * 0.18)])
	_poly(plate, STEEL, OUTLINE, maxf(1.2, s * 0.05))
	for side in [-1.0, 1.0]:
		var pauldron := PackedVector2Array([c + Vector2(side * s * 0.2, -s * 0.36), c + Vector2(side * s * 0.42, -s * 0.24), c + Vector2(side * s * 0.4, -s * 0.06), c + Vector2(side * s * 0.29, -s * 0.12)])
		_poly(pauldron, STEEL_DARK, OUTLINE, maxf(1.0, s * 0.04))
	draw_line(c + Vector2(0, -s * 0.2), c + Vector2(0, s * 0.3), _tint(STEEL_DARK), maxf(1.4, s * 0.05), true)
	draw_rect(Rect2(c + Vector2(-s * 0.27, s * 0.1), Vector2(s * 0.54, s * 0.08)), _tint(LEATHER_DARK))
	draw_rect(Rect2(c + Vector2(-s * 0.05, s * 0.09), Vector2(s * 0.1, s * 0.1)), _tint(BRASS))
	# hammered brass rivets at the shoulders and a bright scuff where a strap rubs
	for side in [-1.0, 1.0]:
		draw_circle(c + Vector2(side * s * 0.33, -s * 0.2), maxf(1.0, s * 0.035), _tint(BRASS), true, -1.0, true)
		draw_circle(c + Vector2(side * s * 0.2, s * 0.24), maxf(1.0, s * 0.03), _tint(BRASS), true, -1.0, true)
	draw_line(c + Vector2(-s * 0.2, -s * 0.12), c + Vector2(-s * 0.08, -s * 0.02), _tint(Color(1, 1, 1, 0.55)), maxf(1.0, s * 0.03), true)


## Three rising bars under a four-point spark: steady, independent progress.
func _skills(c: Vector2, s: float) -> void:
	var base := c.y + s * 0.36
	var heights := [0.24, 0.4, 0.56]
	var colors := [Color("7fb069"), Color("6fb0d8"), BRASS]
	for i in 3:
		var x := c.x - s * 0.34 + i * s * 0.24
		var r := Rect2(Vector2(x, base - s * heights[i]), Vector2(s * 0.18, s * heights[i]))
		draw_rect(r, _tint(colors[i]))
		draw_rect(r, _tint(OUTLINE), false, maxf(1.0, s * 0.04))
	var p := c + Vector2(-s * 0.2, -s * 0.24)
	var k := s * 0.14
	var star := PackedVector2Array([p + Vector2(0, -k), p + Vector2(k * 0.28, -k * 0.28), p + Vector2(k, 0), p + Vector2(k * 0.28, k * 0.28),
		p + Vector2(0, k), p + Vector2(-k * 0.28, k * 0.28), p + Vector2(-k, 0), p + Vector2(-k * 0.28, -k * 0.28)])
	draw_colored_polygon(star, _tint(Color("fff1c4")))


## A parchment sheet curled at both ends, a water stain from the landing,
## written lines and a blue cord tied round it like the repaired bell pull.
func _quests(c: Vector2, s: float) -> void:
	var sheet := Rect2(c + Vector2(-s * 0.26, -s * 0.3), Vector2(s * 0.52, s * 0.6))
	draw_rect(sheet, _tint(PARCHMENT))
	draw_circle(c + Vector2(-s * 0.12, s * 0.12), s * 0.11, _tint(Color(0.72, 0.6, 0.38, 0.35)), true, -1.0, true)
	draw_rect(sheet, _tint(OUTLINE), false, maxf(1.2, s * 0.05))
	for y in [-0.3, 0.3]:
		var roll := Rect2(c + Vector2(-s * 0.34, s * y - s * 0.07), Vector2(s * 0.68, s * 0.14))
		draw_rect(roll, _tint(PARCHMENT_DARK))
		draw_rect(roll, _tint(OUTLINE), false, maxf(1.0, s * 0.04))
	for i in 3:
		var y := c.y - s * 0.14 + i * s * 0.09
		draw_line(Vector2(c.x - s * 0.17, y), Vector2(c.x + (0.17 if i < 2 else 0.02) * s, y), _tint(Color("7a6040")), maxf(1.0, s * 0.035))
	# the cord: across the sheet, then a short knot and two loose ends
	var cord := _tint(KINGFISHER)
	var w := maxf(1.6, s * 0.06)
	draw_line(c + Vector2(-s * 0.26, s * 0.14), c + Vector2(s * 0.26, s * 0.14), cord, w, true)
	draw_circle(c + Vector2(s * 0.1, s * 0.14), s * 0.06, cord, true, -1.0, true)
	draw_line(c + Vector2(s * 0.1, s * 0.16), c + Vector2(s * 0.04, s * 0.3), cord, w * 0.8, true)
	draw_line(c + Vector2(s * 0.1, s * 0.16), c + Vector2(s * 0.18, s * 0.29), cord, w * 0.8, true)
	draw_circle(c + Vector2(s * 0.1, s * 0.14), s * 0.06, _tint(OUTLINE), false, maxf(1.0, s * 0.025), true)
