class_name ChatPanel
extends PanelContainer
## Collapsible chat with Local and World (protocol "global") channels plus a Friends tab.
## Messages are plain text: Labels never parse markup, control characters
## are stripped and length is clipped. Sending emits message_sent; the
## server decides delivery, range and rate. Friend changes are requests to
## the server too; set_friends shows the list the server confirms.

signal message_sent(channel: String, text: String)
signal friend_add_requested(friend_name: String)
signal friend_remove_requested(friend_name: String)
signal collapsed_changed(collapsed: bool)

const CHANNELS := ["local", "global"]
const TITLES := {"local": "Local", "global": "World", "friends": "Friends"}
const MAX_LEN := 160
const MAX_LINES := 60
const SEND_COOLDOWN := 1.0
const WIDTH := 380.0
const LOG_HEIGHT := 150.0
const INK := Color("f6ead2")
const INK_DIM := Color("cbb994")
const GOLD := Color("e2b664")
const FRIEND := Color("6fe07a")
const WORLD_TINT := Color("9fd0ff")

var channel := "local"
var friends: PackedStringArray = []
var online: PackedStringArray = []
var _lines := {"local": [], "global": []}   # [{from, text, friend, own}]
var _unread := {"local": 0, "global": 0}
var _collapsed := false
var _cooldown := 0.0
var _body: VBoxContainer
var _tabs := {}
var _scroll: ScrollContainer
var _list: VBoxContainer
var _input: LineEdit
var _friend_box: VBoxContainer
var _friend_list: VBoxContainer
var _friend_input: LineEdit
var _friend_hint: Label
var _toggle: Button


func _init() -> void:
	name = "Chat"
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(WIDTH, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 4)
	v.add_child(head)
	for key: String in ["local", "global", "friends"]:
		var b := Button.new()
		b.name = "Tab_" + key
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 14)
		b.pressed.connect(show_tab.bind(key))
		head.add_child(b)
		_tabs[key] = b
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	_toggle = Button.new()
	_toggle.name = "Collapse"
	_toggle.focus_mode = Control.FOCUS_NONE
	_toggle.tooltip_text = "Hide chat"
	_toggle.text = "\u2013"
	_toggle.custom_minimum_size = Vector2(30, 0)
	_toggle.pressed.connect(func() -> void: set_collapsed(not _collapsed))
	head.add_child(_toggle)

	_body = VBoxContainer.new()
	_body.name = "Body"
	_body.add_theme_constant_override("separation", 4)
	v.add_child(_body)
	_scroll = ScrollContainer.new()
	_scroll.name = "Lines"
	_scroll.custom_minimum_size = Vector2(0, LOG_HEIGHT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 1)
	_scroll.add_child(_list)
	_input = LineEdit.new()
	_input.name = "Input"
	_input.max_length = MAX_LEN
	_input.placeholder_text = "Say something nearby\u2026"
	_input.add_theme_font_size_override("font_size", 14)
	_input.text_submitted.connect(func(_t: String) -> void:
		send()
		_input.release_focus()   # Enter sends and returns to the world
	)
	_body.add_child(_input)

	_friend_box = VBoxContainer.new()
	_friend_box.name = "Friends"
	_friend_box.visible = false
	_friend_box.add_theme_constant_override("separation", 4)
	v.add_child(_friend_box)
	var fs := ScrollContainer.new()
	fs.custom_minimum_size = Vector2(0, LOG_HEIGHT - 18)
	fs.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_friend_box.add_child(fs)
	_friend_list = VBoxContainer.new()
	_friend_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fs.add_child(_friend_list)
	_friend_hint = Label.new()
	_friend_hint.add_theme_font_size_override("font_size", 12)
	_friend_hint.add_theme_color_override("font_color", INK_DIM)
	_friend_box.add_child(_friend_hint)
	var add_row := HBoxContainer.new()
	_friend_box.add_child(add_row)
	_friend_input = LineEdit.new()
	_friend_input.name = "FriendName"
	_friend_input.max_length = 16
	_friend_input.placeholder_text = "Villager name"
	_friend_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_friend_input.add_theme_font_size_override("font_size", 14)
	_friend_input.text_submitted.connect(func(_t: String) -> void: request_add())
	add_row.add_child(_friend_input)
	var add := Button.new()
	add.name = "AddFriend"
	add.text = "Add"
	add.focus_mode = Control.FOCUS_NONE
	add.pressed.connect(request_add)
	add_row.add_child(add)
	_refresh_friends()
	show_tab("local")


func _process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)


## Removes control characters and surrounding space, clips to MAX_LEN.
static func clean(text: String) -> String:
	var out := ""
	for ch in text:
		var c := ch.unicode_at(0)
		if c >= 32 and c != 127:
			out += ch
		elif c == 9 or c == 10:
			out += " "
	return out.strip_edges().substr(0, MAX_LEN)


func send() -> bool:
	var text := clean(_input.text)
	if text == "" or _cooldown > 0.0 or channel == "friends":
		return false
	_input.text = ""
	_cooldown = SEND_COOLDOWN
	message_sent.emit(channel, text)
	return true


## Adds a received message. Unknown channels go to local.
func add_message(ch: String, from: String, text: String, own: bool = false) -> void:
	if not ch in CHANNELS:
		ch = "local"
	var msg := {"from": clean(from).substr(0, 16), "text": clean(text), "own": own}
	if msg.text == "":
		return
	var lines: Array = _lines[ch]
	lines.append(msg)
	while lines.size() > MAX_LINES:
		lines.pop_front()
	if ch == channel and not _collapsed:
		_append_line(ch, msg)
	else:
		_unread[ch] = int(_unread[ch]) + 1
		_refresh_tabs()


func _append_line(ch: String, msg: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var who := Label.new()
	who.text = str(msg.from) + ":"
	who.add_theme_font_size_override("font_size", 14)
	var is_friend := str(msg.from) in friends
	who.add_theme_color_override("font_color", GOLD if msg.own else (FRIEND if is_friend else (WORLD_TINT if ch == "global" else INK_DIM)))
	row.add_child(who)
	var body := Label.new()
	body.text = str(msg.text)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_font_size_override("font_size", 14)
	row.add_child(body)
	_list.add_child(row)
	while _list.get_child_count() > MAX_LINES:
		_list.get_child(0).free()
	_scroll_to_end.call_deferred()


func _scroll_to_end() -> void:
	if is_inside_tree():
		_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


func show_tab(key: String) -> void:
	channel = key
	for k: String in _tabs:
		(_tabs[k] as Button).set_pressed_no_signal(k == key)
	var chat := key in CHANNELS
	_scroll.get_parent().visible = chat and not _collapsed
	_friend_box.visible = not chat and not _collapsed
	if chat:
		_unread[key] = 0
		for c in _list.get_children():
			c.free()
		for msg: Dictionary in _lines[key]:
			_append_line(key, msg)
		_input.placeholder_text = "Say something nearby\u2026" if key == "local" else "Message all of Bellwater\u2026"
	_refresh_tabs()


func _refresh_tabs() -> void:
	for k: String in _tabs:
		var n: int = _unread.get(k, 0)
		(_tabs[k] as Button).text = TITLES[k] + (" (%d)" % n if n > 0 else "")


func set_collapsed(on: bool) -> void:
	if on == _collapsed:
		return
	_collapsed = on
	_toggle.text = "+" if on else "\u2013"
	_toggle.tooltip_text = "Show chat" if on else "Hide chat"
	if on and _input.has_focus():
		_input.release_focus()
	show_tab(channel)
	collapsed_changed.emit(on)


func is_collapsed() -> bool:
	return _collapsed


func unread(ch: String) -> int:
	return int(_unread.get(ch, 0))


## True while a text field has keyboard focus, so movement keys must not move.
func is_typing() -> bool:
	return _input.has_focus() or _friend_input.has_focus()


## Focuses the message field (Enter opens chat).
func focus_input() -> void:
	if _collapsed:
		set_collapsed(false)
	if not channel in CHANNELS:
		show_tab("local")
	_input.grab_focus()


# --- Friends -----------------------------------------------------------------

## Server-confirmed friends and which of them are online now.
func set_friends(names: Array, online_names: Array = []) -> void:
	friends = PackedStringArray(names)
	online = PackedStringArray(online_names)
	_refresh_friends()


func request_add() -> bool:
	var n := _friend_input.text.strip_edges()
	if not Protocol.is_valid_name(n):
		_friend_hint.text = "Names start with a letter: letters, digits or _ (1-16)."
		return false
	if n in friends:
		_friend_hint.text = "%s is already a friend." % n
		return false
	_friend_input.text = ""
	_friend_hint.text = "Asked to add %s." % n
	friend_add_requested.emit(n)
	return true


func _refresh_friends() -> void:
	if _friend_list == null:
		return
	for c in _friend_list.get_children():
		c.free()
	if friends.is_empty():
		_friend_hint.text = "Add a villager by name. Friends show green in the world and on the map."
	for n in friends:
		var row := HBoxContainer.new()
		row.name = "Friend_" + n
		var dot := Label.new()
		dot.text = "\u25cf"
		dot.add_theme_color_override("font_color", FRIEND if n in online else Color(0.45, 0.45, 0.42))
		dot.tooltip_text = "Online" if n in online else "Away"
		dot.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(dot)
		var l := Label.new()
		l.text = n
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_color_override("font_color", FRIEND)
		row.add_child(l)
		var rm := Button.new()
		rm.name = "Remove"
		rm.text = "Remove"
		rm.focus_mode = Control.FOCUS_NONE
		rm.add_theme_font_size_override("font_size", 12)
		rm.pressed.connect(func() -> void: friend_remove_requested.emit(n))
		row.add_child(rm)
		_friend_list.add_child(row)
