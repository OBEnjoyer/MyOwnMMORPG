extends RefCounted
## UI-03: the strongbox, exchange, trader, gear bench and dye book share the
## HUD's brass controls and the satchel's slot look; big stacks fit their
## corner; and both the strongbox and the exchange work from the keyboard
## alone without ever dropping focus back to the game mid-transfer.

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


func _press(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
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


func _focus(hud: Hud) -> Control:
	return hud.get_viewport().gui_get_focus_owner()


static func _exchange(phase: String, revision: int, mine: Dictionary, theirs: Dictionary, token := "tok9") -> Dictionary:
	return {"token": token, "phase": phase, "partner": "Wren", "revision": revision, "expires_tick": 400, "mine": mine, "theirs": theirs}


func test_every_counter_shares_one_brass_look() -> void:
	var hud := _hud(Vector2i(1280, 720))
	await _frames()
	var theme: Theme = hud.bank.theme
	t.check(theme != null and theme.has_stylebox("normal", "Button"), "the centre windows carry a button theme")
	for n: String in Hud.CENTRE_ORDER:
		t.check((hud.get(n) as Control).theme == theme, "%s uses the same counter theme" % n)
	var normal := theme.get_stylebox("normal", "Button")
	for panel: Control in [hud.bank, hud.trader, hud.exchange, hud.gear_panel, hud.clothier]:
		var close := panel.find_child("Close", true, false) as Button
		if close != null:
			t.check(close.get_theme_stylebox("normal") == normal, "%s's close button is the shared brass control" % panel.name)
	t.check(hud.trader.get_theme_stylebox("panel") == hud._root.theme.get_stylebox("panel", "PanelContainer"), "the window frame still comes from the HUD theme")
	hud.bank.open({"x": 6, "y": 5, "items": {"ore": 3}, "revision": 1}, {"fish": 4}, true)
	await _frames()
	var cell: Button = hud.bank.find_child("deposit_fish", true, false)
	t.eq((cell.get_theme_stylebox("normal") as StyleBoxFlat).bg_color, Hud.SLOT_FILLED, "a strongbox stack sits in the satchel's slot colour")
	t.eq((cell.get_theme_stylebox("disabled") as StyleBoxFlat).bg_color, Hud.SLOT_EMPTY, "and sinks to the empty slot colour when it cannot move")
	t.eq((cell.get_theme_stylebox("focus") as StyleBoxFlat).border_color, UiStyle.FOCUS, "a focused stack shows the shared focus ring")
	var chosen: Button = hud.bank.find_child("Amount1", true, false)
	t.check(chosen.button_pressed and (chosen.get_theme_stylebox("pressed") as StyleBoxFlat).border_width_top == 3, "the chosen amount shows a brass top edge")
	hud.free()


func test_big_stacks_fit_their_corner_at_every_size() -> void:
	for res: Vector2i in SIZES:
		var hud := _hud(res)
		await _frames()
		hud.bank.open({"x": 6, "y": 5, "items": {"ore": 123456}, "revision": 1}, {"wood": 12500, "fish": 7}, true)
		await _frames()
		var screen := Rect2(Vector2.ZERO, hud._root.size)
		t.check(screen.encloses(hud.bank.get_global_rect()), "the strongbox stays on screen at %s" % res)
		for pair: Array in [["withdraw_ore", "123k", 123456], ["deposit_wood", "12.5k", 12500], ["deposit_fish", "7", 7]]:
			var cell: Button = hud.bank.find_child(pair[0], true, false)
			var count: Label = cell.get_node("Count")
			var box := cell.get_global_rect()
			var digits := count.get_theme_font("font").get_string_size(count.text, HORIZONTAL_ALIGNMENT_LEFT, -1, count.get_theme_font_size("font_size"))
			t.eq(count.text, pair[1], "%s reads %s at %s" % [pair[0], pair[1], res])
			t.check(box.encloses(count.get_global_rect()) and digits.x <= box.size.x - 8.0, "%s count stays inside its cell at %s (%.0f of %.0f)" % [pair[0], res, digits.x, box.size.x])
			t.check(cell.tooltip_text.contains("\u00d7%d" % pair[2]), "the exact count is in the tooltip (%s)" % cell.tooltip_text)
		hud.free()
	t.root.size = Vector2i(1600, 900)


func test_strongbox_works_from_the_keyboard() -> void:
	var hud := _hud(Vector2i(1280, 720))
	await _frames()
	var sent: Array = []
	hud.bank.transfer_requested.connect(func(kind: String, id: String, count: int, rev: int) -> void: sent.append([kind, id, count, rev]))
	hud.bank.open({"x": 6, "y": 5, "items": {"ore": 3}, "revision": 4}, {"fish": 12, "wood": 2}, true)
	await _frames()
	t.check(_focus(hud) == null, "opening the strongbox takes no focus from the game")
	t.check(hud.open_window() == hud.bank, "the strongbox is the open window")
	await _press(KEY_TAB)
	t.check(_focus(hud) == hud.bank.find_child("deposit_fish", true, false), "Tab steps onto the first satchel stack (%s)" % _focus(hud))
	await _frames(1)
	var note: Label = hud.bank.find_child("Note", true, false)
	t.check(note.text.contains("Silverfin") and note.text.contains("Enter to deposit 1"), "the note says what Enter does (%s)" % note.text)
	await _press(KEY_ENTER)
	t.eq(sent, [["deposit", "fish", 1, 4]], "Enter deposits the chosen amount once")
	t.check(not hud.chat.is_typing(), "and does not open chat")
	# The last fish went in: focus moves to the stack now in its place.
	hud.bank.refresh({"x": 6, "y": 5, "items": {"ore": 3, "fish": 12}, "revision": 5}, {"wood": 2}, true)
	await _frames(1)
	t.check(_focus(hud) == hud.bank.find_child("deposit_wood", true, false), "a stack that ran out hands focus to its neighbour (%s)" % _focus(hud))
	hud.bank.refresh({"x": 6, "y": 5, "items": {"ore": 3, "fish": 12, "wood": 2}, "revision": 6}, {}, true)
	await _frames(1)
	t.check(_focus(hud) != null and str(_focus(hud).name).begins_with("withdraw_"), "an empty satchel hands focus to the strongbox side (%s)" % _focus(hud))
	var spy := KeySpy.new()
	t.root.add_child(spy)
	await _press(KEY_SPACE)
	t.eq(sent[-1], ["withdraw", "fish", 1, 6], "Space moves the focused stack")
	t.check(not spy.keys.has(KEY_SPACE), "and never reaches the game as guard (%s)" % [spy.keys])
	spy.free()
	await _press(KEY_ESCAPE)
	t.check(not hud.bank.visible and _focus(hud) == null, "Esc closes it and gives the keys back to the game")
	# A mouse click still moves a stack but leaves Space and Enter to the game.
	hud.bank.open({"x": 6, "y": 5, "items": {"ore": 3}, "revision": 7}, {"fish": 12}, true)
	await _frames()
	await _click(hud.bank.find_child("deposit_fish", true, false))
	t.eq(sent[-1], ["deposit", "fish", 1, 7], "a click deposits")
	t.check(_focus(hud) == null, "and does not keep focus (%s)" % _focus(hud))
	hud.free()


func test_exchange_keyboard_starts_safe() -> void:
	var hud := _hud(Vector2i(1280, 720))
	await _frames()
	var none := {"id": "", "count": 0, "confirmed": false}
	hud.exchange.refresh(_exchange("incoming", 1, none, none), {"wood": 10, "badge": 1}, 300)
	await _frames()
	t.check(_focus(hud) == null, "an invitation takes no focus by itself")
	await _press(KEY_TAB)
	t.check(_focus(hud) == hud.exchange.find_child("Accept", true, false), "Tab lands on Accept for an invitation")
	_focus(hud).release_focus()
	var offer := {"id": "ore", "count": 3, "confirmed": true}
	hud.exchange.refresh(_exchange("editing", 2, {"id": "wood", "count": 1, "confirmed": false}, offer, "tok10"), {"wood": 10, "badge": 1}, 300)
	await _frames()
	await _press(KEY_TAB)
	t.check(_focus(hud) == hud.exchange.find_child("offer_wood", true, false), "Tab skips the equipment it cannot offer and never lands on Confirm (%s)" % _focus(hud))
	await _frames(1)
	var note: Label = hud.exchange.find_child("Note", true, false)
	t.check(note.text.contains("Wren has confirmed"), "the partner's confirmation still leads the note (%s)" % note.text)
	offer.confirmed = false
	hud.exchange.refresh(_exchange("editing", 3, {"id": "wood", "count": 1, "confirmed": false}, offer, "tok10"), {"wood": 10, "badge": 1}, 300)
	await _frames(1)
	t.check(_focus(hud) == hud.exchange.find_child("offer_wood", true, false), "focus stays on its stack across snapshots")
	t.check(note.text.contains("Alder logs") and note.text.contains("Enter to offer 1"), "then the note says what Enter does (%s)" % note.text)
	var badge: Button = hud.exchange.find_child("offer_badge", true, false)
	t.check(badge.tooltip_text.contains("Equipment") and badge.tooltip_text.contains("\u00d71"), "a blocked stack still names itself and why (%s)" % badge.tooltip_text)
	hud.free()


func test_enter_on_a_focused_tab_stays_in_the_hud() -> void:
	var hud := _hud(Vector2i(1280, 720))
	await _frames()
	var spy := KeySpy.new()
	t.root.add_child(spy)
	var skills := hud.side_panel.tab("skills")
	skills.grab_focus()
	await _press(KEY_ENTER)
	t.eq(hud.side_panel.current, "skills", "Enter opens the focused tab")
	t.check(not hud.chat.is_typing(), "without also opening chat")
	await _press(KEY_SPACE)
	t.check(not spy.keys.has(KEY_SPACE) and not spy.keys.has(KEY_ENTER), "neither key reaches the game (%s)" % [spy.keys])
	skills.release_focus()
	await _press(KEY_ENTER)
	t.check(hud.chat.is_typing(), "with nothing focused, Enter still opens chat")
	spy.free()
	hud.free()


func test_hud_keyboard_focus_holds_back_movement_until_the_world_is_clicked() -> void:
	for res: Vector2i in [Vector2i(1024, 576), Vector2i(3440, 1440)]:
		var hud := _hud(res)
		await _frames()
		hud.bank.open({"x": 6, "y": 5, "items": {"ore": 3}, "revision": 1}, {"fish": 4}, true)
		await _frames()
		t.check(not hud.blocks_gameplay_input(), "an open window alone does not block the game at %s" % res)
		await _press(KEY_TAB)
		t.check(hud.focused_button() != null and hud.blocks_gameplay_input(), "while the keyboard drives the strongbox, polled walking is held back at %s" % res)
		var world := Vector2(hud._root.size.x * 0.45, 40.0)
		t.check(not hud.is_over_ui(world), "the test point %s is open field" % world)
		var spy := KeySpy.new()
		t.root.add_child(spy)
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.position = world
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down
			t.root.push_input(e, true)
		await _frames(1)
		t.check(_focus(hud) == null and not hud.blocks_gameplay_input(), "a click on the field hands the keyboard back at %s" % res)
		spy.free()
		# A click inside the window keeps working as before.
		await _press(KEY_TAB)
		var cell: Button = hud.bank.find_child("deposit_fish", true, false)
		t.check(cell.has_focus(), "Tab steps back in")
		await _click(cell)
		t.check(_focus(hud) == null, "a click on a stack still lets go of focus")
		hud.free()
	t.root.size = Vector2i(1600, 900)


## QA (High): with a HUD button holding keyboard focus, gameplay key-downs
## must not reach the game. Polled walking is main.gd's own guard.
func test_focused_hud_button_holds_back_gameplay_keys() -> void:
	for res: Vector2i in [Vector2i(1024, 576), Vector2i(3440, 1440)]:
		var hud := _hud(res)
		await _frames()
		var spy := KeySpy.new()
		t.root.add_child(spy)
		hud.chat.find_child("Tab_friends", true, false).grab_focus()
		for code: Key in [KEY_D, KEY_W, KEY_1, KEY_4, KEY_SPACE, KEY_M, KEY_B, KEY_RIGHT]:
			await _press(code)
		t.eq(spy.keys.filter(func(c: int) -> bool: return c != KEY_J), [], "no gameplay key reaches the game while a tab has focus at %s" % res)
		await _press(KEY_ESCAPE)
		t.check(_focus(hud) == null and not spy.keys.has(KEY_ESCAPE), "Esc hands the keys back without also reaching the game")
		await _press(KEY_D)
		t.check(spy.keys.has(KEY_D), "then D reaches the game again")
		# An open window still closes on Esc first.
		hud.bank.open({"x": 6, "y": 5, "items": {"ore": 3}, "revision": 1}, {"fish": 4}, true)
		await _frames()
		await _press(KEY_TAB)
		await _press(KEY_ESCAPE)
		t.check(not hud.bank.visible, "Esc on a focused stack still closes the strongbox")
		spy.free()
		hud.free()
	t.root.size = Vector2i(1600, 900)
