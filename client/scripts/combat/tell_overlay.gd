extends Control
## The creature's anticipation, drawn at the creature you face: each kind
## warns with its own shape so the timing reads from the body, not the
## panel. Around it a ring with one segment per step left in the Ward
## window counts down; the last step is marked "now". A raised Ward closes
## a split ring around a shield mark. Pure presentation of server timing
## (pulse_in, guard_steps, rhythm, guarding); it decides nothing.

const MIN_SCALE := 0.35   # about a 560 x 315 window; smaller ones stop growing
const AbilityIcon := preload("res://scripts/combat/ability_icon.gd")
const MovePlan := preload("res://scripts/combat/move_plan.gd")

## Steps before the Ward window when the warning starts to gather.
const LEAD := 2
## Matches MonsterView.aim_point when the creature node cannot be found.
const AIM := {"glimmer": 1.13, "veil": 1.0, "weaver": 1.15, "mire": 0.55}
const MIN_PX := 1.0
## Cairnweaver beats: shape as well as tint, so colour is never the only cue.
const BEATS := {"toll": ["circle", Color("ffd9a0")], "echo": ["diamond", Color("7fe8ff")], "aftertone": ["triangle", Color("c4a8ff")]}

var fight := {}          # the local duel row, {} when none
var since := 0.0         # seconds since that row arrived
var _creature: Node3D


func _ready() -> void:
	name = "TellOverlay"
	top_level = true
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)


func show_fight(m: Dictionary, elapsed: float) -> void:
	if m.get("id") != fight.get("id"):
		_creature = null
	fight = m
	since = elapsed
	queue_redraw()


func _process(_delta: float) -> void:
	if not fight.is_empty():
		queue_redraw()


## Where the warning stands: {phase, progress, steps, left}. phase is calm,
## gather (LEAD steps before the window), window (a Ward is accepted now),
## or warded. progress runs 0..1 across gather + window; left is the eased
## number of steps to the pulse; steps is the whole steps left in the window.
static func tell_state(m: Dictionary, elapsed: float) -> Dictionary:
	var pulse := float(m.get("pulse_in", 0))
	var guard := float(m.get("guard_steps", 0))
	var left := maxf(pulse - 1.0 + 0.001, pulse - elapsed / MovePlan.TICK_SECONDS) if pulse > 0 else 0.0
	var span := guard + LEAD
	var progress := clampf(1.0 - left / span, 0.0, 1.0) if span > 0 else 0.0
	var phase := "calm"
	if m.get("guarding", false):
		phase = "warded"
	elif pulse > 0 and pulse <= guard:
		phase = "window"
	elif pulse > 0 and pulse <= guard + LEAD:
		phase = "gather"
	return {"phase": phase, "progress": progress, "steps": int(pulse) if phase == "window" else 0, "left": left}


func screen_scale() -> float:
	if not is_inside_tree():
		return 1.0
	# Floor at MIN_SCALE: a window too small to play (the 64 px headless
	# default) must not grow controls and text past the screen.
	return maxf(MIN_SCALE, (get_viewport().get_final_transform() * get_global_transform_with_canvas()).get_scale().y)


## The creature's point on screen, or null when it is out of view.
func creature_point() -> Variant:
	if fight.is_empty() or not is_inside_tree():
		return null
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return null
	if not is_instance_valid(_creature):
		_creature = get_tree().root.find_child("Creature_" + str(fight.id), true, false) as Node3D
	var p: Vector3
	if is_instance_valid(_creature) and _creature.has_method("aim_point"):
		p = _creature.aim_point()
	else:
		p = Grid.tile_to_world(Vector2i(int(fight.get("x", 0)), int(fight.get("y", 0)))) + Vector3.UP * float(AIM.get(fight.id, 0.8))
	if cam.is_position_behind(p):
		return null
	return cam.unproject_position(p)


func _draw() -> void:
	var at: Variant = creature_point()
	if at == null:
		return
	var st := tell_state(fight, since)
	if st.phase == "calm":
		return
	var u := maxf(1.0, 1.0 / screen_scale())   # keep strokes visible on small windows
	var c: Vector2 = at
	var p: float = st.progress
	var hot: bool = st.phase == "window"
	var ink := Color("ffcf7a") if hot else Color(1, 0.9, 0.7, 0.55)
	match str(fight.id):
		"glimmer":
			_moth(c, p, ink, u)
		"mire":
			_mire(c, p, ink, u)
		"veil":
			_veil(c, p, ink, u, str(fight.get("rhythm", "swell")))
		"weaver":
			_weaver(c, p, ink, u, str(fight.get("rhythm", "toll")))
		"racehob":
			_racehob(c, p, ink, u, str(fight.get("rhythm", "knock3")))
	if st.phase == "warded":
		_warded(c, u)
	elif hot:
		_countdown(c, st, ink, u)


## Two wing arcs fold in toward the body as the pulse nears.
func _moth(c: Vector2, p: float, ink: Color, u: float) -> void:
	var r := 46.0 * u
	var open := lerpf(1.25, 0.25, p)
	for side: float in [-1.0, 1.0]:
		var mid := PI * 0.5 - side * PI * 0.5   # 0 right, PI left
		draw_arc(c, r, mid - open * 0.5, mid + open * 0.5, 18, ink, 3.0 * u, true)
		draw_arc(c, r * 0.8, mid - open * 0.35, mid + open * 0.35, 14, Color(ink, ink.a * 0.6), 2.0 * u, true)
	for k: int in 6:
		var a := TAU * k / 6.0 + p * 2.0
		draw_circle(c + Vector2(cos(a), sin(a)) * r * lerpf(1.3, 0.55, p), 2.0 * u, Color(ink, ink.a * 0.8))


## A wide band under the body flattens and sinks: the Mireback lowers.
func _mire(c: Vector2, p: float, ink: Color, u: float) -> void:
	var base := c + Vector2(0, lerpf(10.0, 26.0, p) * u)
	var w := lerpf(40.0, 64.0, p) * u
	var h := lerpf(16.0, 5.0, p) * u
	var pts := PackedVector2Array()
	for k: int in 33:
		var a := TAU * k / 32.0
		pts.append(base + Vector2(cos(a) * w, sin(a) * h))
	draw_polyline(pts, ink, 3.0 * u, true)
	for k: int in 3:
		var y := base.y - (8.0 + 7.0 * k) * u * (1.0 - p)
		draw_line(Vector2(base.x - w * 0.5, y), Vector2(base.x + w * 0.5, y), Color(ink, ink.a * (0.6 - 0.15 * k)), 2.0 * u, true)


## A swell rises as a slow crest; a rush shows two sharp chevrons.
func _veil(c: Vector2, p: float, ink: Color, u: float, rhythm: String) -> void:
	if rhythm == "rush":
		for k: int in 2:
			var x := c.x + (lerpf(-34.0, -8.0, p) + 14.0 * k) * u
			draw_polyline(PackedVector2Array([Vector2(x, c.y - 16.0 * u), Vector2(x + 12.0 * u, c.y), Vector2(x, c.y + 16.0 * u)]), ink, 3.0 * u, true)
	else:
		var lift := lerpf(6.0, 30.0, p) * u
		var pts := PackedVector2Array()
		for k: int in 25:
			var t := k / 24.0
			pts.append(c + Vector2(lerpf(-44.0, 44.0, t) * u, -lift - sin(t * PI) * 14.0 * u))
		draw_polyline(pts, ink, 3.0 * u, true)
	var font := ThemeDB.fallback_font
	var fs := maxi(12, ceili(13.0 / screen_scale()))
	draw_string_outline(font, c + Vector2(-30.0 * u, 52.0 * u), rhythm.capitalize(), HORIZONTAL_ALIGNMENT_CENTER, 60.0 * u, fs, 4, Color(0, 0, 0, 0.7))
	draw_string(font, c + Vector2(-30.0 * u, 52.0 * u), rhythm.capitalize(), HORIZONTAL_ALIGNMENT_CENTER, 60.0 * u, fs, ink)


## Light runs along three shell ridges: one pip per third of the warning,
## each beat with its own shape.
func _weaver(c: Vector2, p: float, ink: Color, u: float, rhythm: String) -> void:
	var beat: Array = BEATS.get(rhythm, BEATS.toll)
	var lit := clampi(int(p * 3.0 + 0.0001), 0, 3)
	for k: int in 3:
		var a := lerpf(-2.4, -0.74, k / 2.0)
		var q := c + Vector2(cos(a), sin(a)) * 44.0 * u
		var on := k < lit
		var col: Color = beat[1] if on else Color(ink, 0.35)
		_pip(q, 6.0 * u, str(beat[0]), col, on)


## DEV-040 Racehob: a row of knock marks raps in turn through the warning;
## the open slot after them is the missing knock, where the pulse lands.
func _racehob(c: Vector2, p: float, ink: Color, u: float, rhythm: String) -> void:
	var knocks := knock_count(rhythm)
	var slots := knocks + 1
	var gap := 16.0 * u
	var left := c + Vector2(-gap * (slots - 1) * 0.5, -48.0 * u)
	var rapped := clampi(int(p * knocks + 0.0001), 0, knocks)
	for k: int in knocks:
		var q := left + Vector2(gap * k, 0)
		var on := k < rapped
		var col := Color("e9c38a") if on else Color(ink, 0.35)
		var r := Rect2(q - Vector2(3.0, 7.0) * u, Vector2(6.0, 14.0) * u)
		if on:
			draw_rect(r, col)
		draw_rect(r, col, false, 1.5 * u)
	var miss := left + Vector2(gap * knocks, 0)
	var hot := p >= 0.999 or rapped >= knocks
	draw_arc(miss, 8.0 * u, 0.0, TAU, 20, ink if hot else Color(ink, 0.45), 2.0 * u, true)
	if hot:
		for k: int in 6:
			var a := TAU * k / 6.0
			draw_line(miss + Vector2(cos(a), sin(a)) * 10.0 * u, miss + Vector2(cos(a), sin(a)) * 14.0 * u, ink, 2.0 * u, true)
	var font := ThemeDB.fallback_font
	var fs := maxi(12, ceili(13.0 / screen_scale()))
	var word := "%d knock%s" % [knocks, "" if knocks == 1 else "s"]
	draw_string_outline(font, c + Vector2(-40.0 * u, 52.0 * u), word, HORIZONTAL_ALIGNMENT_CENTER, 80.0 * u, fs, 4, Color(0, 0, 0, 0.7))
	draw_string(font, c + Vector2(-40.0 * u, 52.0 * u), word, HORIZONTAL_ALIGNMENT_CENTER, 80.0 * u, fs, ink)


## knock1..knock3 -> 1..3 (3 for anything else).
static func knock_count(rhythm: String) -> int:
	return clampi(int(rhythm.trim_prefix("knock")), 1, 3) if rhythm.begins_with("knock") else 3


func _pip(q: Vector2, r: float, shape: String, col: Color, filled: bool) -> void:
	var pts := PackedVector2Array()
	match shape:
		"diamond":
			pts = PackedVector2Array([q + Vector2(0, -r * 1.2), q + Vector2(r, 0), q + Vector2(0, r * 1.2), q + Vector2(-r, 0)])
		"triangle":
			pts = PackedVector2Array([q + Vector2(0, -r * 1.2), q + Vector2(r * 1.1, r * 0.8), q + Vector2(-r * 1.1, r * 0.8)])
		_:
			for k: int in 12:
				pts.append(q + Vector2(cos(TAU * k / 12.0), sin(TAU * k / 12.0)) * r)
	if filled:
		draw_colored_polygon(pts, col)
	var ring := pts.duplicate()
	ring.append(pts[0])
	draw_polyline(ring, col, 1.5, true)


## One arc segment per step left in the Ward window; the last step says now.
func _countdown(c: Vector2, st: Dictionary, ink: Color, u: float) -> void:
	var steps: int = st.steps
	var total := maxi(1, int(fight.get("guard_steps", 1)))
	var r := 60.0 * u
	var gap := 0.12
	for k: int in total:
		var a0 := -PI * 0.5 + TAU * k / total + gap * 0.5
		var a1 := -PI * 0.5 + TAU * (k + 1) / total - gap * 0.5
		var on := k < steps
		draw_arc(c, r, a0, a1, 10, ink if on else Color(ink, 0.18), (4.0 if on else 2.0) * u, true)
	if steps <= 1:
		var font := ThemeDB.fallback_font
		var fs := maxi(14, ceili(16.0 / screen_scale()))
		var pos := c + Vector2(-40.0 * u, -r - 8.0 * u)
		draw_string_outline(font, pos, "Ward now", HORIZONTAL_ALIGNMENT_CENTER, 80.0 * u, fs, 5, Color(0.1, 0.04, 0, 0.85))
		draw_string(font, pos, "Ward now", HORIZONTAL_ALIGNMENT_CENTER, 80.0 * u, fs, Color("fff1c9"))


## The Ward is up: a split ring closes around a shield mark.
func _warded(c: Vector2, u: float) -> void:
	var col := Color("7fd8c8")
	var r := 60.0 * u
	draw_arc(c, r, -PI * 0.5 + 0.2, PI * 0.5 - 0.2, 20, col, 3.0 * u, true)
	draw_arc(c, r, PI * 0.5 + 0.2, PI * 1.5 - 0.2, 20, col, 3.0 * u, true)
	var mark := AbilityIcon.shield_outline(c + Vector2(0, -r), 22.0 * u)
	draw_colored_polygon(mark, Color(col, 0.9))
