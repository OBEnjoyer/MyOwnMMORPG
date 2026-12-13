extends Control
## Animated hit splashes pinned to whoever took the blow. Fed only with
## confirmed server contacts (the encounter panel's impact signal); draws
## nothing on its own. Each splash opens (70 ms), holds its digits steady
## (about 450 ms), then lifts and fades (200 ms). layout() measures every
## splash (shape, number and chips) and moves a later one into its own lane
## until no two bounds touch, even when two targets project to one point;
## a displaced splash draws a leader back to its own target. Contacts in
## other villagers' fights show smaller and fainter. Text never drops below
## MIN_TEXT_PX on screen. Names, speech and reward labels over the field
## (Label3D) count as taken space, so a mark never covers them.

const MIN_SCALE := 0.35   # about a 560 x 315 window; smaller ones stop growing
const AbilityIcon := preload("res://scripts/combat/ability_icon.gd")

const OPEN := 0.07
const HOLD := 0.52    # digits stay steady until here
const LIFE := 0.72
const MAX_PER_TARGET := 5
const OBSERVED := 0.72   # scale of a splash in someone else's fight
const MIN_TEXT_PX := 14.0
const MIN_OBSERVED_PX := 12.0
const LANE_STEP := 3.0
const GAP := 3.0         # clear space kept between two splashes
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
## No pop, spin or lift: splashes appear in place and fade.
var low_motion := false
var _live: Array = []
var _seen := {}   # "tick|index" already shown on this connection
## Treat visible Label3D text (names, speech, rewards) as taken space.
var avoid_labels := true
var _labels: Array = []
var _label_scan := 0.0


func _ready() -> void:
	name = "HitSplats"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)


## Drop every splash (disconnect: effects of the old connection end).
func clear() -> void:
	_live.clear()
	_seen.clear()
	queue_redraw()


func live_count(target: String = "") -> int:
	return _live.filter(func(s: Dictionary) -> bool: return target == "" or s.key == target).size()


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
	if _live.is_empty():
		_scan_labels()   # then every half second while any splash lives
	var key := target_key(info)
	var mine := _live.filter(func(s: Dictionary) -> bool: return s.key == key)
	if mine.size() >= MAX_PER_TARGET:
		_live.erase(mine[0])
	var point: Variant = anchor.call(info) if anchor.is_valid() else null
	# Wait for the body's contact frame (info.contact, from CombatMotion), and
	# never show a later contact of the same tick before an earlier one.
	var wait := float(info.get("contact", 0.0))
	if not _live.is_empty() and _live[-1].info.get("tick") == info.get("tick"):
		wait = maxf(wait, -float(_live[-1].age))
	_live.append({"info": info, "key": key, "age": -wait, "point": point, "shift": Vector2.ZERO})
	queue_redraw()


func _process(delta: float) -> void:
	if _live.is_empty():
		return
	_label_scan -= delta
	if _label_scan <= 0.0:
		_scan_labels()
	for s: Dictionary in _live:
		s.age += delta
	_live = _live.filter(func(s: Dictionary) -> bool: return s.age < LIFE)
	queue_redraw()


## Canvas units to real screen pixels (window stretch and UI scale).
func screen_scale() -> float:
	if not is_inside_tree():
		return 1.0
	# Floor at MIN_SCALE: a window too small to play (the 64 px headless
	# default) must not grow controls and text past the screen.
	return maxf(MIN_SCALE, (get_viewport().get_final_transform() * get_global_transform_with_canvas()).get_scale().y)


## The target's point on screen, or null when it is behind the camera.
## A target that has left (a finishing blow) keeps its last point.
func anchor_point(s: Dictionary) -> Variant:
	if camera == null:
		return null
	var p: Variant = anchor.call(s.info) if anchor.is_valid() else null
	if p == null:
		p = s.get("point")
	else:
		s.point = p
	if p == null or camera.is_position_behind(p):
		return null
	return camera.unproject_position(p)


## Every visible splash this frame, oldest first: {s, anchor, center, rect,
## geo}. rect is the measured bounds of shape, number and chips; no two
## rects intersect. A later splash moves outward from the other targets
## (or up, for its own target) in LANE_STEP increments until it is clear.
func layout() -> Array:
	var rows: Array = []
	var anchors := {}
	for s: Dictionary in _live:
		var a: Variant = anchor_point(s)
		if a != null:
			rows.append({"s": s, "anchor": a})
			if not anchors.has(s.key):
				anchors[s.key] = a
	var labels := label_rects()
	var view := Rect2(Vector2.ZERO, size)
	var placed: Array[Rect2] = []
	var k := screen_scale()
	for row: Dictionary in rows:
		var s: Dictionary = row.s
		var geo := geometry(s.info, k)
		row.geo = geo
		var base: Vector2 = row.anchor + Vector2(0, -_rise(s.age))
		var dir := _lane(s, row.anchor, anchors)
		var rect: Rect2 = geo.rect
		# Field labels are taken space too, but only where the splash still
		# fits on screen: try the lane, its mirror and the reverse, nearest
		# first. Otherwise keep the splash-only lane, which always fits.
		var want: Variant = null
		var taken: Array[Rect2] = placed
		var bound := Rect2()
		if not labels.is_empty() and view.has_area():
			var with_labels: Array[Rect2] = placed.duplicate()
			with_labels.append_array(labels)
			for d: Vector2 in [dir, Vector2(-dir.x, dir.y), Vector2(dir.x, -dir.y), -dir]:
				var w: Variant = _search(rect, base, d, with_labels, view)
				if w != null and (want == null or w.length() < want.length() - 0.01):
					want = w
			if want != null:
				taken = with_labels
				bound = view
		if want == null:
			want = _search(rect, base, dir, placed, Rect2())
		# Snap outward at once; ease back inward only when room opens up.
		if want.length() >= s.shift.length() - 0.5:
			s.shift = want
		else:
			var eased: Vector2 = s.shift.lerp(want, 0.2)
			s.shift = eased if _fits(rect.position + base + eased, rect.size, taken, bound) else s.shift
			if not _fits(rect.position + base + s.shift, rect.size, taken, bound):
				s.shift = want
		row.center = base + s.shift
		row.rect = Rect2(rect.position + row.center, rect.size)
		placed.append(row.rect)
	return rows


## The first shift along d (LANE_STEP increments) where the splash touches
## nothing taken and, given a bound, lies wholly inside it. Without a bound
## the last step is used when nothing clears; with one, null.
func _search(rect: Rect2, base: Vector2, d: Vector2, taken: Array[Rect2], bound: Rect2) -> Variant:
	var w := Vector2.ZERO
	for n: int in 200:
		if _fits(rect.position + base + w, rect.size, taken, bound):
			return w
		w += d * LANE_STEP
	return null if bound.has_area() else w


func _fits(pos: Vector2, size_: Vector2, taken: Array[Rect2], bound: Rect2) -> bool:
	return not _touches(pos, size_, taken) and (not bound.has_area() or bound.encloses(Rect2(pos, size_)))


## Screen rects of the visible field labels (names, speech, rewards).
func label_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if not avoid_labels or camera == null:
		return out
	var view_h := camera.get_viewport().get_visible_rect().size.y
	for l: Variant in _labels:
		if is_instance_valid(l):
			var r := label_rect(camera, l, view_h)
			if r.has_area():
				out.append(r)
	return out


func _scan_labels() -> void:
	_label_scan = 0.5
	_labels = camera.get_tree().root.find_children("*", "Label3D", true, false) if avoid_labels and camera != null and camera.is_inside_tree() else []


## A Label3D's text block in its own units (pixel_size), with outline,
## offset and alignment, as its mesh would be laid out.
static func text_box(l: Label3D) -> AABB:
	var font: Font = l.font if l.font != null else ThemeDB.fallback_font
	var lines := l.text.split("\n")
	var w := 0.0
	for line: String in lines:
		w = maxf(w, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, l.font_size).x)
	var h := lines.size() * font.get_height(l.font_size) + (lines.size() - 1) * l.line_spacing
	var pad := float(l.outline_size) * 0.5
	w += pad * 2.0
	h += pad * 2.0
	var x := -w * 0.5
	if l.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT:
		x = 0.0
	elif l.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		x = -w
	var y := -h * 0.5
	if l.vertical_alignment == VERTICAL_ALIGNMENT_TOP:
		y = -h
	elif l.vertical_alignment == VERTICAL_ALIGNMENT_BOTTOM:
		y = 0.0
	var p := l.pixel_size
	return AABB(Vector3((x + l.offset.x) * p, (y + l.offset.y) * p, 0.0), Vector3(w * p, h * p, 0.0))


## Where a billboard Label3D shows on screen, from its own mesh bounds: a
## fixed-size label keeps its size at any depth, others shrink with it.
## Empty when hidden, faded out or behind the camera.
static func label_rect(cam: Camera3D, l: Label3D, view_h: float) -> Rect2:
	if not l.is_visible_in_tree() or l.text.strip_edges() == "" or l.modulate.a * (1.0 - l.transparency) < 0.05:
		return Rect2()
	var at := l.global_position
	if cam.is_position_behind(at):
		return Rect2()
	# A fixed-size label reports only a placeholder cube, so measure its text.
	var box: AABB = text_box(l) if l.fixed_size else l.get_aabb()
	var k: float
	if cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		k = view_h / cam.size
	else:
		k = view_h / (2.0 * tan(deg_to_rad(cam.fov) * 0.5))
		if not l.fixed_size:
			k /= maxf(-(cam.global_transform.affine_inverse() * at).z, 0.01)
	k *= l.global_transform.basis.get_scale().y
	var centre := cam.unproject_position(at)
	return Rect2(centre + Vector2(box.position.x, -box.end.y) * k, Vector2(box.size.x, box.size.y) * k)


func _touches(pos: Vector2, size_: Vector2, placed: Array[Rect2]) -> bool:
	var r := Rect2(pos, size_).grow(GAP * 0.5)
	for other: Rect2 in placed:
		if r.intersects(other.grow(GAP * 0.5)):
			return true
	return false


## Outward from the nearest other target on screen; if both targets share
## a point, the creature's lane goes up-left and the villager's up-right.
func _lane(s: Dictionary, a: Vector2, anchors: Dictionary) -> Vector2:
	var nearest: Variant = null
	for key: String in anchors:
		if key != s.key and (nearest == null or a.distance_to(anchors[key]) < a.distance_to(nearest)):
			nearest = anchors[key]
	if nearest == null:
		return Vector2.UP
	var away: Vector2 = a - nearest
	if away.length() > 6.0:
		return (away.normalized() + Vector2.UP * 0.35).normalized()
	return Vector2(-1.0, -0.45).normalized() if s.key.begins_with("creature") else Vector2(1.0, -0.45).normalized()


func _rise(age: float) -> float:
	if low_motion:
		return 0.0
	return 6.0 * clampf(age / HOLD, 0.0, 1.0) + 30.0 * ease(clampf((age - HOLD) / (LIFE - HOLD), 0.0, 1.0), 0.6)


## Size and measured bounds of one splash around its centre, for screen
## scale k: {fs, r, text, w, rect}. Shared by layout and drawing.
static func geometry(i: Dictionary, k: float) -> Dictionary:
	var font := ThemeDB.fallback_font
	var own: bool = i.get("mine", false)
	var size_k := 1.0 if own else OBSERVED
	var is_final: bool = i.get("final", false)
	var st: Dictionary = STYLES[i.kind]
	var fs := int(round((22 if i.kind == "power" or is_final else 18) * size_k))
	fs = maxi(fs, ceili((MIN_TEXT_PX if own else MIN_OBSERVED_PX) / k))
	var text := label(i)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var r: float = maxf(st.size * size_k * (1.15 if is_final else 1.0), fs * 1.05)
	var shape: Rect2
	match i.kind:
		"hurt":
			shape = Rect2(-1.08 * r, -0.93 * r, 2.16 * r, 2.0 * r + 16.0)   # the drip falls a little
		"ward":
			shape = Rect2(-0.58 * r, -0.61 * r, 1.16 * r, 1.38 * r)
		_:
			shape = Rect2(-r, -0.82 * r, 2.0 * r, 1.64 * r)
	var bounds := shape.merge(Rect2(-w * 0.5, fs * 0.36 - font.get_ascent(fs), w, font.get_height(fs)))
	var chip := maxi(14, ceili(12.0 / k))
	if int(i.get("healed", 0)) > 0:
		bounds = bounds.merge(Rect2(0.9 * r, -0.6 * r - font.get_ascent(chip), font.get_string_size("+%d" % int(i.healed), HORIZONTAL_ALIGNMENT_LEFT, -1, chip).x, font.get_height(chip)))
	if i.kind == "hurt" and int(i.get("absorbed", 0)) > 0:
		bounds = bounds.merge(Rect2(0.8 * r, 0.95 * r - font.get_ascent(chip), font.get_string_size("-%d" % int(i.absorbed), HORIZONTAL_ALIGNMENT_LEFT, -1, chip).x, font.get_height(chip)))
	var mark := str(i.get("mark", ""))
	if mark != "":
		bounds = bounds.merge(mark_rect(mark, r, chip))
	return {"fs": fs, "r": r, "text": text, "w": w, "rect": bounds, "chip": chip}


## The words on a splash: the confirmed HP lost, the blocked pulse for a
## Ward, with a closing word on a finishing contact.
static func label(i: Dictionary) -> String:
	var n := int(i.get("absorbed", 0)) if i.kind == "ward" else int(i.get("amount", 0))
	if i.get("final", false):
		return "%d  Felled" % n if i.kind != "hurt" else "%d  Down" % n
	return str(n)


func _draw() -> void:
	var font := ThemeDB.fallback_font
	for row: Dictionary in layout():
		var s: Dictionary = row.s
		if s.age < 0.0:
			continue   # waiting for the contact frame
		var i: Dictionary = s.info
		var geo: Dictionary = row.geo
		var at: Vector2 = row.center
		var t: float = s.age
		var grow := 1.0
		if not low_motion:
			grow = lerpf(0.6, 1.0, t / OPEN) if t < OPEN else 1.0
		var own: bool = i.get("mine", false)
		var alpha := clampf((LIFE - t) / (LIFE - HOLD), 0.0, 1.0) * (1.0 if own else 0.75)
		var st: Dictionary = STYLES[i.kind]
		var r: float = geo.r * grow
		var fill: Color = st.fill
		var edge: Color = st.edge
		fill.a = alpha
		edge.a = alpha
		if s.shift.length() > 6.0:
			_leader(at, row.anchor, r, edge, fill)
		match i.kind:
			"hurt":
				_blot(at, r, fill, edge, t)
			"ward":
				var shape := AbilityIcon.shield_outline(at, r * 1.6)
				draw_colored_polygon(shape, Color(fill, alpha * 0.9))
				var ring := shape.duplicate()
				ring.append(shape[0])
				draw_polyline(ring, edge, 2.5, true)
				if not low_motion:
					draw_arc(at, r * (0.9 + t * 0.9), 0, TAU, 32, Color(fill, alpha * 0.5 * (1.0 - t / LIFE)), 2.0, true)
			_:
				_burst(at, r, st.points, st.spike, 0.0 if low_motion else t, fill, edge)
		if i.get("final", false):
			draw_arc(at, r * (1.1 + (0.0 if low_motion else t * 0.6)), 0, TAU, 36, Color(1, 0.93, 0.7, alpha * 0.8), 3.0, true)
		var fs: int = geo.fs
		var pos: Vector2 = at + Vector2(-geo.w * 0.5, fs * 0.36)
		var ink := Color("0b3530") if i.kind == "ward" else Color(1, 0.98, 0.92)
		if i.kind != "ward":
			draw_string_outline(font, pos, geo.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0.05, 0.03, 0.02, alpha))
		draw_string(font, pos, geo.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(ink, alpha))
		if str(i.get("mark", "")) != "":
			_mark(font, at, str(i.mark), geo.r, geo.chip, Color(fill, alpha), Color(edge, alpha), t)
		if int(i.get("healed", 0)) > 0:
			_chip(font, at + Vector2(geo.r * 0.9, -geo.r * 0.6), "+%d" % int(i.healed), geo.chip, Color(0.6, 1.0, 0.65, alpha), alpha)
		if i.kind == "hurt" and int(i.get("absorbed", 0)) > 0:
			_chip(font, at + Vector2(geo.r * 0.8, geo.r * 0.95), "-%d" % int(i.absorbed), geo.chip, Color(0.78, 0.86, 0.84, alpha), alpha)


## A tapered stroke from a displaced splash back to its own target, ending
## in a small ring on the target.
func _leader(at: Vector2, target: Vector2, r: float, edge: Color, fill: Color) -> void:
	var dir := (target - at)
	if dir.length() < r:
		return
	dir = dir.normalized()
	var start := at + dir * r * 0.75
	var side := Vector2(-dir.y, dir.x)
	draw_colored_polygon(PackedVector2Array([start + side * 3.0, start - side * 3.0, target - dir * 3.0]), Color(edge, edge.a * 0.85))
	draw_line(start, target - dir * 3.0, Color(fill, fill.a * 0.9), 1.5, true)
	draw_arc(target, 3.5, 0, TAU, 16, Color(fill, fill.a), 1.5, true)


## A small outlined note beside a splash: health mended, or damage your
## protection took off before it landed.
func _chip(font: Font, at: Vector2, text: String, fs: int, ink: Color, alpha: float) -> void:
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0.02, 0.06, 0.05, alpha))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)


## A star-like burst whose spikes swing a little as it settles. Each kind
## breaks its rim differently (spike count and depth), never hue alone.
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


## A rounded blot with an inward-pointing notch and a falling drip for
## damage a villager took.
func _blot(at: Vector2, r: float, fill: Color, edge: Color, t: float) -> void:
	var pts := PackedVector2Array()
	for k: int in 20:
		var a := TAU * k / 20.0
		var wob := 1.0 + 0.08 * sin(a * 3.0 + 1.3)
		pts.append(at + Vector2(cos(a), sin(a) * 0.86) * r * wob)
	draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	draw_polyline(pts, edge, 2.5, true)
	draw_circle(at + Vector2(r * 0.55, r * 0.7 + 18.0 * minf(t, 0.8)), r * 0.16, fill)


## Where a splash is shown this frame (its laid-out centre), or its target's
## point while it waits; null when off screen. Kept for external checks.
func screen_point(s: Dictionary) -> Variant:
	for row: Dictionary in layout():
		if row.s == s:
			return row.center
	return anchor_point(s)


## Seconds until a confirmed contact's splash shows (0 once shown, or when it
## is not held). Lets a body reaction land with its number.
func delay_of(info: Dictionary) -> float:
	for s: Dictionary in _live:
		if s.info.get("tick") == info.get("tick") and s.info.get("index") == info.get("index"):
			return maxf(-float(s.age), 0.0)
	return 0.0


const MARK_WORDS := {"counter": "Counter", "chord": "Chord"}

## The area a bonus mark takes beside a splash of radius r: notes and the
## charge sit at the upper left, a word sits under the number.
static func mark_rect(mark: String, r: float, chip: int) -> Rect2:
	if MARK_WORDS.has(mark):
		var font := ThemeDB.fallback_font
		var w := font.get_string_size(MARK_WORDS[mark], HORIZONTAL_ALIGNMENT_LEFT, -1, chip).x
		var word := Rect2(-w * 0.5, r * 0.86, w, font.get_height(chip) + 2.0)
		return word.merge(Rect2(-r * 0.6, -r * 1.18, r * 1.2, r * 0.36)) if mark == "counter" else word
	return Rect2(-r * 1.25, -r * 1.15, r * 0.9, r * 0.75)


## A held bonus made visible: Rainchord's first and second notes as one or
## two small notes, the chord as three rings and a word, the Cairnweaver
## counter as three chain links and a word, a Dusk charge as a small star.
func _mark(font: Font, at: Vector2, mark: String, r: float, chip: int, fill: Color, edge: Color, t: float) -> void:
	var corner := at + Vector2(-r * 0.95, -r * 0.85)
	match mark:
		"note1", "note2":
			for k: int in (1 if mark == "note1" else 2):
				var q := corner + Vector2(k * r * 0.32, -k * r * 0.12)
				draw_circle(q, r * 0.11, fill)
				draw_arc(q, r * 0.11, 0, TAU, 12, edge, 1.5, true)
				draw_line(q + Vector2(r * 0.1, 0), q + Vector2(r * 0.1, -r * 0.34), edge, 2.0, true)
		"charged":
			var star := PackedVector2Array()
			for k: int in 8:
				var a := TAU * k / 8.0 + t * 3.0
				star.append(corner + Vector2(cos(a), sin(a)) * r * (0.24 if k % 2 == 0 else 0.1))
			draw_colored_polygon(star, Color(1, 0.95, 0.75, fill.a))
		"chord":
			for k: int in 3:
				draw_arc(at, r * (1.05 + 0.13 * k + t * 0.2), 0, TAU, 36, Color(fill, fill.a * (0.8 - 0.2 * k)), 2.0, true)
		"counter":
			for k: int in 3:
				var q := at + Vector2((k - 1) * r * 0.42, -r * 1.0)
				draw_arc(q, r * 0.14, 0, TAU, 14, edge.lightened(0.6), 2.5, true)
	if MARK_WORDS.has(mark):
		var word: String = MARK_WORDS[mark]
		var w := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, chip).x
		var pos := at + Vector2(-w * 0.5, r * 0.86 + font.get_ascent(chip))
		draw_string_outline(font, pos, word, HORIZONTAL_ALIGNMENT_LEFT, -1, chip, 4, Color(0.05, 0.03, 0.02, fill.a))
		draw_string(font, pos, word, HORIZONTAL_ALIGNMENT_LEFT, -1, chip, Color(1, 0.95, 0.8, fill.a))
