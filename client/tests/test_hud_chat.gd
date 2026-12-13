extends RefCounted
## UI-02: a quieter, collapsible chat with an unread count and one-click
## reopening, safe typing that hands focus back, and a modal journal that
## holds back gameplay keys (QA: J then 1 sent Quick).

var t

const SIZES := [Vector2i(1024, 576), Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(3440, 1440)]


## Stands in for main.gd: records every key that reaches _unhandled_input.
class KeySpy:
	extends Node
	var keys: Array = []

	func _unhandled_input(e: InputEvent) -> void:
		if e is InputEventKey and e.pressed:
			keys.append((e as InputEventKey).keycode)


func _frames(n: int = 3) -> void:
	for i in n:
		await t.process_frame


func _press(code: Key, unicode: int = 0) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.unicode = unicode
		e.pressed = down
		t.root.push_input(e)
	await t.process_frame


func _click(control: Control) -> void:
	var at := control.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = at
	t.root.push_input(motion, true)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = at
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		t.root.push_input(e, true)
	await _frames(2)


func _hud(res: Vector2i) -> Hud:
	t.root.size = res
	var hud := Hud.new()
	t.root.add_child(hud)
	return hud


func test_folded_chat_counts_unread_and_reopens_in_one_click() -> void:
	var hud := _hud(Vector2i(1280, 720))
	await _frames()
	var chat := hud.chat
	var open_w := chat.size.x
	chat._input.text = "half a thought"
	chat.set_collapsed(true)
	await _frames(2)
	var pill: Button = chat.find_child("Reopen", true, false)
	t.check(pill.visible and not chat.find_child("Header", true, false).visible, "folded chat is one small button")
	t.check(chat.size.x < open_w * 0.5, "folded chat gives back the width (%.0f < %.0f)" % [chat.size.x, open_w])
	t.eq(pill.text, "\u25b8 Chat", "no count while nothing is unread")
	hud.add_chat("local", "Wren", "Morning!")
	hud.add_chat("global", "Ash", "Fair at the square")
	hud.add_chat("global", "Ash", "Bring rivets")
	t.eq(chat.total_unread(), 3, "three unread")
	t.eq(pill.text, "\u25b8 Chat  3 new", "the count is on the button")
	t.check(pill.tooltip_text.contains("1 Local, 2 World"), "hover splits it by channel")
	t.eq(pill.get_theme_color("font_color"), ChatPanel.GOLD, "unread lifts the colour")
	await _click(pill)
	t.check(not chat.is_collapsed(), "one click reopens")
	t.eq(chat.unread("local"), 0, "the open channel is read")
	t.eq(chat.unread("global"), 2, "the other channel keeps its count")
	t.eq(chat._input.text, "half a thought", "a draft survives folding")
	t.check(hud.get_viewport().gui_get_focus_owner() == null, "reopening by click leaves no focus behind")
	chat.set_collapsed(true)
	_press(KEY_ENTER)
	await _frames(2)
	t.check(not chat.is_collapsed() and chat.is_typing(), "Enter reopens and starts typing")
	chat.end_typing()
	hud.free()


func test_quiet_until_used_and_focus_comes_back() -> void:
	var hud := _hud(Vector2i(1280, 720))
	await _frames()
	var chat := hud.chat
	t.check(chat.is_quiet(), "idle chat is quiet")
	var quiet: StyleBoxFlat = chat.get_theme_stylebox("panel")
	t.check(quiet.bg_color.a < 0.5, "a light veil when quiet (%.2f)" % quiet.bg_color.a)
	hud.add_chat("local", "Wren", "Over here")
	var line: Label = chat._list.get_child(0).get_child(1)
	t.check(line.get_theme_constant("outline_size") >= 3, "lines are outlined for bright ground")
	var tab := hud.side_panel.tab("gear")
	tab.grab_focus()
	chat.focus_input()
	await t.process_frame
	t.check(chat.is_typing() and not chat.is_quiet(), "typing firms the chat")
	_press(KEY_ESCAPE)
	await _frames(2)
	t.check(not chat.is_typing(), "Esc leaves the field")
	t.check(hud.get_viewport().gui_get_focus_owner() == tab, "focus returns to what had it before typing")
	t.check(chat.is_quiet(), "and the chat quiets again")
	hud.get_viewport().gui_release_focus()
	chat.focus_input()
	chat._input.text = "hi"
	_press(KEY_ENTER)
	await _frames(2)
	t.check(not chat.is_typing() and hud.get_viewport().gui_get_focus_owner() == null, "Enter sends and returns to the world")
	hud.free()


func test_typing_never_reaches_the_game() -> void:
	var hud := _hud(Vector2i(1280, 720))
	var spy := KeySpy.new()
	t.root.add_child(spy)
	await _frames()
	hud.chat.focus_input()
	await t.process_frame
	t.check(hud.blocks_gameplay_input(), "typing blocks gameplay input")
	for pair: Array in [[KEY_1, 49], [KEY_SPACE, 32], [KEY_W, 119], [KEY_M, 109], [KEY_F3, 0]]:
		await _press(pair[0], pair[1])
	t.eq(hud.chat._input.text, "1 wm", "keys become text")
	t.eq(spy.keys, [], "no key reached the game while typing")
	t.eq(hud.side_panel.current, "bag", "F3 does not switch tabs while typing")
	hud.chat.end_typing()
	await _press(KEY_1, 49)
	t.eq(spy.keys, [KEY_1], "after typing the key reaches the game again")
	spy.free()
	hud.free()


func test_journal_holds_gameplay_keys_until_it_closes() -> void:
	var hud := _hud(Vector2i(1280, 720))
	var spy := KeySpy.new()
	t.root.add_child(spy)
	await _frames()
	var changes: Array = []
	hud.modal_changed.connect(func(open: bool) -> void: changes.append(open))
	t.eq(hud.modal_name(), "", "nothing modal at first")
	var tab := hud.side_panel.tab("skills")
	tab.grab_focus()
	hud.toggle_journal()
	await _frames(2)
	t.eq(hud.modal_name(), "journal", "the journal is modal")
	t.check(hud.blocks_gameplay_input(), "and blocks gameplay input")
	t.eq(changes, [true], "modal_changed reports the open")
	for code: Key in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_SPACE, KEY_W, KEY_D, KEY_UP, KEY_M, KEY_B, KEY_G, KEY_H]:
		await _press(code)
	t.eq(spy.keys, [], "J then 1 (and every gameplay key) sends nothing")
	await _press(KEY_F2)
	t.eq(hud.side_panel.current, "gear", "F-keys still work the side panel")
	await _press(KEY_ESCAPE)
	await _frames(2)
	t.check(not hud.journal.visible, "Esc closes the journal")
	t.eq(spy.keys, [], "and is not also sent as a stop")
	t.eq(changes, [true, false], "modal_changed reports the close")
	t.check(hud.get_viewport().gui_get_focus_owner() == tab, "focus returns to what had it before")
	await _press(KEY_1)
	t.eq(spy.keys, [KEY_1], "normal bindings return on close")
	hud.toggle_journal()
	await _frames(2)
	await _press(KEY_J)
	t.eq(spy.keys, [KEY_1, KEY_J], "J passes through so the game can close the journal")
	hud.journal.hide()
	hud.get_viewport().gui_release_focus()
	spy.free()
	hud.free()


func test_chat_fits_every_window_open_and_folded() -> void:
	for res: Vector2i in SIZES:
		var hud := _hud(res)
		await _frames()
		for i in 12:
			hud.add_chat("local" if i % 2 == 0 else "global", "Villager%d" % i, "A fairly long line of chat to wrap across the panel width %d" % i)
		hud.log_event("Something happened")
		hud.set_gather_progress({"id": "t1", "skill": "woodcutting", "elapsed": 1, "steps": 12})
		await _frames(3)
		var screen := Rect2(Vector2.ZERO, hud._root.size)
		for folded in [false, true]:
			hud.chat.set_collapsed(folded)
			await _frames(3)
			var r := hud.chat.get_global_rect()
			t.check(screen.encloses(r), "chat on screen at %s folded=%s (%s)" % [res, folded, r])
			for other: Control in [hud._root.get_node("Identity"), hud._root.get_node("RightColumn"), hud._root.get_node("ActionBar")]:
				t.check(not r.intersects(other.get_global_rect()), "chat clears %s at %s folded=%s (%s / %s)" % [other.name, res, folded, r, other.get_global_rect()])
			t.check(hud._log.get_global_rect().end.y <= r.position.y + 1.0, "log sits above the chat at %s folded=%s" % [res, folded])
		var pill: Button = hud.chat.find_child("Reopen", true, false)
		t.check(pill.size.y >= 32.0 and pill.size.x >= 90.0, "the folded button is a comfortable target at %s (%s)" % [res, pill.size])
		hud.free()
	t.root.size = Vector2i(1600, 900)
