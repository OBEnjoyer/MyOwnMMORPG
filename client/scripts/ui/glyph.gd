class_name Glyph
extends Control
## Original vector icons drawn in code: resources, gathering tools, one icon
## per skill and connection states. Shapes differ per state so colour is never the only cue.

## Every drawable kind; anything else draws a neutral dot.
const KINDS := ["wood", "ore", "axe", "pick", "connected", "connecting", "offline", "fish", "herb", "bell",
	"crafting", "harmony", "cooking", "gardening", "weaving", "carpentry", "smithing", "engraving", "boatbuilding", "navigation", "restoration"]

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
			draw_line(c + Vector2(-s * 0.4, -s * 0.05), c + Vector2(s * 0.2, -s * 0.05), dark, 1.5)
			draw_line(c + Vector2(-s * 0.35, s * 0.08), c + Vector2(s * 0.15, s * 0.08), dark, 1.5)
			draw_circle(c + Vector2(s * 0.22, 0), s * 0.2, Color("d9b07a"))
			draw_arc(c + Vector2(s * 0.22, 0), s * 0.2, 0, TAU, 16, dark, 2.0)
			draw_arc(c + Vector2(s * 0.22, 0), s * 0.1, 0, TAU, 12, Color("b88a55"), 1.5)
		"ore":
			var pts := PackedVector2Array([c + Vector2(-s * 0.38, s * 0.22), c + Vector2(-s * 0.3, -s * 0.18), c + Vector2(-s * 0.02, -s * 0.36), c + Vector2(s * 0.34, -s * 0.16), c + Vector2(s * 0.38, s * 0.2), c + Vector2(0, s * 0.34)])
			draw_colored_polygon(pts, Color("8f8a80"))
			draw_polyline(pts + PackedVector2Array([pts[0]]), Color("5a564f"), 1.5)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.12, -s * 0.02), c + Vector2(0, -s * 0.22), c + Vector2(s * 0.14, -s * 0.04), c + Vector2(0.0, s * 0.12)]), Color("f0a050"))
			draw_colored_polygon(PackedVector2Array([c + Vector2(s * 0.14, s * 0.1), c + Vector2(s * 0.24, 0), c + Vector2(s * 0.28, s * 0.16)]), Color("e08a3c"))
		"axe":
			draw_line(c + Vector2(-s * 0.3, s * 0.36), c + Vector2(s * 0.2, -s * 0.3), Color("c49562"), 3.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(s * 0.06, -s * 0.34), c + Vector2(s * 0.38, -s * 0.38), c + Vector2(s * 0.34, -s * 0.02), c + Vector2(s * 0.18, -s * 0.12)]), Color("c9d1d4"))
		"pick":
			draw_line(c + Vector2(-s * 0.28, s * 0.36), c + Vector2(s * 0.12, -s * 0.22), Color("c49562"), 3.0)
			draw_arc(c + Vector2(s * 0.16, -s * 0.06), s * 0.32, deg_to_rad(200), deg_to_rad(340), 10, Color("a9b0b4"), 4.0)
		"connected":
			draw_circle(c, s * 0.3, Color("7fd17a"))
			draw_arc(c, s * 0.3, 0, TAU, 20, Color(0, 0, 0, 0.4), 1.5)
		"connecting":
			var t := Time.get_ticks_msec() / 1000.0
			draw_arc(c, s * 0.3, t * 4.0, t * 4.0 + PI * 1.4, 16, Color("f2c14e"), 3.0)
			queue_redraw()
		"offline":
			draw_line(c + Vector2(-s * 0.25, -s * 0.25), c + Vector2(s * 0.25, s * 0.25), Color("ef6b5e"), 3.5)
			draw_line(c + Vector2(s * 0.25, -s * 0.25), c + Vector2(-s * 0.25, s * 0.25), Color("ef6b5e"), 3.5)
		"fish":
			var body := PackedVector2Array()
			for i in 12:
				var a := float(i) / 12.0 * TAU
				body.append(c + Vector2(cos(a) * s * 0.3 - s * 0.05, sin(a) * s * 0.14))
			draw_colored_polygon(body, Color("9fc3d6"))
			draw_colored_polygon(PackedVector2Array([c + Vector2(s * 0.22, 0), c + Vector2(s * 0.42, -s * 0.16), c + Vector2(s * 0.42, s * 0.16)]), Color("7aa3b8"))
			draw_circle(c + Vector2(-s * 0.22, -s * 0.03), s * 0.035, Color("1e2a30"))
		"herb":
			draw_line(c + Vector2(0, s * 0.38), c + Vector2(0, -s * 0.2), Color("4f8a3a"), 2.0)
			for k in 3:
				var y := s * (0.2 - k * 0.18)
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, y), c + Vector2(-s * 0.28, y - s * 0.1), c + Vector2(-s * 0.1, y - s * 0.02)]), Color("7bb54a"))
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, y - s * 0.06), c + Vector2(s * 0.28, y - s * 0.16), c + Vector2(s * 0.1, y - s * 0.08)]), Color("6aa443"))
			draw_circle(c + Vector2(0, -s * 0.26), s * 0.07, Color("c77dd9"))
		"bell":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.3, s * 0.22), c + Vector2(-s * 0.2, -s * 0.12), c + Vector2(0, -s * 0.3), c + Vector2(s * 0.2, -s * 0.12), c + Vector2(s * 0.3, s * 0.22)]), Color("d9a441"))
			draw_circle(c + Vector2(0, s * 0.28), s * 0.07, Color("8a6420"))
		"crafting":
			# hammer over a chisel
			draw_line(c + Vector2(-s * 0.3, s * 0.34), c + Vector2(s * 0.12, -s * 0.1), Color("c49562"), 3.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(s * 0.02, -s * 0.3), c + Vector2(s * 0.36, -s * 0.02), c + Vector2(s * 0.24, s * 0.1), c + Vector2(-s * 0.1, -s * 0.18)]), Color("b8c0c4"))
			draw_line(c + Vector2(s * 0.3, s * 0.36), c + Vector2(-s * 0.05, s * 0.02), Color("8a9296"), 2.0)
		"harmony":
			# tuning fork with a ring of sound
			draw_line(c + Vector2(0, s * 0.38), c + Vector2(0, s * 0.05), Color("d9a441"), 2.5)
			draw_arc(c + Vector2(0, -s * 0.05), s * 0.12, 0, PI, 10, Color("d9a441"), 2.5)
			draw_line(c + Vector2(-s * 0.12, -s * 0.05), c + Vector2(-s * 0.12, -s * 0.34), Color("d9a441"), 2.5)
			draw_line(c + Vector2(s * 0.12, -s * 0.05), c + Vector2(s * 0.12, -s * 0.34), Color("d9a441"), 2.5)
			draw_arc(c + Vector2(0, -s * 0.2), s * 0.3, deg_to_rad(-40), deg_to_rad(40), 8, Color("9fc3d6"), 1.5)
			draw_arc(c + Vector2(0, -s * 0.2), s * 0.3, deg_to_rad(140), deg_to_rad(220), 8, Color("9fc3d6"), 1.5)
		"cooking":
			# pot over flame with steam
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.3, -s * 0.05), c + Vector2(s * 0.3, -s * 0.05), c + Vector2(s * 0.24, s * 0.22), c + Vector2(-s * 0.24, s * 0.22)]), Color("5a5650"))
			draw_line(c + Vector2(-s * 0.36, -s * 0.05), c + Vector2(s * 0.36, -s * 0.05), Color("8a857c"), 2.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.1, s * 0.4), c + Vector2(0, s * 0.26), c + Vector2(s * 0.1, s * 0.4)]), Color("f0a050"))
			for k in 2:
				var x := s * (-0.1 + k * 0.2)
				draw_arc(c + Vector2(x, -s * 0.2), s * 0.06, PI * 0.5, PI * 1.5, 6, Color(0.9, 0.9, 0.9, 0.8), 1.5)
				draw_arc(c + Vector2(x, -s * 0.32), s * 0.06, -PI * 0.5, PI * 0.5, 6, Color(0.9, 0.9, 0.9, 0.8), 1.5)
		"gardening":
			# seedling in a mound
			draw_arc(c + Vector2(0, s * 0.42), s * 0.36, PI * 1.15, PI * 1.85, 12, Color("7a5236"), 4.0)
			draw_line(c + Vector2(0, s * 0.2), c + Vector2(0, -s * 0.12), Color("4f8a3a"), 2.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.08), c + Vector2(-s * 0.3, -s * 0.22), c + Vector2(-s * 0.08, -s * 0.02)]), Color("7bb54a"))
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.12), c + Vector2(s * 0.28, -s * 0.34), c + Vector2(s * 0.1, -s * 0.06)]), Color("8cc456"))
		"weaving":
			# spool with a trailing thread
			draw_rect(Rect2(c + Vector2(-s * 0.14, -s * 0.26), Vector2(s * 0.28, s * 0.52)), Color("c2483d"))
			draw_rect(Rect2(c + Vector2(-s * 0.22, -s * 0.32), Vector2(s * 0.44, s * 0.08)), Color("9a6b42"))
			draw_rect(Rect2(c + Vector2(-s * 0.22, s * 0.24), Vector2(s * 0.44, s * 0.08)), Color("9a6b42"))
			for k in 4:
				var y := s * (-0.18 + k * 0.12)
				draw_line(c + Vector2(-s * 0.14, y), c + Vector2(s * 0.14, y + s * 0.04), Color("e8786c"), 1.0)
			draw_arc(c + Vector2(s * 0.28, s * 0.0), s * 0.14, -PI * 0.5, PI * 0.6, 8, Color("c2483d"), 1.5)
		"carpentry":
			# hand saw
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.22, -s * 0.14), c + Vector2(s * 0.4, s * 0.12), c + Vector2(s * 0.34, s * 0.24), c + Vector2(-s * 0.24, s * 0.06)]), Color("c9d1d4"))
			for k in 6:
				var p := c + Vector2(-s * 0.2 + k * s * 0.1, s * 0.07 + k * s * 0.03)
				draw_line(p, p + Vector2(s * 0.03, s * 0.06), Color("8a9296"), 1.0)
			draw_rect(Rect2(c + Vector2(-s * 0.42, -s * 0.26), Vector2(s * 0.22, s * 0.3)), Color("9a6b42"))
		"smithing":
			# anvil
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.4, -s * 0.12), c + Vector2(s * 0.3, -s * 0.12), c + Vector2(s * 0.3, s * 0.0), c + Vector2(s * 0.1, s * 0.06), c + Vector2(s * 0.14, s * 0.22), c + Vector2(-s * 0.18, s * 0.22), c + Vector2(-s * 0.12, s * 0.06), c + Vector2(-s * 0.3, -s * 0.02)]), Color("6a6f73"))
			draw_rect(Rect2(c + Vector2(-s * 0.26, s * 0.22), Vector2(s * 0.48, s * 0.1)), Color("4a4e52"))
			draw_circle(c + Vector2(s * 0.1, -s * 0.28), s * 0.05, Color("f0a050"))
			draw_circle(c + Vector2(-s * 0.06, -s * 0.32), s * 0.035, Color("f2c14e"))
		"engraving":
			# burin cutting a curl into a plate
			draw_rect(Rect2(c + Vector2(-s * 0.36, -s * 0.02), Vector2(s * 0.56, s * 0.34)), Color("d9a441"))
			draw_arc(c + Vector2(-s * 0.08, s * 0.15), s * 0.1, 0, PI * 1.5, 10, Color("8a6420"), 1.5)
			draw_line(c + Vector2(s * 0.02, s * 0.15), c + Vector2(s * 0.38, -s * 0.34), Color("c9d1d4"), 2.5)
			draw_line(c + Vector2(s * 0.3, -s * 0.24), c + Vector2(s * 0.42, -s * 0.4), Color("9a6b42"), 4.0)
		"boatbuilding":
			# hull with ribs and mast
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.4, s * 0.05), c + Vector2(s * 0.4, s * 0.05), c + Vector2(s * 0.26, s * 0.3), c + Vector2(-s * 0.26, s * 0.3)]), Color("9a6b42"))
			for k in 3:
				draw_line(c + Vector2(-s * 0.18 + k * s * 0.18, s * 0.06), c + Vector2(-s * 0.14 + k * s * 0.14, s * 0.29), Color("6e4a31"), 1.5)
			draw_line(c + Vector2(0, s * 0.05), c + Vector2(0, -s * 0.4), Color("6e4a31"), 2.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(s * 0.03, -s * 0.36), c + Vector2(s * 0.3, -s * 0.04), c + Vector2(s * 0.03, -s * 0.04)]), Color("efe6d2"))
		"navigation":
			# compass rose
			draw_arc(c, s * 0.36, 0, TAU, 24, Color("d9a441"), 2.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.32), c + Vector2(s * 0.08, 0), c + Vector2(-s * 0.08, 0)]), Color("c2483d"))
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, s * 0.32), c + Vector2(s * 0.08, 0), c + Vector2(-s * 0.08, 0)]), Color("e8e2d4"))
			draw_circle(c, s * 0.04, Color("3a332c"))
		"restoration":
			# mason's trowel over a mended brick course
			for k in 2:
				draw_rect(Rect2(c + Vector2(-s * 0.4 + k * s * 0.26, s * 0.12), Vector2(s * 0.24, s * 0.12)), Color("b9573a"))
			draw_rect(Rect2(c + Vector2(-s * 0.28, s * 0.26), Vector2(s * 0.24, s * 0.12)), Color("a34a30"))
			draw_rect(Rect2(c + Vector2(-s * 0.02, s * 0.26), Vector2(s * 0.24, s * 0.12)), Color("d07a52"))
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.1, -s * 0.02), c + Vector2(s * 0.36, -s * 0.2), c + Vector2(s * 0.22, s * 0.04)]), Color("c9d1d4"))
			draw_line(c + Vector2(-s * 0.06, -s * 0.04), c + Vector2(-s * 0.3, -s * 0.34), Color("9a6b42"), 3.0)
		_:
			if not kind in KINDS:
				draw_circle(c, s * 0.12, Color("cbb994"))
