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
const AWAY := Color(0.62, 0.62, 0.58)
const UNDO_SECONDS := 8.0
const READD_WAIT := 10.0   # how long an early Undo waits for the removal to land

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
var _friend_count: Label
var _add: Button
var _undo: Button
var _undo_name := ""
var _undo_left := 0.0
var _readd_name := ""   # Undo pressed before the server confirmed the removal
var _readd_left := 0.0
var _key_press := false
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
	_quiet_box = UiStyle.box(Color(0.04, 0.065, 0.058, 0.42), Color(0.7, 0.54, 0.29, 0.28), 10, 1, 10.0)
	_active_box = UiStyle.box(Hud.PANEL, Color("b48a4a"), 10, 2, 10.0)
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
		UiStyle.reachable(b)   # Tab can switch channels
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
	UiStyle.reachable(_toggle)
	_toggle.tooltip_text = "Hide chat"
	_toggle.text = "\u2013"
	_toggle.custom_minimum_size = Vector2(30, 0)
	UiStyle.style_tab(_toggle)
	_toggle.pressed.connect(func() -> void: set_collapsed(not _collapsed))
	for b: Button in [_pill, _toggle]:   # remember whether a fold came from a key or the pointer
		b.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton:
				_key_press = false
			elif e.is_action("ui_accept"):
				_key_press = true
		)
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
	_friend_count = Label.new()
	_friend_count.name = "OnlineCount"
	_friend_count.add_theme_font_size_override("font_size", 12)
	_friend_count.add_theme_color_override("font_color", INK_DIM)
	_friend_box.add_child(_friend_count)
	var fs := ScrollContainer.new()
	fs.name = "FriendScroll"
	fs.follow_focus = true
	fs.custom_minimum_size = Vector2(0, LOG_HEIGHT - 36)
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
	UiStyle.style_button(add)
	UiStyle.reachable(add)
	add.pressed.connect(request_add)
	add_row.add_child(add)
	_add = add
	_undo = Button.new()
	_undo.name = "UndoRemove"
	_undo.text = "Undo"
	_undo.visible = false
	UiStyle.style_button(_undo)
	UiStyle.reachable(_undo)
	_undo.pressed.connect(undo_remove)
	add_row.add_child(_undo)
	_refresh_friends()
	show_tab("local")


func _process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if _undo_left > 0.0:
		_undo_left -= delta
		if _undo_left <= 0.0:
			_clear_undo()
	if _readd_left > 0.0:
		_readd_left -= delta
		if _readd_left <= 0.0 and _readd_name != "":
			_friend_hint.text = "%s is still a friend." % _readd_name   # the removal never landed
			_readd_name = ""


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
	var keyboard := _key_press and (_toggle.has_focus() or _pill.has_focus())   # folded or opened from the keyboard
	_key_press = false
	_head.visible = not on
	_pill.visible = on
	if keyboard:
		(_pill if on else _toggle).grab_focus.call_deferred()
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
	if _readd_name != "" and not (_readd_name in friends):
		_ask_readd(_readd_name)   # the removal landed: now the early Undo can ask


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


## Friends in list order: online first, then away, each as the server sent them.
func friend_order() -> PackedStringArray:
	var here := PackedStringArray()
	var away := PackedStringArray()
	for n in friends:
		if n in online:
			here.append(n)
		else:
			away.append(n)
	return here + away


func _refresh_friends() -> void:
	if _friend_list == null:
		return
	# Keep keyboard focus on the list across a rebuild (a confirmed removal).
	var held := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var focus_row := -1
	if held != null and held.get_parent() != null and held.get_parent().get_parent() == _friend_list:
		focus_row = held.get_parent().get_index()
	for c in _friend_list.get_children():
		c.free()
	if friends.is_empty():
		_friend_hint.text = "Add a villager by name. Friends show green in the world and on the map."
		_friend_count.text = ""
	else:
		var here := online_count()
		_friend_count.text = "%d of %d online" % [here, friends.size()]
	for n in friend_order():
		var on := n in online
		var row := HBoxContainer.new()
		row.name = "Friend_" + n
		row.custom_minimum_size.y = 30
		row.add_theme_constant_override("separation", 6)
		# Shape and word, not only colour: a filled dot and "Online", or a ring and "Away".
		var dot := Label.new()
		dot.name = "Dot"
		dot.text = "\u25cf" if on else "\u25cb"
		dot.add_theme_color_override("font_color", FRIEND if on else AWAY)
		dot.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(dot)
		var l := Label.new()
		l.name = "Name"
		l.text = n
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_color_override("font_color", FRIEND if on else INK_DIM)
		l.clip_text = true
		row.add_child(l)
		var status := Label.new()
		status.name = "Status"
		status.text = "Online" if on else "Away"
		status.add_theme_font_size_override("font_size", 12)
		status.add_theme_color_override("font_color", INK if on else AWAY)
		row.add_child(status)
		row.tooltip_text = "%s is %s" % [n, "online now" if on else "away"]
		var rm := Button.new()
		rm.name = "Remove"
		rm.text = "Remove"
		rm.tooltip_text = "Remove %s from friends (Undo for a few seconds)" % n
		UiStyle.style_button(rm)
		rm.add_theme_font_size_override("font_size", 12)
		UiStyle.reachable(rm)
		rm.pressed.connect(_remove_friend.bind(n))
		row.add_child(rm)
		_friend_list.add_child(row)
	if focus_row >= 0:
		var count := _friend_list.get_child_count()
		var target: Control = _undo if _undo.visible else _add
		if count > 0:
			target = _friend_list.get_child(mini(focus_row, count - 1)).get_node("Remove")
		target.grab_focus()


func online_count() -> int:
	var n := 0
	for f in friends:
		if f in online:
			n += 1
	return n


## Asks the server to remove a friend and offers Undo for a few seconds;
## Undo only asks to add them back (the server decides, as for any add).
func _remove_friend(n: String) -> void:
	friend_remove_requested.emit(n)
	_readd_name = ""   # a fresh Remove replaces any Undo still waiting
	_readd_left = 0.0
	_undo_name = n
	_undo_left = UNDO_SECONDS
	_undo.visible = true
	_undo.tooltip_text = "Ask to add %s back" % n
	_friend_hint.text = "Asked to remove %s." % n


## Undo works before or after the server confirms the removal. Before it
## does, the name is still listed: the intent is kept and the add is asked
## for once the removal lands (or dropped if it never does).
func undo_remove() -> bool:
	if _undo_name == "":
		return false
	var n := _undo_name
	_clear_undo()   # also keeps keyboard focus in the row
	if n in friends:
		_readd_name = n
		_readd_left = READD_WAIT
		_friend_hint.text = "Will ask to add %s back once the removal lands." % n
		return true
	_ask_readd(n)
	return true


func _ask_readd(n: String) -> void:
	_readd_name = ""
	_readd_left = 0.0
	_friend_hint.text = "Asked to add %s back." % n
	friend_add_requested.emit(n)


## Whether an early Undo is still waiting for the removal to land.
func readd_pending() -> String:
	return _readd_name


func _clear_undo() -> void:
	_undo_name = ""
	_undo_left = 0.0
	if _undo != null:
		if _undo.has_focus():   # the offer ran out under the keyboard: stay in the row
			_add.grab_focus()
		_undo.visible = false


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
