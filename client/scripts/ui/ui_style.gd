class_name UiStyle
extends RefCounted
## Shared look for the compact HUD: dark river green surfaces (Hud.PANEL),
## hammered bronze and brass for anything usable, linen text, and clear
## hover, focus and selection states. Kept in one place so
## tabs, page buttons and tooltips stay consistent.

const WOOD := Color(0.11, 0.085, 0.065, 0.92)
const WOOD_RAISED := Color(0.19, 0.145, 0.1, 0.96)
const WOOD_HOVER := Color(0.25, 0.19, 0.12, 0.98)
const WOOD_SELECTED := Color(0.3, 0.22, 0.12, 1.0)
const EDGE := Color("6e5330")
const EDGE_BRIGHT := Color("e2b664")
const FOCUS := Color("fff1c4")


static func box(bg: Color, border: Color, radius: int = 7, border_width: int = 1, margin: float = 6.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	sb.anti_aliasing = true
	return sb


## Styles a toggle tab: raised when idle, brighter on hover, a brass top edge
## when selected and a separate light ring for keyboard focus.
static func style_tab(b: Button) -> void:
	var normal := box(WOOD_RAISED, EDGE, 7, 1, 4.0)
	var hover := box(WOOD_HOVER, EDGE.lightened(0.25), 7, 1, 4.0)
	var pressed := box(WOOD_SELECTED, EDGE_BRIGHT, 7, 1, 4.0)
	pressed.border_width_top = 3
	var hover_pressed := pressed.duplicate()
	hover_pressed.bg_color = WOOD_SELECTED.lightened(0.06)
	var focus := box(Color(0, 0, 0, 0), FOCUS, 8, 2, 4.0)
	focus.expand_margin_left = 1
	focus.expand_margin_right = 1
	focus.expand_margin_top = 1
	focus.expand_margin_bottom = 1
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", hover_pressed)
	b.add_theme_stylebox_override("focus", focus)
	b.add_theme_stylebox_override("disabled", box(WOOD, EDGE.darkened(0.3), 7, 1, 4.0))


## Keeps a control reachable with Tab but lets go of focus after a mouse
## click, so Space (guard) and Enter (chat) still reach the game afterwards.
static func click_releases_focus(c: Control) -> void:
	c.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and not e.pressed:
			c.release_focus.call_deferred()
	)


## A plain text button inside a page (open journal, gear crafting).
static func style_button(b: Button) -> void:
	b.add_theme_stylebox_override("normal", box(WOOD_RAISED, EDGE, 6, 1, 6.0))
	b.add_theme_stylebox_override("hover", box(WOOD_HOVER, EDGE_BRIGHT, 6, 1, 6.0))
	b.add_theme_stylebox_override("pressed", box(WOOD_SELECTED, EDGE_BRIGHT, 6, 1, 6.0))
	b.add_theme_stylebox_override("focus", box(Color(0, 0, 0, 0), FOCUS, 7, 2, 6.0))
	b.add_theme_stylebox_override("disabled", box(WOOD, EDGE.darkened(0.3), 6, 1, 6.0))
	b.add_theme_color_override("font_color", Hud.INK)
	b.add_theme_color_override("font_hover_color", Color("fff6e0"))
	b.add_theme_color_override("font_pressed_color", Hud.GOLD)
	b.add_theme_color_override("font_focus_color", Hud.INK)
	b.add_theme_color_override("font_disabled_color", Hud.INK_DIM.darkened(0.3))
	b.add_theme_font_size_override("font_size", 14)
