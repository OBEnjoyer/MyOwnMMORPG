class_name ExchangePanel
extends PanelContainer
## A village exchange between two neighbours (DEV-008 exchange v1), drawn from
## state.exchange. Three faces: an invitation to accept or decline, a wait
## for the partner to accept, and the editor where each side offers one
## satchel stack and both confirm. Every button only asks: the server checks
## neighbours, stock and revisions and settles both sides at once. Nothing is
## ever confirmed for the player, and when the partner changes their offer
## Confirm stays locked for a moment so a last-second swap cannot be clicked
## through. Tokens are echoed to the server, never shown.

signal join_requested(token: String)
signal cancel_requested(token: String)
signal offer_requested(token: String, revision: int, id: String, count: int)
signal confirm_requested(token: String, revision: int)

const INK := Color("f6ead2")
const INK_DIM := Color("cbb994")
const GOLD := Color("e2b664")
const CHANGED := Color("f0a050")
const AMOUNTS := [1, 5, 10, 0]   # 0 = the whole stack
const COLUMNS := 6
const SECONDS_PER_TICK := 0.25   # the server's fixed step
const PENDING_SECONDS := 3.0     # give up waiting for an answer that never came
const SWAP_LOCK := 2.0           # Confirm waits this long after the partner edits

var amount := 1
var token := ""
var revision := -1
var phase := ""
var partner := ""
var pending := false
var lock_left := 0.0
var builds := 0
var _pending_left := 0.0
var _seconds_left := 0.0
var _mine := {}
var _theirs := {}
var _items := {}
var _layout := ""
var _notice := ""
var _title: Label
var _prompt: Label
var _clock: Label
var _editor: VBoxContainer
var _invite_row: HBoxContainer
var _mine_cell: Control
var _theirs_cell: Control
var _theirs_heading: Label
var _satchel: GridContainer
var _confirm: Button
var _accept: Button
var _cancel: Button
var _note: Label


func _init() -> void:
	name = "Exchange"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	_title = Label.new()
	_title.name = "Title"
	_title.add_theme_font_size_override("font_size", 20)
	_title.add_theme_color_override("font_color", GOLD)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_clock = Label.new()
	_clock.name = "Clock"
	_clock.add_theme_font_size_override("font_size", 13)
	_clock.add_theme_color_override("font_color", INK_DIM)
	head.add_child(_clock)
	_prompt = Label.new()
	_prompt.name = "Prompt"
	_prompt.add_theme_color_override("font_color", INK)
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prompt.custom_minimum_size.x = 380
	v.add_child(_prompt)

	_editor = VBoxContainer.new()
	_editor.name = "Editor"
	_editor.add_theme_constant_override("separation", 8)
	v.add_child(_editor)
	var offers := HBoxContainer.new()
	offers.add_theme_constant_override("separation", 18)
	_editor.add_child(offers)
	_mine_cell = _offer_column(offers, "You give", "MineOffer").get_meta("cell")
	var theirs_box := _offer_column(offers, "", "TheirsOffer")
	_theirs_cell = theirs_box.get_meta("cell")
	_theirs_heading = theirs_box.get_meta("heading")
	var picker := HBoxContainer.new()
	picker.name = "Amounts"
	_editor.add_child(picker)
	var caption := Label.new()
	caption.text = "Offer from your satchel:"
	caption.add_theme_color_override("font_color", INK_DIM)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.add_child(caption)
	var group := ButtonGroup.new()
	for n: int in AMOUNTS:
		var b := Button.new()
		b.name = "Amount%s" % ("All" if n == 0 else str(n))
		b.text = "All" if n == 0 else str(n)
		b.toggle_mode = true
		b.button_group = group
		UiStyle.reachable(b)
		b.custom_minimum_size = Vector2(42, 0)
		b.button_pressed = n == amount
		b.pressed.connect(func() -> void:
			amount = n
			_update()   # tooltips and the focus note name the new amount
		)
		picker.add_child(b)
	_satchel = GridContainer.new()
	_satchel.name = "SatchelItems"
	_satchel.columns = COLUMNS
	_editor.add_child(_satchel)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(buttons)
	_accept = _button(buttons, "Accept", "Open the exchange with this villager")
	_accept.pressed.connect(_join)
	_confirm = _button(buttons, "Confirm", "")
	_confirm.pressed.connect(_confirm_offers)
	_cancel = _button(buttons, "Cancel", "Close without exchanging anything")
	_cancel.pressed.connect(_cancel_exchange)
	_note = Label.new()
	_note.name = "Note"
	_note.add_theme_font_size_override("font_size", 12)
	_note.add_theme_color_override("font_color", INK_DIM)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_note)


func _offer_column(parent: Control, heading: String, cell_name: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(box)
	var label := Label.new()
	label.name = cell_name + "Heading"
	label.text = heading
	label.add_theme_color_override("font_color", GOLD)
	box.add_child(label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	var cell := PanelContainer.new()
	cell.name = cell_name
	cell.custom_minimum_size = Vector2(BankPanel.CELL, BankPanel.CELL)
	cell.add_theme_stylebox_override("panel", BankPanel._cell_style("normal"))
	var middle := CenterContainer.new()
	middle.name = "Icon"
	cell.add_child(middle)
	row.add_child(cell)
	var text := Label.new()
	text.name = "Text"
	text.add_theme_color_override("font_color", INK)
	text.custom_minimum_size.x = 150
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text)
	cell.set_meta("text", text)
	box.set_meta("cell", cell)
	box.set_meta("heading", label)
	return box


func _button(parent: Control, label: String, tip: String) -> Button:
	var b := Button.new()
	b.name = label
	b.text = label
	b.tooltip_text = tip
	UiStyle.reachable(b)
	b.custom_minimum_size = Vector2(96, 0)
	parent.add_child(b)
	return b


## Shows the exchange from a snapshot; {} closes the panel. `tick` is the
## snapshot's server tick, for the time left.
func refresh(exchange: Dictionary, inventory: Dictionary, tick: int) -> void:
	if exchange.is_empty():
		token = ""
		hide()
		return
	var fresh := str(exchange.token) != token
	if fresh:
		token = exchange.token
		amount = 1
		(find_child("Amount1", true, false) as Button).button_pressed = true
		_mine = {}
		_theirs = {}
		_notice = ""
		lock_left = 0.0
	if fresh or int(exchange.revision) != revision or str(exchange.phase) != phase or exchange.mine != _mine or exchange.theirs != _theirs:
		pending = false   # the server answered (or the partner acted)
		if not fresh and (exchange.theirs.id != _theirs.get("id") or exchange.theirs.count != _theirs.get("count")):
			lock_left = SWAP_LOCK
			_notice = "%s changed their offer. Check it before confirming." % exchange.partner
	phase = exchange.phase
	partner = exchange.partner
	revision = int(exchange.revision)
	_mine = exchange.mine.duplicate()
	_theirs = exchange.theirs.duplicate()
	_seconds_left = maxf(0.0, (int(exchange.expires_tick) - tick) * SECONDS_PER_TICK)
	_items = {}
	for k: String in inventory:
		if int(inventory[k]) > 0:
			_items[k] = int(inventory[k])
	var keys := _items.keys()
	keys.sort()
	var layout := ",".join(keys)
	if layout != _layout:
		_layout = layout
		_fill(keys)
	if not visible:
		visible = true
		_place()
	_update()


## The server refused the last request: free the controls at once and show
## its reason until something changes.
func release(reason: String) -> void:
	if not pending:
		return
	pending = false
	_notice = reason
	_update()


## What blocks offering this satchel stack, or "" when it can be offered.
static func offer_blocker(id: String, theirs_id: String, partner_name: String) -> String:
	if Hud.EQUIPPABLE.has(id):
		return "Equipment stays with its owner"
	if id == theirs_id:
		return "%s is already offering this" % partner_name
	return ""


## The count an offer sends: the chosen amount, capped at what is held.
func count_for(held: int) -> int:
	return clampi(held if amount == 0 else mini(amount, held), 0, 9999)


func _fill(keys: Array) -> void:
	builds += 1
	var place := UiStyle.focus_place([_satchel])
	for c in _satchel.get_children():
		c.free()
	for id: String in keys:
		var cell := BankPanel.item_cell("offer_" + id, id)
		cell.pressed.connect(_offer.bind(id))
		cell.focus_entered.connect(_refresh_note)
		cell.focus_exited.connect(_refresh_note)
		_satchel.add_child(cell)
	UiStyle.restore_focus(place, [_satchel], _cancel)


## Focus moved between stacks: say what Enter does (after any rebuild).
func _refresh_note() -> void:
	_update.call_deferred()


## The button keyboard focus starts on when Tab steps into the exchange:
## Accept for an invitation, the first stack that can be offered while
## editing, otherwise Cancel. Never Confirm, which the player must choose.
func first_focus() -> Control:
	match phase:
		"incoming":
			return _accept if not _accept.disabled else _cancel
		"editing":
			for cell: Button in _satchel.get_children():
				if not cell.disabled:
					return cell
	return _cancel


func _update() -> void:
	var editing := phase == "editing"
	var focused := ""
	_editor.visible = editing
	_accept.visible = phase == "incoming"
	_confirm.visible = editing
	_cancel.text = "Decline" if phase == "incoming" else "Cancel"
	_title.text = "Exchange with %s" % partner
	_clock.text = "%d s" % ceili(_seconds_left)
	match phase:
		"incoming":
			_prompt.text = "%s would like to exchange with you. Accept to choose what each of you gives." % partner
		"outgoing":
			_prompt.text = "Waiting for %s to accept your invitation..." % partner
		_:
			_prompt.text = "Each of you offers one stack. Nothing moves until both of you confirm the same offers."
	_accept.disabled = pending
	_cancel.disabled = false   # leaving is always allowed
	if editing:
		_theirs_heading.text = "%s gives" % partner
		_show_offer(_mine_cell, _mine, false)
		_show_offer(_theirs_cell, _theirs, lock_left > 0.0)
		for cell: Button in _satchel.get_children():
			var id := cell.name.trim_prefix("offer_")
			var held := int(_items.get(id, 0))
			(cell.get_node("Count") as Label).text = Hud.short_count(held)   # always fits the corner
			var why := offer_blocker(id, str(_theirs.get("id", "")), partner)
			cell.disabled = pending or why != ""
			(cell.get_node("Icon") as Control).modulate.a = 1.0 if why == "" else 0.45
			cell.tooltip_text = "%s\n%s" % [BankPanel.stack_line(id, held), why if why != "" else "Click to offer %d" % count_for(held)]
			if cell.has_focus():
				focused = "%s: %s" % [BankPanel.stack_line(id, held), why if why != "" else "Enter to offer %d" % count_for(held)]
		var both := int(_mine.get("count", 0)) > 0 and int(_theirs.get("count", 0)) > 0
		var mine_done: bool = _mine.get("confirmed", false)
		_confirm.disabled = pending or not both or mine_done or lock_left > 0.0
		if mine_done:
			_confirm.text = "Confirmed"
			_confirm.tooltip_text = "Waiting for %s to confirm" % partner
		elif lock_left > 0.0:
			_confirm.text = "Confirm (%d)" % ceili(lock_left)
			_confirm.tooltip_text = "%s just changed their offer" % partner
		else:
			_confirm.text = "Confirm"
			_confirm.tooltip_text = "Give %s and receive %s" % [describe(_mine), describe(_theirs)] if both else "Both of you must offer something first"
	if pending:
		_note.text = "Waiting for the server..."
	elif _notice != "":
		_note.text = _notice
	elif editing and _theirs.get("confirmed", false):
		_note.text = "%s has confirmed these offers." % partner
	elif focused != "":   # what Enter does, for keyboard players without tooltips
		_note.text = focused
	elif editing:
		_note.text = "Changing an offer clears both confirmations."
	else:
		_note.text = ""


func _show_offer(cell: Control, offer: Dictionary, changed: bool) -> void:
	var middle: CenterContainer = cell.get_node("Icon")
	var id := str(offer.get("id", ""))
	if middle.get_meta("id", "") != id:
		middle.set_meta("id", id)
		for c in middle.get_children():
			c.free()
		if id != "":
			var icon := Glyph.new(str(Hud.ITEM_GLYPHS.get(id, "bell")), BankPanel.CELL - 20.0)
			icon.modulate = Hud.TIER_TINTS.get(id, Color.WHITE)
			middle.add_child(icon)
	var text: Label = cell.get_meta("text")
	var line := describe(offer) if id != "" else "Nothing yet"
	if offer.get("confirmed", false):
		line += "\nConfirmed"
	text.text = line
	text.add_theme_color_override("font_color", CHANGED if changed else (INK if id != "" else INK_DIM))


## "2 Alder logs": the exact quantity and the item's name.
static func describe(offer: Dictionary) -> String:
	var id := str(offer.get("id", ""))
	if id == "":
		return "nothing"
	return "%d %s" % [int(offer.get("count", 0)), Hud.ITEM_NAMES.get(id, id.capitalize())]


func _offer(id: String) -> void:
	if pending or phase != "editing" or offer_blocker(id, str(_theirs.get("id", "")), partner) != "":
		return
	var n := count_for(int(_items.get(id, 0)))
	if n <= 0 or (id == _mine.get("id") and n == int(_mine.get("count", 0))):
		return
	_wait()
	offer_requested.emit(token, revision, id, n)


func _confirm_offers() -> void:
	if _confirm.disabled or pending:
		return
	_wait()
	confirm_requested.emit(token, revision)


func _join() -> void:
	if pending or phase != "incoming":
		return
	_wait()
	join_requested.emit(token)


func _cancel_exchange() -> void:
	if token == "":
		hide()
		return
	cancel_requested.emit(token)


func _wait() -> void:
	pending = true
	_pending_left = PENDING_SECONDS
	_notice = ""
	_update()


func _place() -> void:
	size = Vector2.ZERO
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


func _process(delta: float) -> void:
	if not visible:
		return
	var redraw := false
	if pending:
		_pending_left -= delta
		if _pending_left <= 0.0:
			pending = false   # no answer came: let the player try again
			redraw = true
	if lock_left > 0.0:
		var before := ceili(lock_left)
		lock_left = maxf(0.0, lock_left - delta)
		redraw = redraw or ceili(lock_left) != before
	if _seconds_left > 0.0:
		var shown := ceili(_seconds_left)
		_seconds_left = maxf(0.0, _seconds_left - delta)
		redraw = redraw or ceili(_seconds_left) != shown
	if redraw:
		_update()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_pressed() and (event as InputEventKey).keycode == KEY_ESCAPE:
		_cancel_exchange()
		get_viewport().set_input_as_handled()
