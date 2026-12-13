extends RefCounted
## UI-01: the compact HUD. One collapsible side panel with Bag, Gear, Skills
## and Quests tabs under the round map, kept on screen and clear of the
## action bar, identity card and chat at small, common and ultrawide sizes.

var t

const SIZES := [Vector2i(1024, 600), Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(2560, 1080), Vector2i(3440, 1440)]


func _quests(n: int) -> Array:
	var out: Array = []
	for i in n:
		var status: String = ["complete", "active", "available", "locked"][mini(i, 3)] if i < 4 else "locked"
		out.append({"id": "q%d" % i, "title": "Story number %d with a longer title" % (i + 1), "status": status, "description": "", "requires": "",
			"objectives": [{"label": "Do a thing", "current": 1, "required": 1}], "rewards": {}})
	return out


func _skills(n: int) -> Array:
	var out: Array = []
	for i in n:
		out.append({"id": "skill%d" % i, "name": "Skill %d" % i, "xp": i * 10, "level": 1 + i % 7, "floor": 0, "next": 200, "perk": ""})
	return out


func _key(hud: Hud, code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	hud._unhandled_key_input(e)


func _frames(n: int = 3) -> void:
	for i in n:
		await t.process_frame


func test_one_page_at_a_time_with_keys_and_collapse() -> void:
	t.root.size = Vector2i(1600, 900)
	var hud := Hud.new()
	t.root.add_child(hud)
	await _frames()
	var side := hud.side_panel
	t.eq(side.ids(), PackedStringArray(["bag", "gear", "skills", "quests"]), "four tabs in order")
	t.eq(side.current, "bag", "the bag opens first")
	for id: String in side.ids():
		var b := side.tab(id)
		t.check(b.focus_mode == Control.FOCUS_ALL and b.tooltip_text.contains("F"), "%s tab is focusable and names its key" % id)
	var keys := {KEY_F2: "gear", KEY_F3: "skills", KEY_F4: "quests", KEY_F1: "bag"}
	for code: Key in keys:
		_key(hud, code)
		await t.process_frame
		var want: String = keys[code]
		t.eq(side.current, want, "key opens %s" % want)
		var shown := 0
		for id: String in side.ids():
			if side.page(id).visible:
				shown += 1
		t.eq(shown, 1, "only one page shows (%s)" % want)
		t.check(side.tab(want).button_pressed, "%s tab is marked selected" % want)
		t.eq(side.title_text(), want.capitalize(), "header names the page")
	var open_h: float = (hud._root.get_node("RightColumn") as Control).get_combined_minimum_size().y
	_key(hud, KEY_F1)   # the open tab's key folds the panel
	await _frames(2)
	t.check(side.collapsed and not side.tab("bag").button_pressed, "pressing the open tab folds the panel")
	var folded_h: float = (hud._root.get_node("RightColumn") as Control).get_combined_minimum_size().y
	t.check(folded_h < open_h - 100.0, "folded column is short (%.0f < %.0f)" % [folded_h, open_h])
	var below := side.get_global_rect().end + Vector2(-20, 60)
	t.check(not hud.is_over_ui(below), "the world under a folded panel takes clicks")
	side.tab("skills").pressed.emit()
	t.check(not side.collapsed and side.current == "skills", "any tab unfolds to its page")
	(side.find_child("Collapse", true, false) as Button).pressed.emit()
	t.check(side.collapsed, "the chevron folds")
	(side.find_child("Collapse", true, false) as Button).pressed.emit()
	t.check(not side.collapsed and side.current == "skills", "and unfolds to the same page")
	hud._show_pack_tab("Gear")
	t.eq(side.current, "gear", "old tab names still select pages")
	t.check(hud._craft_gear_button.is_visible_in_tree(), "gear crafting sits on the Gear page")
	hud.chat.focus_input()
	await t.process_frame
	_key(hud, KEY_F3)
	t.eq(side.current, "gear", "tab keys are ignored while typing")
	hud.get_viewport().gui_release_focus()
	hud.free()


func test_panel_fits_every_window() -> void:
	for res: Vector2i in SIZES:
		t.root.size = res
		var hud := Hud.new()
		t.root.add_child(hud)
		await _frames()
		hud.set_counts({"wood": 3, "ore": 2, "fish": 1, "herbs": 4, "willow": 1, "tin": 1, "perch": 2, "sage": 1, "dust": 1, "marks": 120, "rowan": 1, "yew": 1, "eel": 1, "peat": 2}, {}, _skills(19))
		hud.set_quests(_quests(10), [])
		hud.set_gather_progress({"id": "t1", "skill": "woodcutting", "elapsed": 1, "steps": 12})
		hud.log_event("A line in the log")
		hud._fit_satchel()
		await _frames(4)
		var screen := Rect2(Vector2.ZERO, hud._root.size)
		var col: Control = hud._root.get_node("RightColumn")
		var bar: Control = hud._root.get_node("ActionBar")
		for id: String in hud.side_panel.ids():
			hud.side_panel.select(id)
			hud._fit_satchel()
			await _frames(2)
			var r := col.get_global_rect()
			var page := hud.side_panel.page(id)
			t.check(screen.encloses(r), "%s column on screen at %s (%s)" % [id, res, r])
			t.check(screen.encloses(page.get_global_rect()), "%s page on screen at %s" % [id, res])
			t.check(page.size.y >= SidePanel.TAB_HEIGHT * 2.0, "%s page has room at %s (%.0f)" % [id, res, page.size.y])
			for other: Control in [bar, hud._root.get_node("Identity"), hud.chat]:
				t.check(not r.intersects(other.get_global_rect()), "%s column clears %s at %s (%s / %s)" % [id, other.name, res, r, other.get_global_rect()])
		for id: String in hud.side_panel.ids():
			var b := hud.side_panel.tab(id)
			t.check(screen.encloses(b.get_global_rect()) and b.size.y >= 40.0 and b.size.x >= 40.0, "%s tab is a large target at %s (%s)" % [id, res, b.size])
		t.check(col.size.x <= Hud.COLUMN_WIDTH + 1.0, "column keeps its width at %s (%.0f)" % [res, col.size.x])
		# The tallest pages scroll instead of growing.
		hud.side_panel.select("skills")
		await _frames(2)
		var last: Control = hud.skills_panel.get_child(18)
		hud._skills_scroll.ensure_control_visible(last)
		await _frames(2)
		t.check(last.get_global_rect().end.y <= hud._skills_scroll.get_global_rect().end.y + 1.0, "last skill reachable at %s" % res)
		hud.side_panel.select("quests")
		await _frames(2)
		var jb: Control = hud._root.find_child("JournalButton", true, false)
		t.check(jb.is_visible_in_tree() and screen.encloses(jb.get_global_rect()), "journal button on screen at %s" % res)
		t.check(hud.quest_summary.get_child_count() == 10, "ten stories listed at %s" % res)
		hud.free()
	t.root.size = Vector2i(1600, 900)


func test_badges_and_quest_rows() -> void:
	t.root.size = Vector2i(1280, 720)
	var hud := Hud.new()
	t.root.add_child(hud)
	await _frames()
	var side := hud.side_panel
	hud.set_counts({"wood": 1}, {})
	side.select("skills")
	hud.set_counts({"wood": 1}, {})
	t.eq(side.badge_text("bag"), "", "no badge without a gain")
	hud.set_counts({"wood": 2}, {})
	t.eq(side.badge_text("bag"), "+", "a gain marks the hidden bag")
	hud.set_counts({"wood": 2, "marks": 50}, {})
	side.select("bag")
	t.eq(side.badge_text("bag"), "", "opening the bag clears its mark")
	hud.set_counts({"wood": 3}, {})
	t.eq(side.badge_text("bag"), "", "the open page never shows a mark")
	var quests := _quests(4)   # complete, active (met), available, locked
	hud.set_quests(quests, [])
	t.eq(side.badge_text("quests"), "2", "one to hand in and one to start")
	t.eq(hud.quest_summary.ready_count, 1, "met objectives mark one ready")
	var ready_row: Button = hud.quest_summary.get_node("Row_q1")
	t.check(ready_row.text.begins_with("\u2605") and ready_row.tooltip_text.contains("Ready to complete"), "the ready story stands out")
	t.check((hud.quest_summary.get_node("Row_q0") as Button).text.begins_with("\u2713"), "completed story is ticked")
	side.select("quests")
	await _frames(2)
	ready_row.pressed.emit()
	await t.process_frame
	t.check(hud.journal.visible and hud.journal.selected == "q1", "a row opens that story in the journal")
	t.eq(side.badge_text("quests"), "", "the open Quests page shows no badge")
	hud.free()
	t.root.size = Vector2i(1600, 900)


func test_compact_identity_and_run_state() -> void:
	t.root.size = Vector2i(1280, 720)
	var hud := Hud.new()
	t.root.add_child(hud)
	await _frames()
	hud.set_player_name("Fern")
	hud.set_connection("connected", "Connected")
	hud.set_peers(3)
	await _frames(2)
	var card: Control = hud._root.get_node("Identity")
	t.check(card.size.y <= 100.0, "identity card is three short rows (%.0f)" % card.size.y)
	var sound: Button = card.find_child("Sound", true, false)
	var quality: Button = card.find_child("Quality", true, false)
	t.check(is_equal_approx(sound.get_global_rect().position.y, quality.get_global_rect().position.y), "Graphics and Sound share a row")
	t.eq(hud._peers_label.text, "\u00b7 3 here", "villager count is short")
	t.check(hud._peers_label.tooltip_text.contains("3 villagers"), "and explained on hover")
	var state: Label = hud._run_button.get_node("RunState")
	t.eq(state.text, "Walk", "walking is written under the icon")
	var toggles: Array = []
	hud.run_toggled.connect(func(on: bool) -> void: toggles.append(on))
	hud._run_button.button_pressed = true
	t.eq(state.text, "Run", "running is written under the icon")
	t.eq(toggles, [true], "the button still asks to run")
	hud.set_running(false)
	t.eq(state.text, "Walk", "server state updates the words without a request")
	t.eq(toggles, [true], "no request from server state")
	var rb := hud._run_button.get_global_rect()
	t.check(rb.encloses(state.get_global_rect()), "the words sit inside the button (%s in %s)" % [state.get_global_rect(), rb])
	hud.free()
	t.root.size = Vector2i(1600, 900)


func test_journal_reads_clearly_with_ten_stories() -> void:
	for res: Vector2i in [Vector2i(1024, 600), Vector2i(1600, 900), Vector2i(2560, 1080)]:
		t.root.size = res
		var hud := Hud.new()
		t.root.add_child(hud)
		await _frames()
		var quests := _quests(10)
		quests[1].objectives = [{"label": "Cut alder", "current": 2, "required": 5}, {"label": "Mine ore", "current": 3, "required": 3}]
		quests[1].rewards = {"woodcutting": 20, "mining": 15}
		quests[2].objectives = [{"label": "Visit the tower", "current": 0, "required": 1}]
		hud.set_quests(quests, [{"id": "woodcutting", "name": "Woodcutting"}, {"id": "mining", "name": "Mining"}])
		hud.journal.select("q1")
		hud.toggle_journal()
		await _frames(4)
		var screen := Rect2(Vector2.ZERO, hud._root.size)
		t.check(screen.encloses(hud.journal.get_global_rect()), "journal on screen at %s (%s)" % [res, hud.journal.get_global_rect()])
		var list: ScrollContainer = hud.journal.find_child("ListScroll", true, false)
		var tenth: Button = hud.journal.find_child("Quest_q9", true, false)
		t.check(tenth != null and tenth.focus_mode == Control.FOCUS_ALL, "the tenth story has a focusable row at %s" % res)
		list.ensure_control_visible(tenth)
		await _frames(2)
		t.check(list.get_global_rect().encloses(tenth.get_global_rect()), "the tenth story scrolls into view at %s" % res)
		var rows := hud.journal.find_children("Objective*", "VBoxContainer", true, false)
		t.eq(rows.size(), 2, "one row per objective")
		var first_bar: ProgressBar = rows[0].get_node("Bar")
		t.check(is_equal_approx(first_bar.value, 2.0) and is_equal_approx(first_bar.max_value, 5.0), "a bar shows 2 of 5")
		t.eq((rows[0].find_child("Count", true, false) as Label).text, "2 / 5", "and the count says so")
		t.check((rows[1].find_child("Text", true, false) as Label).text.begins_with("\u2713"), "a met objective is ticked")
		var rewards: Label = hud.journal.find_child("Rewards", true, false)
		t.eq(rewards.text, "+20 Woodcutting XP\n+15 Mining XP", "one reward per line")
		hud.journal.select("q2")
		await _frames(2)
		var avail_bar: ProgressBar = hud.journal.find_children("Objective*", "VBoxContainer", true, false)[0].get_node("Bar")
		t.check(avail_bar.modulate.a < 1.0, "a story not yet accepted is dimmed")
		var action := hud.journal.action_button()
		t.check(action != null and action.text == "Accept quest" and not action.disabled, "accept offered for an available story")
		var detail: ScrollContainer = hud.journal.find_child("DetailScroll", true, false)
		detail.ensure_control_visible(action)
		await _frames(2)
		t.check(detail.get_global_rect().encloses(action.get_global_rect()), "accept reachable at %s" % res)
		hud.free()
	t.root.size = Vector2i(1600, 900)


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


func test_item_tooltips_counts_and_keyboard() -> void:
	t.root.size = Vector2i(1600, 900)
	var hud := Hud.new()
	t.root.add_child(hud)
	await _frames()
	hud.set_gear_catalog([{"id": "tidebrand", "effect": "+2 Power"}])
	hud.set_counts({"wood": 3, "ore": 1, "tidebrand": 1, "marks": 123456}, {})
	await _frames(2)
	t.eq(hud._items_box.get_node("Item_wood").tooltip_text, "Alder logs  \u00d73", "a stack names its exact count")
	t.eq(hud._items_box.get_node("Item_ore").tooltip_text, "Russet ore", "a single item is just its name")
	t.eq(hud._items_box.get_node("Item_tidebrand").tooltip_text, "Tidebrand\n+2 Power\nWorn: Weapon\nClick to equip", "a wearable: name, effect, slot, action")
	t.eq((hud._counts["marks"] as Label).text, "123k", "big counts stay legible in the corner")
	t.eq(hud._items_box.get_node("Item_marks").tooltip_text, "Marks  \u00d7123456", "the exact amount is on hover")
	t.eq([Hud.short_count(9999), Hud.short_count(12500), Hud.short_count(10000), Hud.short_count(2500000)], ["9999", "12.5k", "10k", "2.5M"], "short counts")
	hud.set_counts({"wood": 4, "ore": 1, "tidebrand": 1, "marks": 123456}, {})
	t.eq(hud._items_box.get_node("Item_wood").tooltip_text, "Alder logs  \u00d74", "the tooltip follows the count")
	var wears: Array = []
	hud.equip_requested.connect(func(id: String) -> void: wears.append(["equip", id]))
	hud.unequip_requested.connect(func(id: String) -> void: wears.append(["unequip", id]))
	var cell: Control = hud._items_box.get_node("Item_tidebrand")
	t.check(cell.focus_mode == Control.FOCUS_ALL, "a wearable can be reached with Tab")
	cell.grab_focus()
	var enter := InputEventAction.new()
	enter.action = "ui_accept"
	enter.pressed = true
	cell.gui_input.emit(enter)
	t.eq(wears, [["equip", "tidebrand"]], "Enter on a focused wearable equips it")
	hud.set_equipment({"weapon": "tidebrand"})
	var slot: Control = hud._gear_box.get_node("Weapon")
	t.eq(slot.tooltip_text, "Tidebrand\n+2 Power\nWorn: Weapon\nClick to remove", "a worn slot uses the same shape")
	slot.gui_input.emit(enter)
	t.eq(wears[-1], ["unequip", "tidebrand"], "Enter on a worn slot removes it")
	hud.get_viewport().gui_release_focus()
	# A mouse click on a tab works but leaves no focus behind, so Space and
	# Enter keep reaching the game.
	await _click(hud.side_panel.tab("skills"))
	t.eq(hud.side_panel.current, "skills", "a real click opens the tab")
	await _frames(2)
	t.check(hud.get_viewport().gui_get_focus_owner() == null, "and leaves no control focused")
	hud.free()


func test_materials_and_keyboard_access() -> void:
	t.root.size = Vector2i(1280, 720)
	var hud := Hud.new()
	t.root.add_child(hud)
	await _frames()
	# Quiet surfaces lean river green; usable controls stay warm bronze.
	t.check(Hud.PANEL.g > Hud.PANEL.r and Hud.PANEL.g >= Hud.PANEL.b, "panels are dark river green (%s)" % Hud.PANEL)
	var tab_box: StyleBoxFlat = hud.side_panel.tab("gear").get_theme_stylebox("normal")
	t.check(tab_box.bg_color.r > tab_box.bg_color.g and tab_box.border_color.r > tab_box.border_color.b, "tabs are warm bronze with a brass edge")
	# Every icon draws at small and large sizes without errors.
	var host := Control.new()
	hud._root.add_child(host)
	for k: String in TabIcon.KINDS:
		for px in [16.0, 28.0, 64.0]:
			host.add_child(TabIcon.new(k, px))
	for k: String in ["coin", "bell", "wood", "ore", "fish", "herb"]:
		host.add_child(Glyph.new(k, 40.0))
	await _frames(2)
	t.eq(host.get_child_count(), TabIcon.KINDS.size() * 3 + 6, "icons built")
	host.free()
	# A focused tab names itself in the header; leaving restores the page info.
	hud.set_counts({"wood": 2}, {})
	var info: Label = hud.side_panel.find_child("Info", true, false)
	var before := info.text
	hud.side_panel.tab("skills").grab_focus()
	t.eq(info.text, "Skills (F3), Enter opens", "keyboard focus names the tab")
	hud.get_viewport().gui_release_focus()
	t.eq(info.text, before, "and the page info returns")
	# The journal opens with focus on the shown story; Down walks the list.
	var quests := _quests(4)
	hud.set_quests(quests, [])
	hud.journal.select("q1")
	hud.toggle_journal()
	await _frames(3)
	var focus := hud.get_viewport().gui_get_focus_owner()
	t.check(focus != null and focus.name == "Quest_q1", "the shown story has focus (%s)" % (focus.name if focus != null else "none"))
	var down := InputEventKey.new()
	down.keycode = KEY_DOWN
	down.physical_keycode = KEY_DOWN
	down.pressed = true
	t.root.push_input(down)
	await _frames(2)
	focus = hud.get_viewport().gui_get_focus_owner()
	t.check(focus != null and focus.name == "Quest_q2", "Down moves to the next story (%s)" % (focus.name if focus != null else "none"))
	hud.toggle_journal()
	await _frames(2)
	t.check(hud.get_viewport().gui_get_focus_owner() == null, "closing hands focus back to the world")
	# A new item rebuilds the bag but keeps the focused item and the scroll.
	var many := {}
	for k: String in ["wood", "ore", "fish", "herbs", "willow", "tin", "perch", "sage", "dust", "rowan", "yew", "eel", "peat", "heather", "dace", "myrtle", "shale", "sunstone", "tidebrand"]:
		many[k] = 1
	hud.set_counts(many, {})
	hud.side_panel.select("bag")
	await _frames(3)
	var worn: Control = hud._items_box.get_node("Item_tidebrand")
	worn.grab_focus()
	hud._satchel_scroll.scroll_vertical = 40
	await t.process_frame
	var kept := hud._satchel_scroll.scroll_vertical
	many["chitin"] = 1
	hud.set_counts(many, {})
	await _frames(3)
	focus = hud.get_viewport().gui_get_focus_owner()
	t.check(focus != null and focus.name == "Item_tidebrand" and focus != worn, "the same item keeps focus after a rebuild")
	t.check(kept > 0 and hud._satchel_scroll.scroll_vertical == kept, "the bag keeps its scroll (%d, was %d)" % [hud._satchel_scroll.scroll_vertical, kept])
	t.eq(hud.side_panel.current, "bag", "and its tab")
	hud.get_viewport().gui_release_focus()
	hud.free()
	t.root.size = Vector2i(1600, 900)


func test_warning_banner_has_a_shape() -> void:
	t.root.size = Vector2i(1024, 576)
	var hud := Hud.new()
	t.root.add_child(hud)
	await _frames()
	hud.show_banner("Connection lost. Reconnecting")
	await _frames(2)
	var banner: Control = hud._root.get_node("Banner")
	var mark: TabIcon = banner.find_child("Warning", true, false)
	t.check(banner.visible and mark != null and mark.is_visible_in_tree() and mark.kind == "warning", "the banner carries a warning shape, not only a colour")
	t.check(Rect2(Vector2.ZERO, hud._root.size).encloses(banner.get_global_rect()), "banner on screen at 1024x576")
	hud.show_banner("")
	t.check(not banner.visible, "an empty message hides it")
	hud.free()
	t.root.size = Vector2i(1600, 900)


func test_empty_gear_slots_show_a_ghost() -> void:
	t.root.size = Vector2i(1024, 600)
	var hud := Hud.new()
	t.root.add_child(hud)
	await _frames()
	hud.side_panel.select("gear")
	hud.set_equipment({})
	await _frames()
	var expect := {"Weapon": "blade", "Body": "coat", "Head": "circlet", "Shield": "shield", "Boots": "boots", "Trinket": "bell"}
	for slot: String in expect:
		var cell: Control = hud._gear_box.get_node(slot)
		var ghost: Glyph = cell.find_child("Ghost", true, false)
		var icon: Glyph = cell.find_child("Icon", true, false)
		t.check(ghost.visible and not icon.visible and ghost.kind == expect[slot], "an empty %s slot shows a %s ghost" % [slot, expect[slot]])
		t.check(ghost.modulate.a < 0.5, "and it reads as not worn")
		t.check(cell.get_global_rect().encloses(ghost.get_global_rect()), "the %s ghost sits inside its slot" % slot)
	var weapon: Control = hud._gear_box.get_node("Weapon")
	var caption: Label = weapon.find_child("Caption", true, false)
	var empty_at := caption.get_global_rect().position.y
	hud.set_equipment({"weapon": "tidebrand"})
	await _frames()
	t.check(not (weapon.find_child("Ghost", true, false) as Control).visible and (weapon.find_child("Icon", true, false) as Control).visible, "wearing a piece swaps the ghost for its icon")
	t.check(absf(caption.get_global_rect().position.y - empty_at) < 0.5, "the caption does not jump on equip")
	hud.set_equipment({})
	t.check((weapon.find_child("Ghost", true, false) as Control).visible, "removing it brings the ghost back")
	hud.free()
	t.root.size = Vector2i(1600, 900)


func _push_key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		t.root.push_input(e)
	await t.process_frame


func _in_view(scroll: ScrollContainer, c: Control) -> bool:
	return scroll.get_global_rect().grow(0.5).encloses(c.get_global_rect())


## DEV-040 adds an eleventh story (Story.md). Twelve here leave headroom.
## Keyboard focus must never walk out of sight in any long HUD list.
func test_keyboard_focus_stays_in_view_in_long_lists() -> void:
	for res: Vector2i in [Vector2i(1024, 576), Vector2i(3440, 1440)]:
		t.root.size = res
		var hud := Hud.new()
		t.root.add_child(hud)
		await _frames()
		var quests := _quests(12)
		quests[11] = {"id": "millrace", "title": "A Knock in the Millrace", "status": "active", "description": "", "requires": "colours", "rewards": {"fishing": 25, "defence": 35, "attack": 20},
			"objectives": [{"label": "Follow the thread", "current": 1, "required": 1}, {"label": "Find the den", "current": 0, "required": 1}, {"label": "Defeat the racehob", "current": 0, "required": 1}]}
		hud.set_quests(quests, [{"id": "fishing", "name": "Fishing"}, {"id": "defence", "name": "Defence"}, {"id": "attack", "name": "Attack"}])
		# Journal: Down from the first story reaches the twelfth and keeps it in view.
		hud.journal.select("q0")
		hud.toggle_journal()
		await _frames(4)
		var list: ScrollContainer = hud.journal.find_child("ListScroll", true, false)
		(hud.journal.find_child("Quest_q0", true, false) as Control).grab_focus()
		for i in 11:
			await _push_key(KEY_DOWN)
		await _frames(2)
		var last: Control = hud.journal.find_child("Quest_millrace", true, false)
		t.check(last.has_focus(), "Down walks to the twelfth story at %s (%s)" % [res, hud.get_viewport().gui_get_focus_owner()])
		t.check(_in_view(list, last), "and the focused row is in view at %s" % res)
		hud.journal.select("millrace")
		await _frames(2)
		t.eq(hud.journal.find_children("Objective*", "VBoxContainer", true, false).size(), 3, "three ordered objectives show")
		hud.toggle_journal()
		await _frames(2)
		# Quests page summary.
		hud.side_panel.select("quests")
		await _frames(2)
		var qscroll: ScrollContainer = hud.find_child("QuestScroll", true, false)
		var row: Control = hud.find_child("Row_millrace", true, false)
		row.grab_focus()
		await _frames(2)
		t.check(_in_view(qscroll, row), "the last summary row scrolls into view with focus at %s" % res)
		hud.get_viewport().gui_release_focus()
		# Bag with every known item.
		var bag := {}
		for k: String in Hud.ITEM_NAMES:
			bag[k] = 3
		hud.set_counts(bag, {})
		hud.side_panel.select("bag")
		await _frames(2)
		var bag_scroll: ScrollContainer = hud.find_child("SatchelScroll", true, false)
		var items: Array = hud._items_box.get_children().filter(func(c: Control) -> bool: return c.focus_mode == Control.FOCUS_ALL)
		var last_item: Control = items[-1]
		last_item.grab_focus()
		await _frames(2)
		t.check(_in_view(bag_scroll, last_item), "the last of %d reachable bag items scrolls into view with focus at %s" % [items.size(), res])
		hud.get_viewport().gui_release_focus()
		# Friend list.
		var names: Array = []
		for i in 14:
			names.append("Friend%d" % i)
		hud.chat.show_tab("friends")
		hud.set_friends(names, [])
		await _frames(2)
		var fscroll: ScrollContainer = hud.chat.find_child("FriendScroll", true, false)
		var rm: Control = hud.chat._friend_list.get_child(13).get_node("Remove")
		rm.grab_focus()
		await _frames(2)
		t.check(_in_view(fscroll, rm), "the last friend's Remove scrolls into view at %s" % res)
		hud.get_viewport().gui_release_focus()
		# A crowded strongbox.
		var vault := {}
		for k: String in Hud.ITEM_NAMES:
			vault[k] = 2
		hud.bank.open({"x": 6, "y": 5, "items": vault, "revision": 1}, {"wood": 1}, true)
		await _frames(3)
		var bscroll: ScrollContainer = hud.bank.find_child("BankScroll", true, false)
		var cells: Array = (bscroll.get_child(0) as Control).get_children()
		(cells[-1] as Control).grab_focus()
		await _frames(2)
		t.check(_in_view(bscroll, cells[-1]), "the last strongbox stack scrolls into view at %s" % res)
		hud.free()
	t.root.size = Vector2i(1600, 900)


## The layer for world-anchored marks (Combat's splats) stays unscaled,
## full-screen, under every panel and transparent to the mouse.
func test_overlay_layer_for_world_marks() -> void:
	for res: Vector2i in [Vector2i(1024, 576), Vector2i(3440, 1440)]:
		t.root.size = res
		var hud := Hud.new()
		t.root.add_child(hud)
		await _frames()
		var layer := hud.overlay_layer()
		t.check(layer != null and layer.get_parent() == hud and not hud._root.is_ancestor_of(layer), "the overlay is its own layer beside the panels at %s" % res)
		t.check(layer.get_index() < hud._root.get_index(), "and draws beneath them")
		t.eq(layer.mouse_filter, Control.MOUSE_FILTER_IGNORE, "it never takes the pointer")
		t.check(layer.get_global_rect().size.is_equal_approx(hud._root.get_global_rect().size), "it covers the same screen at %s" % res)
		t.eq(layer.get_global_transform().get_scale(), Vector2.ONE, "and it is not scaled")
		hud.free()
	t.root.size = Vector2i(1600, 900)
