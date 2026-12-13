class_name ClothierPanel
extends PanelContainer
## Iven Pell's dye book (DEV-026): every colour with a swatch, what it costs
## or what unlocks it, and whether this character owns or wears it. Buying
## unlocks a colour for this character for good, paid in marks from the
## satchel; wearing an owned colour is free and can be changed any time.
## Buttons only ask: the server checks the window tile, marks and quest.

signal buy_requested(id: String)
signal wear_requested(id: String)

const INK := Color("f6ead2")
const INK_DIM := Color("cbb994")
const GOLD := Color("e2b664")
const OWNED := Color("a8d7a0")
const PENDING_SECONDS := 3.0

var pending := false
var builds := 0
var _pending_left := 0.0
var _options: Array = []
var _marks := 0
var _wearing := "home"
var _here := false
var _titles := {}
var _layout := ""
var _notice := ""
var _title: Label
var _rows: VBoxContainer
var _note: Label


func _init() -> void:
	name = "Clothier"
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
	var close := Button.new()
	close.name = "Close"
	close.text = "\u00d7"
	close.tooltip_text = "Close (Esc)"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(hide)
	head.add_child(close)
	var intro := Label.new()
	intro.name = "Intro"
	intro.text = "A colour you buy is yours for good on this character. Wearing a colour you own is free, and you can change back at any time."
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size.x = 400
	intro.add_theme_font_size_override("font_size", 13)
	intro.add_theme_color_override("font_color", INK_DIM)
	v.add_child(intro)
	_rows = VBoxContainer.new()
	_rows.name = "Colours"
	_rows.add_theme_constant_override("separation", 6)
	v.add_child(_rows)
	_note = Label.new()
	_note.name = "Note"
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size.x = 400
	_note.add_theme_font_size_override("font_size", 12)
	_note.add_theme_color_override("font_color", INK_DIM)
	v.add_child(_note)


## Opens the dye book; a server without a clothier does nothing.
func open(clothier: Dictionary, marks: int, wearing: String, here: bool, titles: Dictionary) -> void:
	if clothier.is_empty():
		return
	visible = true
	_notice = ""
	refresh(clothier, marks, wearing, here, titles)
	size = Vector2.ZERO
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


## Updates from a snapshot. `wearing` is this character's players[].dye,
## `here` whether they stand idle at the window, `titles` quest id -> title.
func refresh(clothier: Dictionary, marks: int, wearing: String, here: bool, titles: Dictionary) -> void:
	if clothier.is_empty():
		hide()
		return
	var options: Array = clothier.options
	if options != _options or wearing != _wearing:
		pending = false   # the server answered
	_title.text = "%s's colours" % clothier.get("name", "Iven Pell")
	_options = options.duplicate(true)
	_marks = marks
	_wearing = wearing
	_here = here
	_titles = titles
	var layout := ",".join(options.map(func(o: Dictionary) -> String: return o.id))
	if layout != _layout:
		_layout = layout
		_rebuild()
	_update()


## The server refused the last request: free the buttons and say why.
func release(reason: String) -> void:
	if not pending:
		return
	pending = false
	_notice = reason
	_update()


## What a colour row offers now: {action: "wear"|"buy"|"", text, why}.
## why explains a disabled action, or the state when there is nothing to do.
static func choice(o: Dictionary, marks: int, wearing: String, here: bool, titles: Dictionary) -> Dictionary:
	var price := int(o.get("price", 0))
	if o.id == wearing:
		return {"action": "", "text": "Wearing", "why": "You are wearing %s" % o.name}
	if o.get("owned", false):
		return {"action": "wear", "text": "Wear", "why": "" if here else "Stand at the window to change colours"}
	if o.has("requires"):
		var quest := str(titles.get(o.requires, "an earlier quest"))
		return {"action": "", "text": "Locked", "why": "Finish %s to unlock %s" % [quest, o.name]}
	if price <= 0:
		return {"action": "", "text": "Unavailable", "why": "%s is not for sale" % o.name}
	var text := "Buy (%d marks)" % price
	if not here:
		return {"action": "buy", "text": text, "why": "Stand at the window to buy"}
	if marks < price:
		return {"action": "buy", "text": text, "why": "You need %d marks in your satchel (you have %d)" % [price, marks]}
	return {"action": "buy", "text": text, "why": ""}


func _rebuild() -> void:
	builds += 1
	for c in _rows.get_children():
		c.free()
	for o: Dictionary in _options:
		var row := HBoxContainer.new()
		row.name = "Colour_" + o.id
		row.add_theme_constant_override("separation", 10)
		var swatch := PanelContainer.new()
		swatch.name = "Swatch"
		swatch.custom_minimum_size = Vector2(44, 44)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(ClothierView.COLOURS.get(o.id, "8c7a5c"))
		sb.border_color = Color("8c6a3c")
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(7)
		swatch.add_theme_stylebox_override("panel", sb)
		row.add_child(swatch)
		var text := VBoxContainer.new()
		text.name = "Text"
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		var label := Label.new()
		label.name = "Name"
		label.text = str(o.name)
		label.add_theme_color_override("font_color", INK)
		text.add_child(label)
		var info := Label.new()
		info.name = "Info"
		info.add_theme_font_size_override("font_size", 12)
		info.add_theme_color_override("font_color", INK_DIM)
		text.add_child(info)
		var b := Button.new()
		b.name = "Action"
		b.custom_minimum_size = Vector2(128, 0)
		b.focus_mode = Control.FOCUS_NONE
		var id: String = o.id
		b.pressed.connect(_act.bind(id))
		row.add_child(b)
		_rows.add_child(row)


func _update() -> void:
	for o: Dictionary in _options:
		var row := _rows.get_node_or_null("Colour_" + o.id)
		if row == null:
			continue
		var c := choice(o, _marks, _wearing, _here, _titles)
		var b: Button = row.get_node("Action")
		b.text = c.text
		b.disabled = pending or c.action == "" or c.why != ""
		b.tooltip_text = c.why if c.why != "" else ("Wear %s" % o.name if c.action == "wear" else "Unlock %s for %d marks" % [o.name, int(o.price)])
		var info: Label = row.get_node("Text/Info")
		if o.id == _wearing:
			info.text = "Wearing now"
			info.add_theme_color_override("font_color", OWNED)
		elif o.get("owned", false):
			info.text = "Yours" if o.id != "home" else "Your own colours"
			info.add_theme_color_override("font_color", OWNED)
		elif o.has("requires"):
			info.text = "Earned: %s" % str(_titles.get(o.requires, "an earlier quest"))
			info.add_theme_color_override("font_color", INK_DIM)
		else:
			info.text = "%d marks, yours for good" % int(o.price)
			info.add_theme_color_override("font_color", INK_DIM)
	if pending:
		_note.text = "Waiting for Iven..."
	elif _notice != "":
		_note.text = _notice
	elif not _here:
		_note.text = "Stand at Iven's window to buy or change colours."
	else:
		_note.text = "Your purse: %d marks." % _marks


func _act(id: String) -> void:
	if pending:
		return
	for o: Dictionary in _options:
		if o.id != id:
			continue
		var c := choice(o, _marks, _wearing, _here, _titles)
		if c.action == "" or c.why != "":
			return
		pending = true
		_pending_left = PENDING_SECONDS
		_notice = ""
		_update()
		if c.action == "buy":
			buy_requested.emit(id)
		else:
			wear_requested.emit(id)
		return


func _process(delta: float) -> void:
	if pending:
		_pending_left -= delta
		if _pending_left <= 0.0:
			pending = false
			_update()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_pressed() and (event as InputEventKey).keycode == KEY_ESCAPE:
		hide()
		get_viewport().set_input_as_handled()
