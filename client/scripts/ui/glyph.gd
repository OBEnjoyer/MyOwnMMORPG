class_name Glyph
extends Control
## Original vector icons drawn in code: resources, gathering tools, one icon
## per skill and connection states. Shapes differ per state so colour is never the only cue.

## Every drawable kind; anything else draws a neutral dot.
const KINDS := ["wood", "ore", "axe", "pick", "connected", "connecting", "offline", "fish", "herb", "bell",
	"crafting", "harmony", "cooking", "gardening", "weaving", "carpentry", "smithing", "engraving", "boatbuilding", "navigation", "restoration", "walk", "run", "attack", "strength", "defence", "magic", "sun", "moon", "cloudy", "rain", "mist", "coin", "dust", "scale", "pearl",
	"blade", "coat", "amulet", "boots", "gloves", "cape", "mantle", "circlet", "shield", "rainstaff"]

var kind := "wood":
	set(v):
		kind = v
		queue_redraw()


func _init(p_kind: String = "wood", p_size: float = 28.0) -> void:
	kind = p_kind
	custom_minimum_size = Vector2(p_size, p_size)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := size * 0.5
	match kind:
		"wood":
			var dark := Color("6e4a31")
			draw_rect(Rect2(c + Vector2(-s * 0.4, -s * 0.18), Vector2(s * 0.62, s * 0.36)), Color("9a6b42"))
			_line(c + Vector2(-s * 0.4, -s * 0.05), c + Vector2(s * 0.2, -s * 0.05), dark, 1.5)
			_line(c + Vector2(-s * 0.35, s * 0.08), c + Vector2(s * 0.15, s * 0.08), dark, 1.5)
			_circle(c + Vector2(s * 0.22, 0), s * 0.2, Color("d9b07a"))
			_arc(c + Vector2(s * 0.22, 0), s * 0.2, 0, TAU, 16, dark, 2.0)
			_arc(c + Vector2(s * 0.22, 0), s * 0.1, 0, TAU, 12, Color("b88a55"), 1.5)
			# bark ridges along the top, an axe-cut check in the end grain
			for k in 4:
				var x := -s * 0.34 + k * s * 0.13
				_line(c + Vector2(x, -s * 0.18), c + Vector2(x + s * 0.06, -s * 0.13), Color("4f3322"), 1.2)
			_line(c + Vector2(s * 0.22, 0), c + Vector2(s * 0.36, -s * 0.08), dark, 1.2)
		"ore":
			var pts := PackedVector2Array([c + Vector2(-s * 0.38, s * 0.22), c + Vector2(-s * 0.3, -s * 0.18), c + Vector2(-s * 0.02, -s * 0.36), c + Vector2(s * 0.34, -s * 0.16), c + Vector2(s * 0.38, s * 0.2), c + Vector2(0, s * 0.34)])
			draw_colored_polygon(pts, Color("8f8a80"))
			_polyline(pts + PackedVector2Array([pts[0]]), Color("5a564f"), 1.5)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.12, -s * 0.02), c + Vector2(0, -s * 0.22), c + Vector2(s * 0.14, -s * 0.04), c + Vector2(0.0, s * 0.12)]), Color("f0a050"))
			draw_colored_polygon(PackedVector2Array([c + Vector2(s * 0.14, s * 0.1), c + Vector2(s * 0.24, 0), c + Vector2(s * 0.28, s * 0.16)]), Color("e08a3c"))
			# a lit facet edge and a pale glint where fresh rock broke
			_line(c + Vector2(-s * 0.3, -s * 0.18), c + Vector2(-s * 0.02, -s * 0.36), Color(0.86, 0.84, 0.78, 0.8), 1.4)
			_circle(c + Vector2(s * 0.02, -s * 0.16), s * 0.03, Color(1, 0.94, 0.82, 0.95))
		"axe":
			_line(c + Vector2(-s * 0.3, s * 0.36), c + Vector2(s * 0.2, -s * 0.3), Color("c49562"), 3.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(s * 0.06, -s * 0.34), c + Vector2(s * 0.38, -s * 0.38), c + Vector2(s * 0.34, -s * 0.02), c + Vector2(s * 0.18, -s * 0.12)]), Color("c9d1d4"))
		"pick":
			_line(c + Vector2(-s * 0.28, s * 0.36), c + Vector2(s * 0.12, -s * 0.22), Color("c49562"), 3.0)
			_arc(c + Vector2(s * 0.16, -s * 0.06), s * 0.32, deg_to_rad(200), deg_to_rad(340), 10, Color("a9b0b4"), 4.0)
		"connected":
			_circle(c, s * 0.3, Color("7fd17a"))
			_arc(c, s * 0.3, 0, TAU, 20, Color(0, 0, 0, 0.4), 1.5)
		"connecting":
			var t := Time.get_ticks_msec() / 1000.0
			_arc(c, s * 0.3, t * 4.0, t * 4.0 + PI * 1.4, 16, Color("f2c14e"), 3.0)
			queue_redraw()
		"offline":
			_line(c + Vector2(-s * 0.25, -s * 0.25), c + Vector2(s * 0.25, s * 0.25), Color("ef6b5e"), 3.5)
			_line(c + Vector2(s * 0.25, -s * 0.25), c + Vector2(-s * 0.25, s * 0.25), Color("ef6b5e"), 3.5)
		"fish":
			var body := PackedVector2Array()
			for i in 12:
				var a := float(i) / 12.0 * TAU
				body.append(c + Vector2(cos(a) * s * 0.3 - s * 0.05, sin(a) * s * 0.14))
			draw_colored_polygon(body, Color("9fc3d6"))
			draw_colored_polygon(PackedVector2Array([c + Vector2(s * 0.22, 0), c + Vector2(s * 0.42, -s * 0.16), c + Vector2(s * 0.42, s * 0.16)]), Color("7aa3b8"))
			_circle(c + Vector2(-s * 0.22, -s * 0.03), s * 0.035, Color("1e2a30"))
			# a darker back, a row of scale arcs and a wet highlight
			_arc(c + Vector2(-s * 0.05, s * 0.08), s * 0.2, deg_to_rad(215), deg_to_rad(325), 12, Color("6d93a8"), 2.0)
			for k in 3:
				_arc(c + Vector2(-s * 0.08 + k * s * 0.09, s * 0.02), s * 0.05, deg_to_rad(-60), deg_to_rad(60), 6, Color("7aa3b8"), 1.0)
			_line(c + Vector2(-s * 0.2, -s * 0.08), c + Vector2(s * 0.02, -s * 0.11), Color(1, 1, 1, 0.6), 1.2)
		"herb":
			_line(c + Vector2(0, s * 0.38), c + Vector2(0, -s * 0.2), Color("4f8a3a"), 2.0)
			for k in 3:
				var y := s * (0.2 - k * 0.18)
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, y), c + Vector2(-s * 0.28, y - s * 0.1), c + Vector2(-s * 0.1, y - s * 0.02)]), Color("7bb54a"))
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, y - s * 0.06), c + Vector2(s * 0.28, y - s * 0.16), c + Vector2(s * 0.1, y - s * 0.08)]), Color("6aa443"))
			_circle(c + Vector2(0, -s * 0.26), s * 0.07, Color("c77dd9"))
		"bell":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.3, s * 0.22), c + Vector2(-s * 0.2, -s * 0.12), c + Vector2(0, -s * 0.3), c + Vector2(s * 0.2, -s * 0.12), c + Vector2(s * 0.3, s * 0.22)]), Color("d9a441"))
			# old bronze: a verdigris patch on the shoulder and a bright worn lip
			draw_colored_polygon(PackedVector2Array([c + Vector2(s * 0.06, -s * 0.24), c + Vector2(s * 0.18, -s * 0.12), c + Vector2(s * 0.12, -s * 0.04)]), Color(0.42, 0.7, 0.6, 0.75))
			_line(c + Vector2(-s * 0.28, s * 0.2), c + Vector2(s * 0.28, s * 0.2), Color("f2cf7a"), 1.6)
			# the embossed double ripple just above the lip
			_arc(c + Vector2(0, s * 0.5), s * 0.42, deg_to_rad(250), deg_to_rad(290), 8, Color("8a6420"), 1.3)
			_arc(c + Vector2(0, s * 0.58), s * 0.42, deg_to_rad(252), deg_to_rad(288), 8, Color("8a6420"), 1.3)
			_circle(c + Vector2(0, s * 0.28), s * 0.07, Color("8a6420"))
		"crafting":
			# hammer over a chisel
			_line(c + Vector2(-s * 0.3, s * 0.34), c + Vector2(s * 0.12, -s * 0.1), Color("c49562"), 3.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(s * 0.02, -s * 0.3), c + Vector2(s * 0.36, -s * 0.02), c + Vector2(s * 0.24, s * 0.1), c + Vector2(-s * 0.1, -s * 0.18)]), Color("b8c0c4"))
			_line(c + Vector2(s * 0.3, s * 0.36), c + Vector2(-s * 0.05, s * 0.02), Color("8a9296"), 2.0)
		"harmony":
			# tuning fork with a ring of sound
			_line(c + Vector2(0, s * 0.38), c + Vector2(0, s * 0.05), Color("d9a441"), 2.5)
			_arc(c + Vector2(0, -s * 0.05), s * 0.12, 0, PI, 10, Color("d9a441"), 2.5)
			_line(c + Vector2(-s * 0.12, -s * 0.05), c + Vector2(-s * 0.12, -s * 0.34), Color("d9a441"), 2.5)
			_line(c + Vector2(s * 0.12, -s * 0.05), c + Vector2(s * 0.12, -s * 0.34), Color("d9a441"), 2.5)
			_arc(c + Vector2(0, -s * 0.2), s * 0.3, deg_to_rad(-40), deg_to_rad(40), 8, Color("9fc3d6"), 1.5)
			_arc(c + Vector2(0, -s * 0.2), s * 0.3, deg_to_rad(140), deg_to_rad(220), 8, Color("9fc3d6"), 1.5)
		"cooking":
			# pot over flame with steam
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.3, -s * 0.05), c + Vector2(s * 0.3, -s * 0.05), c + Vector2(s * 0.24, s * 0.22), c + Vector2(-s * 0.24, s * 0.22)]), Color("5a5650"))
			_line(c + Vector2(-s * 0.36, -s * 0.05), c + Vector2(s * 0.36, -s * 0.05), Color("8a857c"), 2.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.1, s * 0.4), c + Vector2(0, s * 0.26), c + Vector2(s * 0.1, s * 0.4)]), Color("f0a050"))
			for k in 2:
				var x := s * (-0.1 + k * 0.2)
				_arc(c + Vector2(x, -s * 0.2), s * 0.06, PI * 0.5, PI * 1.5, 6, Color(0.9, 0.9, 0.9, 0.8), 1.5)
				_arc(c + Vector2(x, -s * 0.32), s * 0.06, -PI * 0.5, PI * 0.5, 6, Color(0.9, 0.9, 0.9, 0.8), 1.5)
		"gardening":
			# seedling in a mound
			_arc(c + Vector2(0, s * 0.42), s * 0.36, PI * 1.15, PI * 1.85, 12, Color("7a5236"), 4.0)
			_line(c + Vector2(0, s * 0.2), c + Vector2(0, -s * 0.12), Color("4f8a3a"), 2.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.08), c + Vector2(-s * 0.3, -s * 0.22), c + Vector2(-s * 0.08, -s * 0.02)]), Color("7bb54a"))
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.12), c + Vector2(s * 0.28, -s * 0.34), c + Vector2(s * 0.1, -s * 0.06)]), Color("8cc456"))
		"weaving":
			# spool with a trailing thread
			draw_rect(Rect2(c + Vector2(-s * 0.14, -s * 0.26), Vector2(s * 0.28, s * 0.52)), Color("c2483d"))
			draw_rect(Rect2(c + Vector2(-s * 0.22, -s * 0.32), Vector2(s * 0.44, s * 0.08)), Color("9a6b42"))
			draw_rect(Rect2(c + Vector2(-s * 0.22, s * 0.24), Vector2(s * 0.44, s * 0.08)), Color("9a6b42"))
			for k in 4:
				var y := s * (-0.18 + k * 0.12)
				_line(c + Vector2(-s * 0.14, y), c + Vector2(s * 0.14, y + s * 0.04), Color("e8786c"), 1.0)
			_arc(c + Vector2(s * 0.28, s * 0.0), s * 0.14, -PI * 0.5, PI * 0.6, 8, Color("c2483d"), 1.5)
		"carpentry":
			# hand saw
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.22, -s * 0.14), c + Vector2(s * 0.4, s * 0.12), c + Vector2(s * 0.34, s * 0.24), c + Vector2(-s * 0.24, s * 0.06)]), Color("c9d1d4"))
			for k in 6:
				var p := c + Vector2(-s * 0.2 + k * s * 0.1, s * 0.07 + k * s * 0.03)
				_line(p, p + Vector2(s * 0.03, s * 0.06), Color("8a9296"), 1.0)
			draw_rect(Rect2(c + Vector2(-s * 0.42, -s * 0.26), Vector2(s * 0.22, s * 0.3)), Color("9a6b42"))
		"smithing":
			# anvil
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.4, -s * 0.12), c + Vector2(s * 0.3, -s * 0.12), c + Vector2(s * 0.3, s * 0.0), c + Vector2(s * 0.1, s * 0.06), c + Vector2(s * 0.14, s * 0.22), c + Vector2(-s * 0.18, s * 0.22), c + Vector2(-s * 0.12, s * 0.06), c + Vector2(-s * 0.3, -s * 0.02)]), Color("6a6f73"))
			draw_rect(Rect2(c + Vector2(-s * 0.26, s * 0.22), Vector2(s * 0.48, s * 0.1)), Color("4a4e52"))
			_circle(c + Vector2(s * 0.1, -s * 0.28), s * 0.05, Color("f0a050"))
			_circle(c + Vector2(-s * 0.06, -s * 0.32), s * 0.035, Color("f2c14e"))
		"engraving":
			# burin cutting a curl into a plate
			draw_rect(Rect2(c + Vector2(-s * 0.36, -s * 0.02), Vector2(s * 0.56, s * 0.34)), Color("d9a441"))
			_arc(c + Vector2(-s * 0.08, s * 0.15), s * 0.1, 0, PI * 1.5, 10, Color("8a6420"), 1.5)
			_line(c + Vector2(s * 0.02, s * 0.15), c + Vector2(s * 0.38, -s * 0.34), Color("c9d1d4"), 2.5)
			_line(c + Vector2(s * 0.3, -s * 0.24), c + Vector2(s * 0.42, -s * 0.4), Color("9a6b42"), 4.0)
		"boatbuilding":
			# hull with ribs and mast
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.4, s * 0.05), c + Vector2(s * 0.4, s * 0.05), c + Vector2(s * 0.26, s * 0.3), c + Vector2(-s * 0.26, s * 0.3)]), Color("9a6b42"))
			for k in 3:
				_line(c + Vector2(-s * 0.18 + k * s * 0.18, s * 0.06), c + Vector2(-s * 0.14 + k * s * 0.14, s * 0.29), Color("6e4a31"), 1.5)
			_line(c + Vector2(0, s * 0.05), c + Vector2(0, -s * 0.4), Color("6e4a31"), 2.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(s * 0.03, -s * 0.36), c + Vector2(s * 0.3, -s * 0.04), c + Vector2(s * 0.03, -s * 0.04)]), Color("efe6d2"))
		"navigation":
			# compass rose
			_arc(c, s * 0.36, 0, TAU, 24, Color("d9a441"), 2.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.32), c + Vector2(s * 0.08, 0), c + Vector2(-s * 0.08, 0)]), Color("c2483d"))
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, s * 0.32), c + Vector2(s * 0.08, 0), c + Vector2(-s * 0.08, 0)]), Color("e8e2d4"))
			_circle(c, s * 0.04, Color("3a332c"))
		"restoration":
			# mason's trowel over a mended brick course
			for k in 2:
				draw_rect(Rect2(c + Vector2(-s * 0.4 + k * s * 0.26, s * 0.12), Vector2(s * 0.24, s * 0.12)), Color("b9573a"))
			draw_rect(Rect2(c + Vector2(-s * 0.28, s * 0.26), Vector2(s * 0.24, s * 0.12)), Color("a34a30"))
			draw_rect(Rect2(c + Vector2(-s * 0.02, s * 0.26), Vector2(s * 0.24, s * 0.12)), Color("d07a52"))
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.1, -s * 0.02), c + Vector2(s * 0.36, -s * 0.2), c + Vector2(s * 0.22, s * 0.04)]), Color("c9d1d4"))
			_line(c + Vector2(-s * 0.06, -s * 0.04), c + Vector2(-s * 0.3, -s * 0.34), Color("9a6b42"), 3.0)
		"attack":
			# straight sword, point up
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.42), c + Vector2(s * 0.06, -s * 0.3), c + Vector2(s * 0.05, s * 0.12), c + Vector2(-s * 0.05, s * 0.12), c + Vector2(-s * 0.06, -s * 0.3)]), Color("d5dde0"))
			_line(c + Vector2(0, -s * 0.36), c + Vector2(0, s * 0.1), Color("8a9296"), 1.0)
			_line(c + Vector2(-s * 0.2, s * 0.14), c + Vector2(s * 0.2, s * 0.14), Color("d9a441"), 3.0)
			_line(c + Vector2(0, s * 0.16), c + Vector2(0, s * 0.34), Color("6e4a31"), 3.0)
			_circle(c + Vector2(0, s * 0.38), s * 0.05, Color("d9a441"))
		"strength":
			# war hammer striking with motion arcs
			_line(c + Vector2(-s * 0.3, s * 0.36), c + Vector2(s * 0.12, -s * 0.12), Color("9a6b42"), 3.5)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.02, -s * 0.36), c + Vector2(s * 0.34, -s * 0.02), c + Vector2(s * 0.2, s * 0.12), c + Vector2(-s * 0.16, -s * 0.22)]), Color("7d8488"))
			_arc(c + Vector2(-s * 0.06, -s * 0.06), s * 0.4, deg_to_rad(200), deg_to_rad(250), 6, Color(0.95, 0.8, 0.5, 0.7), 1.5)
			_arc(c + Vector2(-s * 0.06, -s * 0.06), s * 0.32, deg_to_rad(195), deg_to_rad(245), 6, Color(0.95, 0.8, 0.5, 0.5), 1.5)
		"defence":
			# heater shield with a boss
			var sh := PackedVector2Array([c + Vector2(-s * 0.3, -s * 0.32), c + Vector2(s * 0.3, -s * 0.32), c + Vector2(s * 0.28, s * 0.02), c + Vector2(0, s * 0.4), c + Vector2(-s * 0.28, s * 0.02)])
			draw_colored_polygon(sh, Color("3d6e8a"))
			_polyline(sh + PackedVector2Array([sh[0]]), Color("d9a441"), 2.0)
			_line(c + Vector2(0, -s * 0.3), c + Vector2(0, s * 0.36), Color("d9a441"), 1.5)
			_circle(c + Vector2(0, -s * 0.04), s * 0.07, Color("d9a441"))
		"magic":
			# staff crowned with a glowing orb and sparks
			_line(c + Vector2(-s * 0.22, s * 0.4), c + Vector2(s * 0.1, -s * 0.18), Color("7a5236"), 3.0)
			_circle(c + Vector2(s * 0.16, -s * 0.27), s * 0.16, Color(0.55, 0.75, 1.0, 0.35))
			_circle(c + Vector2(s * 0.16, -s * 0.27), s * 0.09, Color("bfe0ff"))
			for k in 4:
				var a := k * PI * 0.5 + 0.4
				var p := c + Vector2(s * 0.16, -s * 0.27) + Vector2(cos(a), sin(a)) * s * 0.24
				_line(p - Vector2(s * 0.03, 0), p + Vector2(s * 0.03, 0), Color("e8f4ff"), 1.2)
				_line(p - Vector2(0, s * 0.03), p + Vector2(0, s * 0.03), Color("e8f4ff"), 1.2)
		"walk", "run":
			# a striding figure; running leans forward with a longer stride
			var run := kind == "run"
			var lean := s * (0.12 if run else 0.03)
			var ink := Color("f2d48a") if run else Color("e6dccb")
			var hip := c + Vector2(-lean * 0.3, s * 0.06)
			var neck := c + Vector2(lean, -s * 0.2)
			_circle(neck + Vector2(lean * 0.4, -s * 0.12), s * 0.09, ink)
			_line(neck, hip, ink, 3.0)
			var stride := s * (0.26 if run else 0.14)
			_polyline(PackedVector2Array([hip, hip + Vector2(stride * 0.6, s * 0.14), hip + Vector2(stride, s * 0.32)]), ink, 2.5)
			_polyline(PackedVector2Array([hip, hip + Vector2(-stride * 0.4, s * 0.18), hip + Vector2(-stride * (1.1 if run else 0.6), s * (0.24 if run else 0.32))]), ink, 2.5)
			var arm := s * (0.2 if run else 0.12)
			_polyline(PackedVector2Array([neck + Vector2(0, s * 0.04), neck + Vector2(arm, s * 0.12), neck + Vector2(arm * 1.3, s * (0.0 if run else 0.2))]), ink, 2.0)
			_polyline(PackedVector2Array([neck + Vector2(0, s * 0.04), neck + Vector2(-arm, s * 0.14), neck + Vector2(-arm * 0.8, s * 0.28)]), ink, 2.0)
			if run:
				for k in 3:
					_line(c + Vector2(-s * 0.44, -s * 0.12 + k * s * 0.12), c + Vector2(-s * 0.3, -s * 0.12 + k * s * 0.12), Color(ink, 0.6), 1.5)
		"coin":
			# a struck ferry token: raised rim worn bright on one side, the
			# double ripple of the landing bell stamped in the middle
			_circle(c + Vector2(s * 0.03, s * 0.04), s * 0.34, Color(0.25, 0.16, 0.07))
			_circle(c, s * 0.34, Color("c48a3a"))
			_circle(c, s * 0.27, Color("e0a955"))
			_arc(c, s * 0.27, 0, TAU, 24, Color("9c6a2c"), 1.4)
			_arc(c, s * 0.33, deg_to_rad(200), deg_to_rad(290), 10, Color(1, 0.9, 0.66, 0.85), 1.6)
			for k in 2:
				var y := c.y - s * 0.03 + k * s * 0.11
				var pts := PackedVector2Array()
				for i in 9:
					var x := -s * 0.15 + i * s * 0.0375
					pts.append(Vector2(c.x + x, y + sin(i * 0.8) * s * 0.03))
				_polyline(pts, Color("8a5a22"), 1.6)
			_circle(c + Vector2(-s * 0.12, -s * 0.14), s * 0.04, Color(1, 0.93, 0.75, 0.9))
		"dust":
			# a pinch of luminous moth dust: soft glow and bright motes
			_circle(c, s * 0.32, Color(0.75, 0.85, 1.0, 0.18))
			for k in 7:
				var a := k * 2.39996
				var rr := s * (0.06 + 0.04 * k)
				var mp := c + Vector2(cos(a), sin(a)) * rr
				_circle(mp, s * (0.07 - k * 0.006), Color(0.86, 0.93, 1.0, 0.95))
			_circle(c, s * 0.08, Color(1, 1, 1))
		"scale":
			# a single overlapping fin scale: indigo with a pale luminous rim
			var pts := PackedVector2Array()
			for k in 13:
				var a := PI * 0.15 + k * PI * 0.7 / 12.0
				pts.append(c + Vector2(cos(a) * s * 0.34, sin(a) * s * 0.36 - s * 0.1))
			pts.append(c + Vector2(0, -s * 0.34))
			draw_colored_polygon(pts, Color("2e3a6e"))
			var rim := pts.slice(0, 13)
			_polyline(rim, Color(0.55, 0.95, 1.0, 0.95), 2.0)
			_line(c + Vector2(0, -s * 0.28), c + Vector2(0, s * 0.2), Color(0.42, 0.62, 0.9, 0.8), 1.2)
			_circle(c + Vector2(-s * 0.08, -s * 0.02), s * 0.04, Color(0.7, 1.0, 1.0, 0.9))
		"pearl":
			# a dark pearl with a cool sheen and a pinpoint highlight
			_circle(c + Vector2(s * 0.03, s * 0.05), s * 0.3, Color(0.05, 0.05, 0.1, 0.5))
			_circle(c, s * 0.3, Color("2a2d48"))
			_circle(c + Vector2(-s * 0.04, -s * 0.04), s * 0.22, Color("454c7a"))
			_arc(c, s * 0.3, PI * 0.1, PI * 0.9, 12, Color(0.6, 0.9, 1.0, 0.7), 1.6)
			_circle(c + Vector2(-s * 0.11, -s * 0.12), s * 0.06, Color(0.95, 0.97, 1.0))
		"sun", "moon", "cloudy", "rain", "mist":
			_weather(c, s)
		"blade", "coat", "amulet", "boots", "gloves", "cape", "mantle", "circlet", "shield", "rainstaff":
			_gear(c, s)
		_:
			if not kind in KINDS:
				_circle(c, s * 0.12, Color("cbb994"))


func _cloud(c: Vector2, s: float, col: Color) -> void:
	_circle(c + Vector2(-s * 0.16, s * 0.04), s * 0.15, col)
	_circle(c + Vector2(s * 0.02, -s * 0.06), s * 0.2, col)
	_circle(c + Vector2(s * 0.2, s * 0.05), s * 0.14, col)
	draw_rect(Rect2(c + Vector2(-s * 0.3, s * 0.04), Vector2(s * 0.62, s * 0.15)), col)


func _weather(c: Vector2, s: float) -> void:
	match kind:
		"sun":
			for k in 8:
				var a := k * TAU / 8.0
				_line(c + Vector2(cos(a), sin(a)) * s * 0.28, c + Vector2(cos(a), sin(a)) * s * 0.42, Color("f4c45a"), 2.0)
			_circle(c, s * 0.21, Color("f7d77a"))
			_circle(c + Vector2(-s * 0.05, -s * 0.05), s * 0.1, Color("fff1c0"))
		"moon":
			_circle(c, s * 0.3, Color("dfe6f2"))
			_circle(c + Vector2(s * 0.14, -s * 0.1), s * 0.27, Color("1b1a20"))
			_circle(c + Vector2(-s * 0.3, -s * 0.28), s * 0.03, Color("f0f4ff"))
			_circle(c + Vector2(s * 0.3, s * 0.3), s * 0.025, Color("f0f4ff"))
		"cloudy":
			_circle(c + Vector2(s * 0.18, -s * 0.18), s * 0.15, Color("f4c45a"))
			_cloud(c + Vector2(0, s * 0.06), s, Color("cfd5de"))
		"rain":
			_cloud(c + Vector2(0, -s * 0.1), s, Color("9aa4b2"))
			for k in 4:
				var x := -s * 0.22 + k * s * 0.15
				_line(c + Vector2(x, s * 0.18), c + Vector2(x - s * 0.06, s * 0.38), Color("8fc3f0"), 1.8)
		"mist":
			for k in 4:
				var y := -s * 0.24 + k * s * 0.16
				var off := s * (0.06 if k % 2 == 0 else -0.06)
				_line(c + Vector2(-s * 0.36 + off, y), c + Vector2(s * 0.36 + off, y), Color(0.85, 0.88, 0.9, 0.9 - k * 0.12), 2.5)


## Wearable gear (DEV-015): a sea-tempered blade, a reed coat, a toll
## amulet, fen boots, kiln gloves and a wake cape.
func _gear(c: Vector2, s: float) -> void:
	match kind:
		"blade":
			# curved single-edged blade with a wave line along the fuller
			var edge := PackedVector2Array()
			for i in 9:
				var t := float(i) / 8.0
				edge.append(c + Vector2(-s * 0.04 + s * 0.34 * t, s * 0.12 - s * 0.52 * t + s * 0.1 * sin(t * PI)))
			var back := PackedVector2Array()
			for i in range(8, -1, -1):
				var t := float(i) / 8.0
				back.append(c + Vector2(-s * 0.12 + s * 0.42 * t * 0.98, s * 0.1 - s * 0.5 * t + s * 0.02 * sin(t * PI)))
			draw_colored_polygon(edge + back, Color("cfdde3"))
			_polyline(edge, Color("f4fbff"), 1.2)
			for i in 3:
				var q := c + Vector2(-s * 0.02 + i * s * 0.09, s * 0.02 - i * s * 0.14)
				_arc(q, s * 0.04, PI, TAU, 6, Color("4f8fb0"), 1.2)
			_line(c + Vector2(-s * 0.24, s * 0.08), c + Vector2(s * 0.06, s * 0.16), Color("d9a441"), 3.0)
			_line(c + Vector2(-s * 0.1, s * 0.13), c + Vector2(-s * 0.26, s * 0.38), Color("3d5f6e"), 3.5)
			_circle(c + Vector2(-s * 0.28, s * 0.41), s * 0.05, Color("d9a441"))
		"coat":
			# long woven coat with a belt and reed-stripe hem
			var coat := PackedVector2Array([c + Vector2(-s * 0.14, -s * 0.36), c + Vector2(s * 0.14, -s * 0.36),
				c + Vector2(s * 0.34, -s * 0.24), c + Vector2(s * 0.4, s * 0.06), c + Vector2(s * 0.26, s * 0.08),
				c + Vector2(s * 0.28, s * 0.4), c + Vector2(-s * 0.28, s * 0.4), c + Vector2(-s * 0.26, s * 0.08),
				c + Vector2(-s * 0.4, s * 0.06), c + Vector2(-s * 0.34, -s * 0.24)])
			draw_colored_polygon(coat, Color("7f8f4e"))
			_polyline(coat + PackedVector2Array([coat[0]]), Color("3f4a26"), 1.5)
			_polyline(PackedVector2Array([c + Vector2(-s * 0.14, -s * 0.36), c + Vector2(0, -s * 0.18), c + Vector2(s * 0.14, -s * 0.36)]), Color("e6d9a8"), 1.6)
			_line(c + Vector2(0, -s * 0.18), c + Vector2(0, s * 0.4), Color("3f4a26"), 1.2)
			_line(c + Vector2(-s * 0.26, s * 0.06), c + Vector2(s * 0.26, s * 0.06), Color("8a5a2c"), 2.5)
			for k in 4:
				var x := -s * 0.21 + k * s * 0.14
				_line(c + Vector2(x, s * 0.28), c + Vector2(x, s * 0.38), Color("c9c27a"), 1.2)
		"amulet":
			# a cord with a hexagonal toll token and a bright inset
			_arc(c + Vector2(0, -s * 0.12), s * 0.26, PI * 1.05, TAU * 0.975, 18, Color("8a6a44"), 1.6)
			_line(c + Vector2(-s * 0.25, -s * 0.06), c + Vector2(-s * 0.06, s * 0.1), Color("8a6a44"), 1.6)
			_line(c + Vector2(s * 0.25, -s * 0.06), c + Vector2(s * 0.06, s * 0.1), Color("8a6a44"), 1.6)
			var hex := PackedVector2Array()
			for k in 6:
				var a := k * TAU / 6.0 + PI / 6.0
				hex.append(c + Vector2(0, s * 0.2) + Vector2(cos(a), sin(a)) * s * 0.16)
			draw_colored_polygon(hex, Color("d9a441"))
			_polyline(hex + PackedVector2Array([hex[0]]), Color("8a6420"), 1.5)
			_circle(c + Vector2(0, s * 0.2), s * 0.065, Color("9fe0d4"))
			_circle(c + Vector2(-s * 0.02, s * 0.18), s * 0.022, Color(1, 1, 1, 0.9))
		"boots":
			# a pair of tall wading boots, one behind the other
			for k in 2:
				var o := Vector2(s * (0.1 - k * 0.16), s * (-0.04 + k * 0.06))
				var shade := Color("5b4330") if k == 0 else Color("7a5a3c")
				var boot := PackedVector2Array([c + o + Vector2(-s * 0.1, -s * 0.32), c + o + Vector2(s * 0.08, -s * 0.32),
					c + o + Vector2(s * 0.08, s * 0.14), c + o + Vector2(s * 0.3, s * 0.22), c + o + Vector2(s * 0.3, s * 0.32),
					c + o + Vector2(-s * 0.12, s * 0.32)])
				draw_colored_polygon(boot, shade)
				_polyline(boot + PackedVector2Array([boot[0]]), Color("2e2218"), 1.3)
				_line(c + o + Vector2(-s * 0.1, -s * 0.24), c + o + Vector2(s * 0.08, -s * 0.24), Color("a7b08a"), 2.0)
				_line(c + o + Vector2(-s * 0.12, s * 0.3), c + o + Vector2(s * 0.3, s * 0.3), Color("2e2218"), 2.0)
		"gloves":
			# a heavy work glove with a fire-scorched cuff
			var palm := PackedVector2Array([c + Vector2(-s * 0.18, s * 0.14), c + Vector2(-s * 0.2, -s * 0.12),
				c + Vector2(-s * 0.12, -s * 0.36), c + Vector2(-s * 0.04, -s * 0.18), c + Vector2(0, -s * 0.4),
				c + Vector2(s * 0.08, -s * 0.18), c + Vector2(s * 0.14, -s * 0.36), c + Vector2(s * 0.2, -s * 0.12),
				c + Vector2(s * 0.34, -s * 0.16), c + Vector2(s * 0.22, s * 0.14)])
			draw_colored_polygon(palm, Color("b07a48"))
			_polyline(palm + PackedVector2Array([palm[0]]), Color("5e3b1e"), 1.4)
			draw_rect(Rect2(c + Vector2(-s * 0.2, s * 0.14), Vector2(s * 0.44, s * 0.22)), Color("6e4a31"))
			_line(c + Vector2(-s * 0.2, s * 0.2), c + Vector2(s * 0.24, s * 0.2), Color("e07a3c"), 1.6)
			_line(c + Vector2(-s * 0.2, s * 0.28), c + Vector2(s * 0.24, s * 0.28), Color("f2b45a"), 1.2)
		"cape":
			# a flowing cape caught by the wind, with a clasp
			var cape := PackedVector2Array([c + Vector2(-s * 0.16, -s * 0.34), c + Vector2(s * 0.16, -s * 0.34)])
			for i in 9:
				var t := float(i) / 8.0
				cape.append(c + Vector2(s * (0.24 + 0.14 * t), s * (-0.3 + 0.7 * t)))
			for i in range(7, -1, -1):   # t = 1 is the right edge's last point
				var t := float(i) / 8.0
				cape.append(c + Vector2(-s * 0.38 + s * 0.76 * t, s * (0.4 + 0.04 * sin(t * TAU * 1.5))))
			cape.append(c + Vector2(-s * 0.28, -s * 0.1))
			draw_colored_polygon(cape, Color("2f5f7a"))
			_polyline(cape + PackedVector2Array([cape[0]]), Color("173244"), 1.4)
			for k in 3:
				_arc(c + Vector2(-s * 0.18 + k * s * 0.18, s * 0.22), s * 0.07, PI, TAU, 6, Color("9fd0e8"), 1.2)
			_circle(c + Vector2(0, -s * 0.32), s * 0.06, Color("d9a441"))
		"rainstaff":
			# DEV-034: a slender dark staff leaning across the frame, its crook
			# hung with three bellglass chimes, and falling drops beneath them
			var foot := c + Vector2(-s * 0.3, s * 0.4)
			var crown := c + Vector2(s * 0.16, -s * 0.34)
			_line(foot, crown, Color("2a2230"), 4.0)
			_line(foot, crown, Color("5b4a63"), 1.6)
			_arc(crown + Vector2(s * 0.1, 0), s * 0.1, PI, TAU * 0.98, 10, Color("5b4a63"), 2.4)
			for k in 3:
				var top := crown + Vector2(s * (0.04 + k * 0.08), s * 0.02)
				var drop := s * (0.14 + 0.05 * k)
				_line(top, top + Vector2(0, drop), Color("cfe9ff"), 1.0)
				draw_rect(Rect2(top + Vector2(-s * 0.018, drop), Vector2(s * 0.036, s * 0.09)), Color("9fe0ff"))
			for k in 3:
				var d := c + Vector2(s * (0.1 + 0.1 * k), s * (0.12 + 0.11 * (k % 2)))
				draw_colored_polygon(PackedVector2Array([d + Vector2(0, -s * 0.05), d + Vector2(s * 0.025, 0), d + Vector2(0, s * 0.02), d + Vector2(-s * 0.025, 0)]), Color("7fc8f0"))
		"mantle":
			# DEV-033: a deep indigo woven mantle hanging straight, a scalloped
			# hem of bellglass, pale silver stitching above it and a glass clasp
			var body := PackedVector2Array([c + Vector2(-s * 0.14, -s * 0.36), c + Vector2(s * 0.14, -s * 0.36),
				c + Vector2(s * 0.32, s * 0.24), c + Vector2(-s * 0.32, s * 0.24)])
			draw_colored_polygon(body, Color("2c2b66"))
			for k in 3:   # woven folds
				var x := -s * 0.12 + k * s * 0.12
				_line(c + Vector2(x * 0.45, -s * 0.3), c + Vector2(x * 1.4, s * 0.22), Color("3d3c80"), 1.6)
			_polyline(body + PackedVector2Array([body[0]]), Color("15143a"), 1.4)
			for k in 4:   # bellglass scallops
				var q := c + Vector2(-s * 0.24 + k * s * 0.16, s * 0.25)
				var cup := PackedVector2Array()
				for i in 7:
					var a := PI * float(i) / 6.0
					cup.append(q + Vector2(cos(a) * s * 0.08, sin(a) * s * 0.09))
				draw_colored_polygon(cup, Color("a9dcff"))
				_polyline(cup, Color("e8f7ff"), 1.0)
			for k in 7:   # silver running stitch
				var x0 := -s * 0.29 + k * s * 0.085
				_line(c + Vector2(x0, s * 0.17), c + Vector2(x0 + s * 0.05, s * 0.17), Color("d9dee6"), 1.2)
			_circle(c + Vector2(0, -s * 0.33), s * 0.065, Color("bfe6ff"))
			_circle(c + Vector2(-s * 0.02, -s * 0.35), s * 0.025, Color(1, 1, 1, 0.9))
		"circlet":
			# a slim engraved band seen at an angle, set with an amber stone
			_arc(c + Vector2(0, s * 0.04), s * 0.32, PI * 0.02, PI * 0.98, 16, Color("8c6b3c"), 3.0)
			_arc(c + Vector2(0, s * 0.04), s * 0.32, PI * 1.02, PI * 1.98, 16, Color("d8b46a"), 3.0)
			for k in 5:
				var a := PI * (1.2 + k * 0.15)
				_circle(c + Vector2(0, s * 0.04) + Vector2(cos(a), sin(a) * 0.98) * s * 0.32, s * 0.025, Color("2e3a6e"))
			var gem := PackedVector2Array([c + Vector2(0, -s * 0.42), c + Vector2(s * 0.09, -s * 0.28), c + Vector2(0, -s * 0.16), c + Vector2(-s * 0.09, -s * 0.28)])
			draw_colored_polygon(gem, Color("f0a53a"))
			_polyline(gem + PackedVector2Array([gem[0]]), Color("8a5212"), 1.2)
			_circle(c + Vector2(-s * 0.02, -s * 0.31), s * 0.025, Color(1, 0.95, 0.8))
		"shield":
			# a round plank buckler with an iron boss and a bound rim
			_circle(c, s * 0.38, Color("5e4a2e"))
			_circle(c, s * 0.33, Color("9a6b42"))
			for k in 3:
				var x := -s * 0.11 + k * s * 0.11
				_line(c + Vector2(x, -s * 0.31), c + Vector2(x, s * 0.31), Color("6e4a31"), 1.2)
			_arc(c, s * 0.355, 0, TAU, 28, Color("7c5c8e"), 2.2)
			_circle(c, s * 0.1, Color("8d969c"))
			_circle(c + Vector2(-s * 0.03, -s * 0.03), s * 0.035, Color(0.95, 0.97, 1.0, 0.9))

# Antialiased primitives keep the vector icons crisp at any UI scale.
func _line(a: Vector2, b: Vector2, color: Color, width: float = 1.0) -> void:
	draw_line(a, b, color, maxf(width, 1.0), true)


func _polyline(points: PackedVector2Array, color: Color, width: float = 1.0) -> void:
	draw_polyline(points, color, maxf(width, 1.0), true)


func _arc(center: Vector2, radius: float, start: float, end: float, points: int, color: Color, width: float = 1.0) -> void:
	draw_arc(center, radius, start, end, points, color, maxf(width, 1.0), true)


func _circle(center: Vector2, radius: float, color: Color) -> void:
	draw_circle(center, radius, color, true, -1.0, true)