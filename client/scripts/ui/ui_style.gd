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


## One item slot look for the satchel, strongbox and exchange: a filled
## river-green well with a bronze rim, a brass rim under the pointer, a
## sunken empty look when it cannot be used, and a light ring for focus.
static func slot_box(look: String) -> StyleBoxFlat:
	var sb := box(Hud.SLOT_FILLED, Color("6e5a36"), 7, 1, 2.0)
	match look:
		"hover":
			sb.bg_color = Color(0.15, 0.2, 0.17, 0.97)
			sb.border_color = EDGE_BRIGHT
		"pressed":
			sb.bg_color = Color(0.19, 0.24, 0.19, 0.98)
			sb.border_color = EDGE_BRIGHT
			sb.border_width_bottom = 2
		"disabled":
			sb.bg_color = Hud.SLOT_EMPTY
			sb.border_color = Color("2c443b")
		"focus":
			sb.bg_color = Color(0, 0, 0, 0)
			sb.border_color = FOCUS
			sb.set_border_width_all(2)
	return sb


## Gives a Button the shared slot look in every state.
static func style_slot(b: Button) -> void:
	for look: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(look, slot_box(look))
	b.add_theme_stylebox_override("hover_pressed", slot_box("pressed"))


## A theme for the centre windows (strongbox, exchange, trader, gear bench,
## dye book) so every plain button there is the same brass control as the
## HUD's own; toggles such as the amount picker show a brass top edge when
## chosen. Anything not set here falls through to the HUD theme.
static func counter_theme() -> Theme:
	var t := Theme.new()
	var pressed := box(WOOD_SELECTED, EDGE_BRIGHT, 6, 1, 6.0)
	pressed.border_width_top = 3
	var hover_pressed := pressed.duplicate() as StyleBoxFlat
	hover_pressed.bg_color = WOOD_SELECTED.lightened(0.06)
	t.set_stylebox("normal", "Button", box(WOOD_RAISED, EDGE, 6, 1, 6.0))
	t.set_stylebox("hover", "Button", box(WOOD_HOVER, EDGE_BRIGHT, 6, 1, 6.0))
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("hover_pressed", "Button", hover_pressed)
	t.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), FOCUS, 7, 2, 6.0))
	t.set_stylebox("disabled", "Button", box(WOOD, EDGE.darkened(0.3), 6, 1, 6.0))
	t.set_color("font_color", "Button", Hud.INK)
	t.set_color("font_hover_color", "Button", Color("fff6e0"))
	t.set_color("font_pressed_color", "Button", Hud.GOLD)
	t.set_color("font_hover_pressed_color", "Button", Hud.GOLD)
	t.set_color("font_focus_color", "Button", Hud.INK)
	t.set_color("font_disabled_color", "Button", Hud.INK_DIM.darkened(0.3))
	return t


## Lets keyboard users reach a window's control with Tab while a mouse
## click still hands Space and Enter back to the game.
static func reachable(c: Control) -> void:
	c.focus_mode = Control.FOCUS_ALL
	click_releases_focus(c)


## The first visible, enabled button under `node` that takes keyboard
## focus, in tree order, or null.
static func first_focusable(node: Node) -> Control:
	for child in node.get_children():
		var c := child as Control
		if c == null or not c.visible:
			continue
		if c is BaseButton and c.focus_mode == Control.FOCUS_ALL and not (c as BaseButton).disabled:
			return c
		var inner := first_focusable(c)
		if inner != null:
			return inner
	return null


## Where keyboard focus sits among the cells of `grids`, so a rebuild can
## put it back: [grid, cell name, index], or [] when focus is elsewhere.
static func focus_place(grids: Array) -> Array:
	for grid: Control in grids:
		if not grid.is_inside_tree():
			continue
		var held := grid.get_viewport().gui_get_focus_owner()
		if held != null and held.get_parent() == grid:
			return [grid, held.name, held.get_index()]
	return []


## Puts focus back after `grids` were rebuilt: the same cell, else the
## one now at its place (or the last), else the first cell of another
## grid, else `fallback`. A stack that ran out never drops focus to the game.
static func restore_focus(place: Array, grids: Array, fallback: Control) -> void:
	if place.is_empty():
		return
	var grid: Control = place[0]
	var same := grid.get_node_or_null(NodePath(str(place[1]))) as Control
	if same != null:
		same.grab_focus()
		return
	if grid.get_child_count() > 0:
		(grid.get_child(mini(int(place[2]), grid.get_child_count() - 1)) as Control).grab_focus()
		return
	for other: Control in grids:
		if other.get_child_count() > 0:
			(other.get_child(0) as Control).grab_focus()
			return
	if fallback != null and fallback.is_visible_in_tree():
		fallback.grab_focus()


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
