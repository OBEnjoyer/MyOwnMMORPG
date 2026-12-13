extends Button
## One move in the duel strip: an original vector illustration, its key,
## a clockwise recovery sweep, readiness and a warning when starting it now
## would leave no time to Ward the coming pulse. Shape and outline change
## with each state, so colour is never the only cue.

const MIN_SCALE := 0.35   # about a 560 x 315 window; smaller ones stop growing
const SIZE := 58.0
## On-screen minimums (QA: 14 px keycap digits at 1024x600).
const MIN_KEY_PX := 14.0
const MIN_TILE_PX := 46.0
const ART := {
	"quick": {"tint": Color("f2c46b"), "deep": Color("5a3b17"), "name": "Quick", "help": "A fast cut. Short recovery. Trains Attack."},
	"power": {"tint": Color("ef8a5a"), "deep": Color("5b2214"), "name": "Power", "help": "A heavy committed blow. Long recovery. Trains Strength."},
	"ward": {"tint": Color("7fd8c8"), "deep": Color("123f3a"), "name": "Ward", "help": "Raise during the creature's tell to absorb its pulse. Trains Defence."},
	"spark": {"tint": Color("9fc8ff"), "deep": Color("1b2f5c"), "name": "Spark", "help": "A thrown arc of light. Trains Magic."},
}

var move := "quick"
var key_text := "1"
var pointer_text := ""   # how to use it from the playfield, for the hover help
var bonus := ""          # "+6" while a held bonus applies to this move
var cooldown := 0.0:     # share of recovery left, 0..1
	set(v):
		if not is_equal_approx(v, cooldown):
			cooldown = v
			queue_redraw()
var risky := false:      # starting it now leaves no time to Ward
	set(v):
		if v != risky:
			risky = v
			queue_redraw()
var tell := false:       # Ward only: the warning is open, act now
	set(v):
		if v != tell:
			tell = v
			queue_redraw()
var _glow := 0.0
var _flash := 0.0   # local press response, 0..1, decays in 0.25 s


func _init(p_move: String = "quick", p_key: String = "1", p_pointer: String = "") -> void:
	move = p_move
	key_text = p_key
	pointer_text = p_pointer
	name = "Ability_" + p_move
	text = ""
	focus_mode = FOCUS_NONE
	custom_minimum_size = Vector2(SIZE, SIZE)
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new()
	for s: String in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		add_theme_stylebox_override(s, empty)
	_update_help()
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


## The press was sent: a brief brightening while the server decides.
## It promises nothing; recovery and effects follow server state.
func flash() -> void:
	_flash = 1.0
	queue_redraw()


func set_bonus(b: String) -> void:
	if b != bonus:
		bonus = b
		_update_help()
		queue_redraw()


func caption() -> String:
	return ("%s %s" % [ART[move].name, bonus]).strip_edges()


func _update_help() -> void:
	var how := "[%s]" % key_text + ("  or  %s" % pointer_text if pointer_text != "" else "")
	var extra := ""
	if bonus != "":
		extra = "\nHeld bonus: %s on this move." % bonus
	tooltip_text = "%s   %s\n%s%s" % [caption(), how, ART[move].help, extra]


func _process(delta: float) -> void:
	_fit_screen()
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 4.0)
		queue_redraw()
	var target := 1.0 if (tell or (not disabled and is_hovered())) else 0.0
	if not is_equal_approx(_glow, target):
		_glow = move_toward(_glow, target, delta * 6.0)
		queue_redraw()
	elif tell:
		queue_redraw()   # the tell ring breathes


## Canvas units to real screen pixels (window stretch and UI scale).
func screen_scale() -> float:
	if not is_inside_tree():
		return 1.0
	# Floor at MIN_SCALE: a window too small to play (the 64 px headless
	# default) must not grow controls and text past the screen.
	return maxf(MIN_SCALE, (get_viewport().get_final_transform() * get_global_transform_with_canvas()).get_scale().y)


## The keycap digit's font size in canvas units: never under MIN_KEY_PX on
## screen, however small the window.
func key_font_size() -> int:
	return maxi(12, ceili(MIN_KEY_PX / screen_scale()))


## The keycap, bottom left, sized to its digit.
func key_badge() -> Rect2:
	var fs := key_font_size()
	var font := ThemeDB.fallback_font
	var w := maxf(17.0, font.get_string_size(key_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 8.0)
	var h := maxf(15.0, font.get_height(fs) + 2.0)
	return Rect2(Vector2(4.0, size.y - h - 4.0), Vector2(w, h))


## Grows the tile on small windows so the art and keycap stay readable.
func _fit_screen() -> void:
	var side := maxf(SIZE, ceilf(MIN_TILE_PX / screen_scale()))
	if not is_equal_approx(custom_minimum_size.x, side):
		custom_minimum_size = Vector2(side, side)
		queue_redraw()


func _draw() -> void:
	var art: Dictionary = ART[move]
	var tint: Color = art.tint
	var deep: Color = art.deep
	var r := Rect2(Vector2.ZERO, size).grow(-2.0)
	var c := r.get_center()
	var s := minf(r.size.x, r.size.y)
	var armed := not disabled and cooldown <= 0.0
	# Plate: a dark enamel tile with a bevelled rim.
	var plate := StyleBoxFlat.new()
	plate.bg_color = deep.darkened(0.35) if armed else Color("10181a")
	plate.set_corner_radius_all(10)
	plate.set_border_width_all(2)
	plate.border_color = tint if armed else Color("4c5a58")
	if risky and armed:
		plate.border_color = Color("ffb347")
		plate.set_border_width_all(3)
	plate.shadow_color = Color(tint, 0.45 * _glow)
	plate.shadow_size = int(6.0 * _glow)
	draw_style_box(plate, r)
	var inner := StyleBoxFlat.new()
	inner.bg_color = Color(tint, 0.10 if armed else 0.04)
	inner.set_corner_radius_all(8)
	draw_style_box(inner, r.grow(-4.0))
	var ink := tint if armed else tint.darkened(0.55)
	_illustrate(c + Vector2(0, -s * 0.04), s * 0.62, ink, deep)
	if _flash > 0.0:
		draw_rect(r.grow(-3.0), Color(1, 0.97, 0.85, 0.35 * _flash))
		draw_rect(r.grow(1.0 + 3.0 * (1.0 - _flash)), Color(tint, 0.8 * _flash), false, 2.0)
	if cooldown > 0.0:
		_sweep(r, cooldown)
	if tell:
		var breathe := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 110.0)
		draw_arc(c, s * 0.5, 0, TAU, 40, Color(tint, 0.55 + 0.45 * breathe), 2.0 + 2.0 * breathe, true)
	if risky and armed:
		_risk_mark(r)
	# Key badge, bottom left: always legible, never colour alone.
	var font := ThemeDB.fallback_font
	var badge := key_badge()
	var fs := key_font_size()
	draw_rect(badge, Color(0.04, 0.05, 0.05, 0.9))
	draw_rect(badge, Color(tint, 0.8 if armed else 0.35), false, 1.0)
	var base := badge.position.y + (badge.size.y + font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	draw_string_outline(font, Vector2(badge.position.x, base), key_text, HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, fs, 3, Color(0.02, 0.02, 0.02))
	draw_string(font, Vector2(badge.position.x, base), key_text, HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, fs, Color("f4ead2"))
	if bonus != "":
		var bs := maxi(11, ceili(12.0 / screen_scale()))
		var tw := font.get_string_size(bonus, HORIZONTAL_ALIGNMENT_LEFT, -1, bs).x + 6.0
		var tag := Rect2(Vector2(r.end.x - tw - 2.0, r.position.y + 2.0), Vector2(tw, font.get_height(bs)))
		draw_rect(tag, Color("2a1d07e6"))
		draw_string(font, Vector2(tag.position.x, tag.position.y + font.get_ascent(bs)), bonus, HORIZONTAL_ALIGNMENT_CENTER, tag.size.x, bs, Color("ffe08a"))


## Darkens the part of the dial still recovering, clockwise from the top.
## A full sweep is a disc; otherwise a fan whose points never repeat, so the
## polygon always triangulates.
func _sweep(r: Rect2, share: float) -> void:
	var c := r.get_center()
	var rad := minf(r.size.x, r.size.y) * 0.5 - 3.0
	var shade := Color(0.02, 0.03, 0.04, 0.62)
	var start := -PI * 0.5 + TAU * (1.0 - share)
	if share >= 0.995:
		draw_circle(c, rad, shade)
	else:
		var pts := PackedVector2Array([c])
		var steps := maxi(3, ceili(36.0 * share))
		for i: int in steps + 1:
			var a := start + TAU * share * float(i) / float(steps)
			pts.append(c + Vector2(cos(a), sin(a)) * rad)
		draw_colored_polygon(pts, shade)
	var edge := start
	draw_line(c, c + Vector2(cos(edge), sin(edge)) * r.size.x * 0.48, Color(1, 1, 1, 0.35), 1.5, true)


## A notched amber corner: "this would still be recovering when the pulse lands".
func _risk_mark(r: Rect2) -> void:
	var o := Vector2(r.end.x - 4, r.end.y - 4)
	draw_colored_polygon(PackedVector2Array([o, o + Vector2(-16, 0), o + Vector2(0, -16)]), Color("ffb347"))
	draw_line(o + Vector2(-4, -11), o + Vector2(-4, -6), Color("2a1607"), 2.0)
	draw_circle(o + Vector2(-4, -3.5), 1.1, Color("2a1607"))


## A heater shield: flat top, sides curving in to a point (shared with splats).
static func shield_outline(c: Vector2, s: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k: int in 9:
		var t := k / 8.0
		pts.append(c + Vector2(s * 0.36 * (1.0 - t * t), -s * 0.38 + s * 0.86 * t))
	for k: int in range(7, -1, -1):
		var t := k / 8.0
		pts.append(c + Vector2(-s * 0.36 * (1.0 - t * t), -s * 0.38 + s * 0.86 * t))
	return pts


func _illustrate(c: Vector2, s: float, ink: Color, deep: Color) -> void:
	match move:
		"quick":
			# Two swift crescent cuts with a bright leading edge.
			for i: int in 2:
				var off := Vector2(-s * 0.12 + s * 0.22 * i, s * 0.06 - s * 0.12 * i)
				var pts := PackedVector2Array()
				for k: int in 13:
					var a := lerpf(-2.4, -0.4, k / 12.0)
					pts.append(c + off + Vector2(cos(a), sin(a)) * s * 0.42)
				for k: int in range(12, -1, -1):
					var a := lerpf(-2.4, -0.4, k / 12.0)
					pts.append(c + off + Vector2(cos(a), sin(a)) * s * (0.40 - 0.08 * sin(PI * k / 12.0)))
				draw_colored_polygon(pts, ink)
			draw_line(c + Vector2(-s * 0.38, s * 0.34), c + Vector2(-s * 0.12, s * 0.10), ink.lightened(0.4), 2.0, true)
		"power":
			# A broad hammer head over an impact star.
			var star := PackedVector2Array()
			for k: int in 16:
				var a := TAU * k / 16.0
				var rr := s * (0.46 if k % 2 == 0 else 0.24)
				star.append(c + Vector2(0, s * 0.12) + Vector2(cos(a), sin(a)) * rr)
			draw_colored_polygon(star, Color(ink, 0.35))
			draw_line(c + Vector2(s * 0.30, -s * 0.36), c + Vector2(-s * 0.06, s * 0.06), deep.lightened(0.5), s * 0.09, true)
			var head := Transform2D(-0.75, c + Vector2(s * 0.02, -s * 0.06))
			var box := PackedVector2Array([Vector2(-s * 0.30, -s * 0.13), Vector2(s * 0.30, -s * 0.13), Vector2(s * 0.34, s * 0.13), Vector2(-s * 0.34, s * 0.13)])
			draw_colored_polygon(head * box, ink)
			draw_polyline(head * PackedVector2Array([box[0], box[1], box[2], box[3], box[0]]), ink.lightened(0.45), 1.5, true)
		"ward":
			# A rounded heater shield with a ring rune.
			draw_colored_polygon(shield_outline(c, s), Color(ink, 0.85))
			draw_arc(c + Vector2(0, -s * 0.02), s * 0.17, 0, TAU, 24, deep, 2.5, true)
			draw_line(c + Vector2(0, -s * 0.28), c + Vector2(0, s * 0.30), deep, 2.0, true)
		"spark":
			# A forked bolt leaping from a small orb.
			draw_circle(c + Vector2(-s * 0.26, s * 0.28), s * 0.13, Color(ink, 0.55))
			draw_circle(c + Vector2(-s * 0.26, s * 0.28), s * 0.07, ink.lightened(0.5))
			var bolt := PackedVector2Array([c + Vector2(-s * 0.18, s * 0.18), c + Vector2(s * 0.02, -s * 0.02), c + Vector2(-s * 0.06, -s * 0.06), c + Vector2(s * 0.36, -s * 0.42)])
			draw_polyline(bolt, ink, 3.2, true)
			draw_polyline(PackedVector2Array([c + Vector2(s * 0.02, -s * 0.02), c + Vector2(s * 0.24, s * 0.02), c + Vector2(s * 0.40, -s * 0.10)]), Color(ink, 0.8), 2.0, true)
			for k: int in 4:
				var a := TAU * k / 4.0 + 0.4
				draw_line(c + Vector2(s * 0.36, -s * 0.42) + Vector2(cos(a), sin(a)) * s * 0.05, c + Vector2(s * 0.36, -s * 0.42) + Vector2(cos(a), sin(a)) * s * 0.13, ink.lightened(0.3), 1.5, true)
