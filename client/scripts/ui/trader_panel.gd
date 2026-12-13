class_name TraderPanel
extends PanelContainer
## A trader's counter: what you can sell to them and buy from them, priced
## in marks, with your stock and balance beside each offer. Buttons only
## request a trade; the server checks stock, marks and distance, walks you
## over and settles the exchange. Escape or the close button shuts it.

signal trade_requested(kind: String, id: String)

const INK := Color("f6ead2")
const INK_DIM := Color("cbb994")
const GOLD := Color("e2b664")
const CURRENCY := "marks"

var merchant_id := ""
var _title: Label
var _balance: Label
var _rows: VBoxContainer
var _note: Label


func _init() -> void:
	name = "Trader"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(420, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	head.add_child(Glyph.new("coin", 26))
	_title = Label.new()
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
	_balance = Label.new()
	_balance.name = "Balance"
	_balance.add_theme_font_size_override("font_size", 15)
	_balance.add_theme_color_override("font_color", INK)
	v.add_child(_balance)
	_rows = VBoxContainer.new()
	_rows.name = "Offers"
	_rows.add_theme_constant_override("separation", 4)
	v.add_child(_rows)
	_note = Label.new()
	_note.add_theme_font_size_override("font_size", 12)
	_note.add_theme_color_override("font_color", INK_DIM)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.text = "Prices are set by the trader. You walk over when you trade."
	v.add_child(_note)


## Opens the counter for a merchant snapshot.
func open(merchant: Dictionary, inventory: Dictionary) -> void:
	if merchant.is_empty():
		return
	visible = true
	refresh(merchant, inventory)


## Rebuilds offers; a missing merchant closes the counter.
func refresh(merchant: Dictionary, inventory: Dictionary) -> void:
	if merchant.is_empty():
		merchant_id = ""
		hide()
		return
	merchant_id = str(merchant.id)
	_title.text = str(merchant.name)
	var marks := int(inventory.get(CURRENCY, 0))
	_balance.text = "Your purse: %d %s" % [marks, CURRENCY]
	for c in _rows.get_children():
		c.free()
	for side: String in ["sell", "buy"]:
		var offers: Array = (merchant.get("offers", []) as Array).filter(func(o: Dictionary) -> bool: return o.side == side)
		if offers.is_empty():
			continue
		var heading := Label.new()
		heading.text = "You can sell" if side == "sell" else "You can buy"
		heading.add_theme_font_size_override("font_size", 14)
		heading.add_theme_color_override("font_color", GOLD)
		_rows.add_child(heading)
		for o: Dictionary in offers:
			_rows.add_child(_offer_row(o, int(inventory.get(o.id, 0)), marks))


func _offer_row(o: Dictionary, held: int, marks: int) -> Control:
	var row := HBoxContainer.new()
	row.name = "%s_%s" % [o.side, o.id]
	row.add_theme_constant_override("separation", 8)
	row.add_child(Glyph.new(str(Hud.ITEM_GLYPHS.get(o.id, "bell")), 24))
	var label := Label.new()
	label.text = str(o.name)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_color_override("font_color", INK)
	row.add_child(label)
	var info := Label.new()
	info.name = "Info"
	info.add_theme_font_size_override("font_size", 13)
	info.add_theme_color_override("font_color", INK_DIM)
	info.text = ("have %d   +%d %s" if o.side == "sell" else "have %d   -%d %s") % [held, o.price, CURRENCY]
	row.add_child(info)
	var b := Button.new()
	b.name = "Trade"
	b.custom_minimum_size = Vector2(72, 0)
	b.focus_mode = Control.FOCUS_NONE
	b.text = "Sell" if o.side == "sell" else "Buy"
	if o.side == "sell":
		b.disabled = held <= 0
		b.tooltip_text = "Nothing to sell" if held <= 0 else "Sell one for %d %s" % [o.price, CURRENCY]
	else:
		b.disabled = marks < int(o.price)
		b.tooltip_text = "You need %d %s" % [o.price, CURRENCY] if b.disabled else "Buy one for %d %s" % [o.price, CURRENCY]
	var kind: String = o.side
	var id: String = o.id
	b.pressed.connect(func() -> void: trade_requested.emit(kind, id))
	row.add_child(b)
	return row


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_pressed() and (event as InputEventKey).keycode == KEY_ESCAPE:
		hide()
		get_viewport().set_input_as_handled()
