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
