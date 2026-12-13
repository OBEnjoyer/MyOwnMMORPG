class_name BankPanel
extends PanelContainer
## A character's private strongbox (DEV-008): the satchel on the left, the
## strongbox on the right. Clicking an item moves the chosen amount across;
## "Deposit satchel" empties the satchel. Worn gear is not in the satchel and
## stays worn. Buttons only request a transfer: the server checks the tile,
## stock and revision. While a request is in flight every control waits
## for a newer revision, so a double click cannot send the same move twice.

signal transfer_requested(kind: String, id: String, count: int, revision: int)
signal deposit_all_requested(revision: int)

const INK := Color("f6ead2")
const INK_DIM := Color("cbb994")
const GOLD := Color("e2b664")
const AMOUNTS := [1, 5, 10, 0]   # 0 = all of that item
const COLUMNS := 4
const CELL := 56.0
const PENDING_SECONDS := 3.0   # give up waiting for an answer that never came
const EDGE_CLEAR := 70.0   # kept free above and below the centred panel
const MIN_ROOM := 2 * (CELL + 4)   # at least two rows of stacks stay visible

var amount := 1
var revision := -1
var pending := false
var builds := 0
var _pending_left := 0.0
var _here := false
var _items := {}
var _bank := {}
var _layout := ""
var _note: Label
var _satchel: GridContainer
var _vault: GridContainer
var _all: Button
var _amounts := {}
var _scrolls: Array[ScrollContainer] = []
var _fitted_height := 0.0
var _notice := ""


func _init() -> void:
	name = "Bank"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var title := Label.new()
	title.text = "Your strongbox"
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.name = "Close"
	close.text = "\u00d7"
	close.tooltip_text = "Close (Esc)"
	UiStyle.reachable(close)
	close.pressed.connect(hide)
	head.add_child(close)
	var picker := HBoxContainer.new()
	picker.name = "Amounts"
	v.add_child(picker)
	var caption := Label.new()
	caption.text = "Move:"
	caption.add_theme_color_override("font_color", INK_DIM)
	picker.add_child(caption)
	var group := ButtonGroup.new()
	for n: int in AMOUNTS:
		var b := Button.new()
		b.name = "Amount%s" % ("All" if n == 0 else str(n))
		b.text = "All" if n == 0 else str(n)
		b.toggle_mode = true
		b.button_group = group
		UiStyle.reachable(b)
		b.custom_minimum_size = Vector2(46, 0)
		b.button_pressed = n == amount
		b.pressed.connect(func() -> void:
			amount = n
			_update()   # tooltips and the focus note name the new amount
		)
		picker.add_child(b)
		_amounts[n] = b
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 16)
	v.add_child(columns)
	_satchel = _column(columns, "Satchel", "SatchelItems", "SatchelScroll")
	_vault = _column(columns, "Strongbox", "BankItems", "BankScroll")
	_all = Button.new()
	_all.name = "DepositAll"
	_all.text = "Deposit satchel"
	UiStyle.reachable(_all)
	_all.pressed.connect(_deposit_all)
	v.add_child(_all)
	_note = Label.new()
	_note.name = "Note"
	_note.add_theme_font_size_override("font_size", 12)
	_note.add_theme_color_override("font_color", INK_DIM)
	v.add_child(_note)


func _column(parent: Control, heading: String, grid_name: String, scroll_name: String) -> GridContainer:
	var box := VBoxContainer.new()
	parent.add_child(box)
	var label := Label.new()
	label.text = heading
	label.add_theme_color_override("font_color", GOLD)
	box.add_child(label)
	var grid := GridContainer.new()
	grid.name = grid_name
	grid.columns = COLUMNS
	grid.custom_minimum_size = Vector2(COLUMNS * (CELL + 4), CELL)
	var scroll := ScrollContainer.new()
	scroll.name = scroll_name
	scroll.follow_focus = true   # Tab through a long strongbox keeps the stack in view
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.x = COLUMNS * (CELL + 4) + 14   # room for the scroll bar
	box.add_child(scroll)
	scroll.add_child(grid)
	_scrolls.append(scroll)
	return grid


## Opens the strongbox for a snapshot; a server without banking does nothing.
func open(bank: Dictionary, inventory: Dictionary, here: bool) -> void:
	if bank.is_empty():
		return
	visible = true
	_notice = ""
	refresh(bank, inventory, here)
	_fit()


## Updates both sides from a snapshot. `here` is whether the character is
## standing idle on the strongbox tile.
func refresh(bank: Dictionary, inventory: Dictionary, here: bool) -> void:
	if bank.is_empty():
		hide()
		return
	if int(bank.revision) != revision:
		pending = false   # the server answered (or someone else's move landed)
		_notice = ""
	revision = int(bank.revision)
	_here = here
	_items = {}
	for k: String in inventory:
		if int(inventory[k]) > 0:
			_items[k] = int(inventory[k])
	_bank = bank.items
	var layout := "%s|%s" % [_keys(_items), _keys(_bank)]
	if layout != _layout:
		_layout = layout
		builds += 1
		var place := UiStyle.focus_place([_satchel, _vault])
		_fill(_satchel, _items, "deposit")
		_fill(_vault, _bank, "withdraw")
		UiStyle.restore_focus(place, [_satchel, _vault], _amounts[amount])
		_fit()
	elif is_inside_tree() and get_viewport_rect().size.y != _fitted_height:
		_fit()
	_update()


## The server refused the last move (for example a stale revision): free the
## controls at once and show its reason until the next change.
func release(reason: String) -> void:
	if not pending:
		return
	pending = false
	_notice = reason
	_update()


## Lets long stacks scroll instead of running off a short screen.
func _fit() -> void:
	var want := 0.0
	for scroll: ScrollContainer in _scrolls:
		want = maxf(want, scroll.get_child(0).get_combined_minimum_size().y)
	var room := 400.0
	if is_inside_tree():
		_fitted_height = get_viewport_rect().size.y
		for scroll: ScrollContainer in _scrolls:
			scroll.custom_minimum_size.y = 0.0
			scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		var chrome := get_combined_minimum_size().y   # everything but the stacks
		room = maxf(_fitted_height - 2.0 * EDGE_CLEAR - chrome, MIN_ROOM)
	for scroll: ScrollContainer in _scrolls:
		scroll.custom_minimum_size.y = minf(want, room)
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if want > room else ScrollContainer.SCROLL_MODE_DISABLED
	if is_inside_tree():
		size = Vector2.ZERO   # shrink to the new minimum, then centre again
		set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


static func _keys(d: Dictionary) -> String:
	var k := d.keys()
	k.sort()
	return ",".join(k)


func _fill(grid: GridContainer, items: Dictionary, kind: String) -> void:
	for c in grid.get_children():
		c.free()
	var keys := items.keys()
	keys.sort()
	for id: String in keys:
		var cell := item_cell("%s_%s" % [kind, id], id)
		cell.pressed.connect(_move.bind(kind, id))
		cell.focus_entered.connect(_refresh_note)
		cell.focus_exited.connect(_refresh_note)
		grid.add_child(cell)


## Focus moved between stacks: say what Enter does (after any rebuild).
func _refresh_note() -> void:
	_update.call_deferred()


## A framed item slot shared by the strongbox and the exchange: the icon is
## centred and the count (child "Count") sits in the bottom-right corner,
## both inside the cell whatever its final size (as in the satchel).
static func item_cell(cell_name: String, id: String) -> Button:
	var cell := Button.new()
	cell.name = cell_name
	cell.custom_minimum_size = Vector2(CELL, CELL)
	UiStyle.style_slot(cell)
	UiStyle.reachable(cell)   # Tab reaches every stack; Enter moves it
	var middle := CenterContainer.new()
	middle.name = "Icon"
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var icon := Glyph.new(str(Hud.ITEM_GLYPHS.get(id, "bell")), CELL - 20.0)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.modulate = Hud.TIER_TINTS.get(id, Color.WHITE)
	middle.add_child(icon)
	cell.add_child(middle)
	var count := Label.new()
	count.name = "Count"
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	count.add_theme_font_size_override("font_size", 14)
	count.add_theme_color_override("font_color", INK)
	count.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	count.add_theme_constant_override("outline_size", 4)
	count.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	count.offset_right = -5.0
	count.offset_bottom = -2.0
	cell.add_child(count)
	return cell


## The satchel's slot look (kept for callers that frame a single offer).
static func _cell_style(look: String) -> StyleBoxFlat:
	return UiStyle.slot_box(look)


## "Alder logs  x12": the item's name and exact count, the first line of
## a cell's tooltip and of the note a focused cell shows.
static func stack_line(id: String, held: int) -> String:
	return "%s  \u00d7%d" % [Hud.ITEM_NAMES.get(id, id.capitalize()), held]


## The button keyboard focus starts on when Tab steps into the strongbox:
## the first stack that can move, else the first control that can.
func first_focus() -> Control:
	for grid: GridContainer in [_satchel, _vault]:
		for cell: Button in grid.get_children():
			if not cell.disabled:
				return cell
	return UiStyle.first_focusable(self)


func _update() -> void:
	var ready := _here and not pending
	var focused: Button = null
	for pair: Array in [[_satchel, _items, "deposit"], [_vault, _bank, "withdraw"]]:
		for cell: Button in (pair[0] as GridContainer).get_children():
			var id: String = cell.name.trim_prefix(pair[2] + "_")
			var held := int((pair[1] as Dictionary).get(id, 0))
			(cell.get_node("Count") as Label).text = Hud.short_count(held)   # always fits the corner
			cell.disabled = not ready
			(cell.get_node("Icon") as Control).modulate.a = 1.0 if ready else 0.55
			var act := "%s %d" % [pair[2], count_for(held)]
			cell.tooltip_text = "%s\n%s" % [stack_line(id, held), ("Click to " + act) if ready else ("Moving..." if pending else "Stand at your strongbox")]
			cell.set_meta("act", act)
			if cell.has_focus():
				focused = cell
	_all.disabled = not ready or _items.is_empty()
	if not _here:
		_note.text = "Stand at your strongbox to move items."
	elif pending:
		_note.text = "Moving..."
	elif _notice != "":
		_note.text = _notice
	elif focused != null:   # what Enter does, for keyboard players without tooltips
		_note.text = "%s: Enter to %s" % [focused.tooltip_text.get_slice("\n", 0), str(focused.get_meta("act"))]
	else:
		_note.text = "Private to this character. Worn gear stays worn."


## The count a click moves: the chosen amount, capped at what is there.
func count_for(held: int) -> int:
	return clampi(held if amount == 0 else mini(amount, held), 0, 9999)


func _move(kind: String, id: String) -> void:
	if pending or not _here:
		return
	var held := int((_items if kind == "deposit" else _bank).get(id, 0))
	var n := count_for(held)
	if n <= 0:
		return
	_wait()
	transfer_requested.emit(kind, id, n, revision)


func _deposit_all() -> void:
	if pending or not _here or _items.is_empty():
		return
	_wait()
	deposit_all_requested.emit(revision)


func _wait() -> void:
	pending = true
	_pending_left = PENDING_SECONDS
	_update()


func _process(delta: float) -> void:
	if pending:
		_pending_left -= delta
		if _pending_left <= 0.0:
			pending = false   # no new revision came: let the player try again
			_update()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_pressed() and (event as InputEventKey).keycode == KEY_ESCAPE:
		hide()
		get_viewport().set_input_as_handled()
