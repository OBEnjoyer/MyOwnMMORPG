extends Control
## Animated hit splashes pinned to whoever took the blow. Fed only with
## confirmed server contacts (the encounter panel's impact signal); draws
## nothing on its own. Each splash pops in, settles, rises and fades.
## Rapid hits on one target fan out and push older splashes upward.
## Contacts in other villagers' fights show smaller and fainter.

const AbilityIcon := preload("res://scripts/combat/ability_icon.gd")

const LIFE := 1.2
const POP := 0.14
const MAX_PER_TARGET := 5
const OBSERVED := 0.72   # scale of a splash in someone else's fight
## Fan offsets for hits landing close together on one target.
const FAN := [Vector2(0, 0), Vector2(-30, -10), Vector2(30, -10), Vector2(0, -26)]
const STYLES := {
	"quick": {"fill": Color("f6c55f"), "edge": Color("3b2306"), "points": 9, "spike": 0.30, "size": 30.0},
	"power": {"fill": Color("f07a45"), "edge": Color("3a0d03"), "points": 11, "spike": 0.42, "size": 40.0},
	"spark": {"fill": Color("a6d4ff"), "edge": Color("0f2550"), "points": 6, "spike": 0.55, "size": 34.0},
	"hurt": {"fill": Color("d8384a"), "edge": Color("2b0409"), "points": 0, "spike": 0.0, "size": 30.0},
	"ward": {"fill": Color("6fd6c4"), "edge": Color("0b3530"), "points": 0, "spike": 0.0, "size": 34.0},
}

var camera: Camera3D
## anchor.call(info) -> Vector3 world point, or null when the target is gone.
var anchor: Callable
var _live: Array = []
var _seen := {}   # "tick|index" already shown on this connection


func _ready() -> void:
	name = "HitSplats"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)


## Drop every splash (disconnect: effects of the old connection end).
func clear() -> void:
	_live.clear()
	_seen.clear()
	queue_redraw()


func live_count(target_key: String = "") -> int:
	return _live.filter(func(s: Dictionary) -> bool: return target_key == "" or s.key == target_key).size()


## Which body a contact lands on: the creature, or the villager it hit.
static func target_key(info: Dictionary) -> String:
	return "player:" + str(info.get("player", "")) if info.get("kind") in ["hurt", "ward"] else "creature:" + str(info.get("monster_id", ""))


func add_impact(info: Dictionary) -> void:
	if not STYLES.has(info.get("kind", "")):
		return
	var seen := "%d|%d" % [int(info.get("tick", -1)), int(info.get("index", -1))]
	if _seen.has(seen):
		return   # the same confirmed contact never floats twice
	_seen[seen] = true
	if _seen.size() > 128:
		_seen.erase(_seen.keys()[0])
	var key := target_key(info)
	var mine := _live.filter(func(s: Dictionary) -> bool: return s.key == key)
	for s: Dictionary in mine:
		s.lift += 20.0   # older hits on this target make room
	if mine.size() >= MAX_PER_TARGET:
		_live.erase(mine[0])
	var fresh := mine.filter(func(s: Dictionary) -> bool: return s.age < 0.45).size()
	var point: Variant = anchor.call(info) if anchor.is_valid() else null
	_live.append({"info": info, "key": key, "age": 0.0, "slot": fresh % FAN.size(), "lift": 0.0, "point": point})
	queue_redraw()


func _process(delta: float) -> void:
	if _live.is_empty():
		return
	for s: Dictionary in _live:
		s.age += delta
	_live = _live.filter(func(s: Dictionary) -> bool: return s.age < LIFE)
	queue_redraw()


## Where a splash sits on screen at its age, or null when its target is
## off screen or gone.
func screen_point(s: Dictionary) -> Variant:
	if camera == null or not anchor.is_valid():
		return null
	var p: Variant = anchor.call(s.info)
	if p == null:
		p = s.get("point")   # the target left (finishing blow): stay where it was
	else:
		s.point = p
	if p == null or camera.is_position_behind(p):
		return null
	var rise := 34.0 * ease(clampf(s.age / LIFE, 0.0, 1.0), 0.5)
	return camera.unproject_position(p) + FAN[s.slot] + Vector2(0, -rise - s.lift)


## The words on a splash: the confirmed HP lost, the blocked pulse for a
## Ward, with a closing word on a finishing contact.
static func label(i: Dictionary) -> String:
	var n := int(i.get("absorbed", 0)) if i.kind == "ward" else int(i.get("amount", 0))
	if i.get("final", false):
		return "%d  Felled" % n if i.kind != "hurt" else "%d  Down" % n
	return str(n)


func _draw() -> void:
	var font := ThemeDB.fallback_font
	for s: Dictionary in _live:
		var at: Variant = screen_point(s)
		if at == null:
			continue
		var i: Dictionary = s.info
		var t: float = s.age
		var grow := lerpf(0.55, 1.18, t / POP) if t < POP else lerpf(1.18, 1.0, clampf((t - POP) / 0.12, 0.0, 1.0))
		var own: bool = i.get("mine", false)
		var size_k := 1.0 if own else OBSERVED
		var alpha := clampf((LIFE - t) / 0.35, 0.0, 1.0) * (1.0 if own else 0.75)
		var st: Dictionary = STYLES[i.kind]
		var is_final: bool = i.get("final", false)
		var r: float = st.size * grow * size_k * (1.15 if is_final else 1.0)
		var fill: Color = st.fill
		var edge: Color = st.edge
		fill.a = alpha
		edge.a = alpha
		match i.kind:
			"hurt":
				_blot(at, r, fill, edge, t)
			"ward":
				var shape := AbilityIcon.shield_outline(at, r * 1.6)
				draw_colored_polygon(shape, Color(fill, alpha * 0.9))
				var ring := shape.duplicate()
				ring.append(shape[0])
				draw_polyline(ring, edge, 2.5, true)
				draw_arc(at, r * (0.9 + t * 0.9), 0, TAU, 32, Color(fill, alpha * 0.5 * (1.0 - t / LIFE)), 2.0, true)
			_:
				_burst(at, r, st.points, st.spike, t, fill, edge)
		if is_final:
			draw_arc(at, r * (1.1 + t * 0.6), 0, TAU, 36, Color(1, 0.93, 0.7, alpha * 0.8), 3.0, true)
		var text := label(i)
		var fs := int(round((22 if i.kind == "power" or is_final else 18) * size_k))
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pos: Vector2 = at + Vector2(-w * 0.5, fs * 0.36)
		var ink := Color("0b3530") if i.kind == "ward" else Color(1, 0.98, 0.92)
		if i.kind != "ward":
			draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0.05, 0.03, 0.02, alpha))
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(ink, alpha))
		if int(i.get("healed", 0)) > 0:
			_chip(font, at + Vector2(r * 0.9, -r * 0.6), "+%d" % int(i.healed), Color(0.6, 1.0, 0.65, alpha), alpha)
		if i.kind == "hurt" and int(i.get("absorbed", 0)) > 0:
			_chip(font, at + Vector2(r * 0.8, r * 0.95), "-%d" % int(i.absorbed), Color(0.78, 0.86, 0.84, alpha), alpha)


## A small outlined note beside a splash: health mended, or damage your
## protection took off before it landed.
func _chip(font: Font, at: Vector2, text: String, ink: Color, alpha: float) -> void:
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0.02, 0.06, 0.05, alpha))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ink)


## A star-like burst whose spikes swing a little as it settles.
func _burst(at: Vector2, r: float, points: int, spike: float, t: float, fill: Color, edge: Color) -> void:
	var pts := PackedVector2Array()
	var turn := 0.25 * (1.0 - clampf(t / 0.3, 0.0, 1.0))
	for k: int in points * 2:
		var a := TAU * k / float(points * 2) + turn
		var rr := r if k % 2 == 0 else r * (1.0 - spike)
		pts.append(at + Vector2(cos(a), sin(a) * 0.82) * rr)
	draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	draw_polyline(pts, edge, 2.5, true)


## A rounded blot with a falling drip for damage a villager took.
func _blot(at: Vector2, r: float, fill: Color, edge: Color, t: float) -> void:
	var pts := PackedVector2Array()
	for k: int in 20:
		var a := TAU * k / 20.0
		var wob := 1.0 + 0.08 * sin(a * 3.0 + 1.3)
		pts.append(at + Vector2(cos(a), sin(a) * 0.86) * r * wob)
	draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	draw_polyline(pts, edge, 2.5, true)
	draw_circle(at + Vector2(r * 0.55, r * 0.7 + 18.0 * t), r * 0.16, fill)
