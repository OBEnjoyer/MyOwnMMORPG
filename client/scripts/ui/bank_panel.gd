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
	close.focus_mode = Control.FOCUS_NONE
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
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(46, 0)
		b.button_pressed = n == amount
		b.pressed.connect(func() -> void: amount = n)
		picker.add_child(b)
		_amounts[n] = b
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 16)
	v.add_child(columns)
	_satchel = _column(columns, "Satchel", "SatchelItems")
	_vault = _column(columns, "Strongbox", "BankItems")
	_all = Button.new()
	_all.name = "DepositAll"
	_all.text = "Deposit satchel"
	_all.focus_mode = Control.FOCUS_NONE
	_all.pressed.connect(_deposit_all)
	v.add_child(_all)
	_note = Label.new()
	_note.name = "Note"
	_note.add_theme_font_size_override("font_size", 12)
	_note.add_theme_color_override("font_color", INK_DIM)
	v.add_child(_note)


func _column(parent: Control, heading: String, grid_name: String) -> GridContainer:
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
	box.add_child(grid)
	return grid


## Opens the strongbox for a snapshot; a server without banking does nothing.
func open(bank: Dictionary, inventory: Dictionary, here: bool) -> void:
	if bank.is_empty():
		return
	visible = true
	refresh(bank, inventory, here)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


## Updates both sides from a snapshot. `here` is whether the character is
## standing idle on the strongbox tile.
func refresh(bank: Dictionary, inventory: Dictionary, here: bool) -> void:
	if bank.is_empty():
		hide()
		return
	if int(bank.revision) != revision:
		pending = false   # the server answered (or someone else's move landed)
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
		_fill(_satchel, _items, "deposit")
		_fill(_vault, _bank, "withdraw")
	_update()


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
		var cell := Button.new()
		cell.name = "%s_%s" % [kind, id]
		cell.custom_minimum_size = Vector2(CELL, CELL)
		cell.focus_mode = Control.FOCUS_NONE
		cell.add_child(Glyph.new(str(Hud.ITEM_GLYPHS.get(id, "bell")), 30))
		var count := Label.new()
		count.name = "Count"
		count.add_theme_font_size_override("font_size", 13)
		count.add_theme_color_override("font_color", INK)
		count.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		count.position -= Vector2(4, 2)
		cell.add_child(count)
		cell.pressed.connect(_move.bind(kind, id))
		grid.add_child(cell)


func _update() -> void:
	var ready := _here and not pending
	for pair: Array in [[_satchel, _items, "deposit"], [_vault, _bank, "withdraw"]]:
		for cell: Button in (pair[0] as GridContainer).get_children():
			var id: String = cell.name.trim_prefix(pair[2] + "_")
			var held := int((pair[1] as Dictionary).get(id, 0))
			(cell.get_node("Count") as Label).text = str(held)
			cell.disabled = not ready
			cell.tooltip_text = "%s %s (%d)" % ["Deposit" if pair[2] == "deposit" else "Withdraw", Hud.ITEM_NAMES.get(id, id.capitalize()), held]
	_all.disabled = not ready or _items.is_empty()
	if not _here:
		_note.text = "Stand at your strongbox to move items."
	elif pending:
		_note.text = "Moving..."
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
