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
var _head: HBoxContainer
## Folded chat: one small "Chat" button with the unread count; one click reopens.
var _pill: Button
var _focus_before: Control   # what had keyboard focus before typing began
var _active := false         # pointer over the chat or a field focused
var _quiet_box: StyleBoxFlat
var _active_box: StyleBoxFlat


func _init() -> void:
	name = "Chat"
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(WIDTH, 0)
	# Quiet when idle: a light veil behind outlined text; firmer while in use.
	_quiet_box = UiStyle.box(Color(0.08, 0.06, 0.045, 0.42), Color(0.7, 0.54, 0.29, 0.28), 10, 1, 10.0)
	_active_box = UiStyle.box(Color(0.12, 0.09, 0.07, 0.88), Color("b48a4a"), 10, 2, 10.0)
	add_theme_stylebox_override("panel", _quiet_box)
	mouse_entered.connect(_set_active.bind(true))
	mouse_exited.connect(_refresh_active)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	add_child(v)
	_pill = Button.new()
	_pill.name = "Reopen"
	_pill.visible = false
	_pill.focus_mode = Control.FOCUS_ALL
	_pill.custom_minimum_size = Vector2(96, 32)
	_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_pill.alignment = HORIZONTAL_ALIGNMENT_LEFT
	UiStyle.style_button(_pill)
	UiStyle.click_releases_focus(_pill)
	_pill.pressed.connect(func() -> void: set_collapsed(false))
	v.add_child(_pill)
	var head := HBoxContainer.new()
	head.name = "Header"
	head.add_theme_constant_override("separation", 4)
	v.add_child(head)
	_head = head
	for key: String in ["local", "global", "friends"]:
		var b := Button.new()
		b.name = "Tab_" + key
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 14)
		UiStyle.style_tab(b)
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
	UiStyle.style_tab(_toggle)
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
	_input.context_menu_enabled = false   # no right-click menu over the world
	_input.text_submitted.connect(func(_t: String) -> void:
		send()
		end_typing()   # Enter sends and returns to the world
	)
	_input.focus_entered.connect(_set_active.bind(true))
	_input.gui_input.connect(_leave_on_cancel)
	_input.focus_exited.connect(func() -> void: _refresh_active.call_deferred())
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
	_friend_input.focus_entered.connect(_set_active.bind(true))
	_friend_input.gui_input.connect(_leave_on_cancel)
	_friend_input.focus_exited.connect(func() -> void: _refresh_active.call_deferred())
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
	_outline(who)
	var is_friend := str(msg.from) in friends
	who.add_theme_color_override("font_color", GOLD if msg.own else (FRIEND if is_friend else (WORLD_TINT if ch == "global" else INK_DIM)))
	row.add_child(who)
	var body := Label.new()
	body.text = str(msg.text)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_font_size_override("font_size", 14)
	_outline(body)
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
	var total := total_unread()
	_pill.text = "\u25b8 Chat" + ("  %d new" % total if total > 0 else "")
	_pill.add_theme_color_override("font_color", GOLD if total > 0 else INK_DIM)
	_pill.tooltip_text = "Show chat (Enter to type)" + ("\n%d unread: %d Local, %d World" % [total, unread("local"), unread("global")] if total > 0 else "")


## Folding leaves one small button with the unread count, so the chat costs
## almost no screen and one click (or Enter) brings it back. A draft in the
## message field is kept.
func set_collapsed(on: bool) -> void:
	if on == _collapsed:
		return
	_collapsed = on
	_toggle.text = "+" if on else "\u2013"
	_toggle.tooltip_text = "Show chat" if on else "Hide chat"
	if on and is_typing():
		end_typing()
	_head.visible = not on
	_pill.visible = on
	custom_minimum_size.x = 0.0 if on else WIDTH
	show_tab(channel)
	if on:
		reset_size.call_deferred()
	collapsed_changed.emit(on)


func is_collapsed() -> bool:
	return _collapsed


func unread(ch: String) -> int:
	return int(_unread.get(ch, 0))


func total_unread() -> int:
	return unread("local") + unread("global")


## True while a text field has keyboard focus, so movement keys must not move.
func is_typing() -> bool:
	return _input.has_focus() or _friend_input.has_focus()


## Focuses the message field (Enter opens chat), remembering what had focus
## so end_typing() can hand it back.
func focus_input() -> void:
	if _collapsed:
		set_collapsed(false)
	if not channel in CHANNELS:
		show_tab("local")
	var before := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if before != _input and before != _friend_input:
		_focus_before = before
	_input.grab_focus()


## Leaves the text field: focus returns to what had it before typing (a tab
## or journal row) if it is still shown, otherwise to the world.
func end_typing() -> void:
	var back := _focus_before
	_focus_before = null
	if back != null and is_instance_valid(back) and back.is_visible_in_tree() and back.focus_mode != Control.FOCUS_NONE:
		back.grab_focus()
	elif is_inside_tree():
		var owner_now := get_viewport().gui_get_focus_owner()
		if owner_now == _input or owner_now == _friend_input:
			owner_now.release_focus()


func _set_active(on: bool) -> void:
	if on == _active:
		return
	_active = on
	add_theme_stylebox_override("panel", _active_box if on else _quiet_box)


func is_quiet() -> bool:
	return not _active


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


## A dark outline keeps lines readable over bright terrain while the chat is quiet.
func _outline(l: Label) -> void:
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.035, 0.02, 0.85))
	l.add_theme_constant_override("outline_size", 4)


## Firm while typing or under the pointer, quiet otherwise.
func _refresh_active() -> void:
	if not is_inside_tree():
		return
	_set_active(is_typing() or get_global_rect().has_point(get_global_mouse_position()))


## Esc in a text field leaves it (the field would otherwise keep the key).
func _leave_on_cancel(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		end_typing()
		accept_event()
