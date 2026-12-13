class_name TraderPanel
extends PanelContainer
## A trader's counter: what you can sell to them and buy from them, priced
## in marks, with your stock and balance beside each offer. Buttons only
## request a trade; the server checks stock, marks and distance, walks you
## over and settles the exchange. Escape or the close button shuts it.
##
## Snapshots arrive several times a second. Rows are only rebuilt when the
## offer list itself changes; otherwise stock, price and button state are
## updated in place so a press that spans a snapshot still lands.

signal trade_requested(kind: String, id: String)

const INK := Color("f6ead2")
const INK_DIM := Color("cbb994")
const GOLD := Color("e2b664")
const CURRENCY := "marks"
const ROW_HEIGHT := 34.0
const EDGE_CLEAR := 150.0   # kept free above and below the centred panel (action bar, banner)

var merchant_id := ""
var builds := 0   # how many times the rows were rebuilt (tests, diagnostics)
var _title: Label
var _balance: Label
var _scroll: ScrollContainer
var _rows: VBoxContainer
var _note: Label
var _layout := ""
var _fitted_height := 0.0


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
	_scroll = ScrollContainer.new()
	_scroll.name = "OfferScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.name = "Offers"
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 4)
	_scroll.add_child(_rows)
	_note = Label.new()
	_note.add_theme_font_size_override("font_size", 12)
	_note.add_theme_color_override("font_color", INK_DIM)
	_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS   # a wrapping label measures tall before layout
	_note.text = "Prices are set by the trader. You walk over when you trade."
	v.add_child(_note)


## Opens the counter for a merchant snapshot.
func open(merchant: Dictionary, inventory: Dictionary, owned: Array = []) -> void:
	if merchant.is_empty():
		return
	visible = true
	refresh(merchant, inventory, owned)


## Updates offers from a snapshot; a missing merchant closes the counter.
func refresh(merchant: Dictionary, inventory: Dictionary, owned: Array = []) -> void:
	if merchant.is_empty():
		merchant_id = ""
		_layout = ""
		hide()
		return
	merchant_id = str(merchant.id)
	_title.text = str(merchant.name)
	var marks := int(inventory.get(CURRENCY, 0))
	_balance.text = "Your purse: %d %s" % [marks, CURRENCY]
	var offers: Array = merchant.get("offers", [])
	var layout := merchant_id
	for o: Dictionary in offers:
		layout += "|%s:%s:%s" % [o.get("side", ""), o.get("id", ""), o.get("name", "")]
	var rebuilt := layout != _layout
	if rebuilt:
		_layout = layout
		_rebuild(offers)
	for o: Dictionary in offers:
		var row := _rows.get_node_or_null("%s_%s" % [o.side, o.id])
		if row != null:
			_update_row(row, o, int(inventory.get(o.id, 0)), marks, owned.has(o.id))
	if rebuilt or (is_inside_tree() and get_viewport_rect().size.y != _fitted_height):
		_fit()


func _rebuild(offers: Array) -> void:
	builds += 1
	for c in _rows.get_children():
		c.free()
	if offers.is_empty():
		var empty := Label.new()
		empty.name = "EmptyStock"
		empty.text = "Nothing on the counter just now."
		empty.add_theme_font_size_override("font_size", 14)
		empty.add_theme_color_override("font_color", INK_DIM)
		_rows.add_child(empty)
		return
	for side: String in ["sell", "buy"]:
		var mine: Array = offers.filter(func(o: Dictionary) -> bool: return o.side == side)
		if mine.is_empty():
			continue
		var heading := Label.new()
		heading.text = "You can sell" if side == "sell" else "You can buy"
		heading.add_theme_font_size_override("font_size", 14)
		heading.add_theme_color_override("font_color", GOLD)
		_rows.add_child(heading)
		for o: Dictionary in mine:
			_rows.add_child(_offer_row(o))


func _offer_row(o: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.name = "%s_%s" % [o.side, o.id]
	row.custom_minimum_size.y = ROW_HEIGHT
	row.add_theme_constant_override("separation", 8)
	row.add_child(Glyph.new(str(Hud.ITEM_GLYPHS.get(o.id, "bell")), 24))
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.add_theme_constant_override("separation", 0)
	row.add_child(names)
	var label := Label.new()
	label.name = "Name"
	label.text = str(o.name)
	label.add_theme_color_override("font_color", INK)
	names.add_child(label)
	var effect := str(Hud.SHOP_EFFECTS.get(o.id, ""))
	if o.side == "buy" and effect != "":   # what a piece of gear does, before buying it
		var line := Label.new()
		line.name = "Effect"
		line.text = effect
		line.add_theme_font_size_override("font_size", 12)
		line.add_theme_color_override("font_color", INK_DIM)
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.tooltip_text = effect
		line.mouse_filter = Control.MOUSE_FILTER_PASS
		names.add_child(line)
	var info := Label.new()
	info.name = "Info"
	info.add_theme_font_size_override("font_size", 13)
	info.add_theme_color_override("font_color", INK_DIM)
	row.add_child(info)
	var b := Button.new()
	b.name = "Trade"
	b.custom_minimum_size = Vector2(72, 0)
	b.focus_mode = Control.FOCUS_NONE
	b.text = "Sell" if o.side == "sell" else "Buy"
	var kind: String = o.side
	var id: String = o.id
	b.pressed.connect(func() -> void: trade_requested.emit(kind, id))
	row.add_child(b)
	return row


## kept: the character already owns this piece of gear outside the satchel
## (worn or in the strongbox); gear is limited to one copy.
func _update_row(row: Node, o: Dictionary, held: int, marks: int, kept := false) -> void:
	var price := int(o.get("price", 0))
	var info: Label = row.get_node("Info")
	info.text = ("have %d   +%d %s" if o.side == "sell" else "have %d   -%d %s") % [held, price, CURRENCY]
	var b: Button = row.get_node("Trade")
	var off: bool
	var tip: String
	if o.side == "sell":
		off = held <= 0
		tip = "Nothing to sell" if off else "Sell one for %d %s" % [price, CURRENCY]
	elif Hud.EQUIPPABLE.has(o.id) and (kept or held > 0):
		off = true
		tip = "You already own one"
	else:
		off = marks < price
		tip = "You need %d %s" % [price, CURRENCY] if off else "Buy one for %d %s" % [price, CURRENCY]
	if b.disabled != off:
		b.disabled = off
	if b.tooltip_text != tip:
		b.tooltip_text = tip


## Lets a long offer list scroll instead of running off a short screen.
func _fit() -> void:
	var want := _rows.get_combined_minimum_size().y
	var room := 400.0
	if is_inside_tree():
		_fitted_height = get_viewport_rect().size.y
		var chrome := get_combined_minimum_size().y - _scroll.get_combined_minimum_size().y   # header and padding
		room = maxf(_fitted_height - 2.0 * EDGE_CLEAR - chrome, 160.0)
	_scroll.custom_minimum_size.y = minf(want, room)
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if want > room else ScrollContainer.SCROLL_MODE_DISABLED
	if is_inside_tree():
		size = Vector2.ZERO   # shrink to the new minimum, then centre again
		set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_pressed() and (event as InputEventKey).keycode == KEY_ESCAPE:
		hide()
		get_viewport().set_input_as_handled()
