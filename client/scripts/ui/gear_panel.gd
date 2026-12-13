class_name GearPanel
extends PanelContainer
## Gear crafting at the village workbench (DEV-015). Each server recipe is a
## row named gear_<id> with its slot, effect, skill tier, materials, time and
## XP, and a Craft button named Craft. The row says why a craft is not ready
## (skill level, missing materials, already owned) before anything is sent;
## the server still decides. Rows are rebuilt only when the recipe list
## changes, so a press that spans a snapshot lands.

signal craft_requested(id: String)

const INK := Color("f6ead2")
const INK_DIM := Color("cbb994")
const GOLD := Color("e2b664")
const WARN := Color("ffac86")
const GOOD := Color("9fe0a0")
const TICK_SECONDS := 0.25
const EDGE_CLEAR := 150.0   # kept free above and below the centred panel (action bar, banner)
const SLOT_TITLES := {"hand": "Hand", "body": "Body", "amulet": "Amulet", "boots": "Boots",
	"gloves": "Gloves", "cape": "Cape", "trinket": "Trinket", "head": "Head", "shield": "Shield"}

var builds := 0
var _scroll: ScrollContainer
var _rows: VBoxContainer
var _empty: Label
var _layout := ""
var _fitted_height := 0.0


func _init() -> void:
	name = "GearCrafting"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(470, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	head.add_child(Glyph.new("smithing", 26))
	var title := Label.new()
	title.name = "Title"
	title.text = "Gear crafting"
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.name = "Close"
	close.text = "\u00d7"
	close.tooltip_text = "Close (Esc)"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(hide)
	head.add_child(close)
	var note := Label.new()
	note.name = "Note"
	note.text = "Made at the workbench. One of each piece; gear only matters in battle."
	note.add_theme_font_size_override("font_size", 13)
	note.add_theme_color_override("font_color", INK_DIM)
	note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(note)
	_empty = Label.new()
	_empty.name = "Empty"
	_empty.text = "No gear patterns are known in this village yet."
	_empty.add_theme_color_override("font_color", INK_DIM)
	v.add_child(_empty)
	_scroll = ScrollContainer.new()
	_scroll.name = "RecipeScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.name = "Recipes"
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 6)
	_scroll.add_child(_rows)


func toggle() -> void:
	visible = not visible


## recipes: state.gear_recipes. inventory: item -> count. levels: skill -> level.
## owned: item ids currently worn (they count as the one copy you may hold).
func refresh(recipes: Array, inventory: Dictionary, levels: Dictionary, owned: Array) -> void:
	var layout := ""
	for r: Dictionary in recipes:
		layout += "|%s:%s:%s" % [r.id, r.name, r.slot]
	var rebuilt := layout != _layout
	if rebuilt:
		_layout = layout
		_rebuild(recipes)
	_empty.visible = recipes.is_empty()
	for r: Dictionary in recipes:
		var row := _rows.get_node_or_null("gear_" + str(r.id))
		if row != null:
			_update_row(row, r, inventory, levels, owned)
	if rebuilt or (is_inside_tree() and get_viewport_rect().size.y != _fitted_height):
		_fit()


## Why a recipe cannot be crafted now, or "" when it can.
static func blocker(r: Dictionary, inventory: Dictionary, levels: Dictionary, owned: Array) -> String:
	var have := int(levels.get(r.skill, 1))
	if have < int(r.level):
		return "Needs %s level %d (you have %d)" % [str(r.skill).capitalize(), int(r.level), have]
	if owned.has(r.id) or int(inventory.get(r.id, 0)) > 0:
		return "You already have a %s" % r.name
	var missing: PackedStringArray = []
	for item: String in r.inputs:
		var short := int(r.inputs[item]) - int(inventory.get(item, 0))
		if short > 0:
			missing.append("%d %s" % [short, Hud.ITEM_NAMES.get(item, item.capitalize())])
	if not missing.is_empty():
		return "Missing " + ", ".join(missing)
	return ""


func _rebuild(recipes: Array) -> void:
	builds += 1
	for c in _rows.get_children():
		c.free()
	for r: Dictionary in recipes:
		_rows.add_child(_recipe_row(r))


func _recipe_row(r: Dictionary) -> Control:
	var row := PanelContainer.new()
	row.name = "gear_" + str(r.id)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.2, 0.15, 0.1, 0.7)
	box.set_corner_radius_all(6)
	box.set_content_margin_all(8)
	row.add_theme_stylebox_override("panel", box)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	row.add_child(h)
	var icon := Glyph.new(str(Hud.ITEM_GLYPHS.get(r.id, Hud.SLOT_GLYPHS.get(r.slot, "bell"))), 40)
	icon.modulate = Hud.TIER_TINTS.get(r.id, Color.WHITE)
	icon.name = "Icon"
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(icon)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 1)
	h.add_child(text)
	var title := Label.new()
	title.name = "Name"
	title.text = "%s   \u00b7   %s" % [r.name, SLOT_TITLES.get(r.slot, str(r.slot).capitalize())]
	title.add_theme_color_override("font_color", INK)
	text.add_child(title)
	for part: String in ["Effect", "Needs", "Materials", "Status"]:
		var l := Label.new()
		l.name = part
		l.add_theme_font_size_override("font_size", 13)
		l.add_theme_color_override("font_color", INK_DIM)
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if part == "Materials":   # wraps rather than hiding the last ingredients
			l.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.mouse_filter = Control.MOUSE_FILTER_PASS
		text.add_child(l)
	var b := Button.new()
	b.name = "Craft"
	b.text = "Craft"
	b.custom_minimum_size = Vector2(76, 34)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_ALL
	var id: String = r.id
	b.pressed.connect(func() -> void: craft_requested.emit(id))
	h.add_child(b)
	return row


func _update_row(row: Node, r: Dictionary, inventory: Dictionary, levels: Dictionary, owned: Array) -> void:
	var text := row.get_child(0).get_child(1)
	(text.get_node("Effect") as Label).text = str(r.effect) if str(r.effect) != "" else "No battle effect listed"
	var lvl := int(levels.get(r.skill, 1))
	var needs: Label = text.get_node("Needs")
	needs.text = "%s level %d   \u00b7   %.2f s   \u00b7   +%d XP" % [str(r.skill).capitalize(), int(r.level), int(r.steps) * TICK_SECONDS, int(r.xp)]
	needs.add_theme_color_override("font_color", INK_DIM if lvl >= int(r.level) else WARN)
	var parts: PackedStringArray = []
	for item: String in r.inputs:
		parts.append("%d %s (have %d)" % [int(r.inputs[item]), Hud.ITEM_NAMES.get(item, item.capitalize()), int(inventory.get(item, 0))])
	var mats: Label = text.get_node("Materials")
	mats.text = ", ".join(parts)
	mats.tooltip_text = "\n".join(parts)
	var why := blocker(r, inventory, levels, owned)
	var status: Label = text.get_node("Status")
	status.text = why if why != "" else "Ready to craft"
	status.add_theme_color_override("font_color", WARN if why != "" else GOOD)
	var b: Button = row.get_child(0).get_node("Craft")
	if b.disabled != (why != ""):
		b.disabled = why != ""
	var tip := why if why != "" else "Craft %s at the workbench" % r.name
	if b.tooltip_text != tip:
		b.tooltip_text = tip


func _fit() -> void:
	var want := _rows.get_combined_minimum_size().y
	var room := 420.0
	if is_inside_tree():
		_fitted_height = get_viewport_rect().size.y
		var chrome := get_combined_minimum_size().y - _scroll.get_combined_minimum_size().y   # header and padding
		room = maxf(_fitted_height - 2.0 * EDGE_CLEAR - chrome, 160.0)
	_scroll.custom_minimum_size.y = minf(want, room)
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if want > room else ScrollContainer.SCROLL_MODE_DISABLED
	if is_inside_tree():
		size = Vector2.ZERO
		set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_pressed() and (event as InputEventKey).keycode == KEY_ESCAPE:
		hide()
		get_viewport().set_input_as_handled()
