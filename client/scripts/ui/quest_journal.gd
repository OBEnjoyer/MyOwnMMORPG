class_name QuestJournal
extends PanelContainer
## Quest journal (J). Lists quests in server order with status, objectives,
## rewards and prerequisites. Buttons only express intent: Accept is offered
## when the server says "available"; Complete when "active" and every
## objective is met. A completed quest is shown as permanently done: there is
## no button, because each quest can be finished only once per character.

signal accept_requested(id: String)
signal complete_requested(id: String)

const STATUS_TEXT := {
	"locked": "\u25cb Locked",
	"available": "\u25c6 Available",
	"active": "\u25b6 In progress",
	"complete": "\u2713 Completed",
}
const STATUS_COLOR := {
	"locked": Color("9a8c76"),
	"available": Color("f2c14e"),
	"active": Color("8fd3ff"),
	"complete": Color("8ed081"),
}

var selected := ""
var _quests: Array = []
var _titles := {}
var _list: VBoxContainer
var _list_scroll: ScrollContainer
var _shown := ""   # the quest whose row was last revealed in the list
var _detail: VBoxContainer
var _pending := {}   # quest id -> status when the intent was sent
var _last_signature := -1
var render_count := 0


func _init() -> void:
	name = "Journal"
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(660, 440)
	visible = false


func _ready() -> void:
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	add_child(outer)
	var head := HBoxContainer.new()
	var title := Label.new()
	title.text = "Journal"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Hud.GOLD)
	head.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	var hint := Label.new()
	hint.text = "Progress counts after you accept. Each quest completes once.   J to close"
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Hud.INK_DIM)
	head.add_child(hint)
	var close := Button.new()
	close.name = "Close"
	close.text = " \u2715 "
	close.tooltip_text = "Close journal (J)"
	UiStyle.style_button(close)
	close.pressed.connect(func() -> void: visible = false)
	head.add_child(close)
	outer.add_child(head)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(body)
	var list_scroll := ScrollContainer.new()
	list_scroll.name = "ListScroll"
	list_scroll.follow_focus = true   # Up and Down keep the chosen story in view
	_list_scroll = list_scroll
	list_scroll.custom_minimum_size = Vector2(210, 370)
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(list_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	list_scroll.add_child(_list)
	body.add_child(VSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.name = "DetailScroll"
	scroll.follow_focus = true
	scroll.custom_minimum_size = Vector2(380, 370)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	_detail = VBoxContainer.new()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.add_theme_constant_override("separation", 8)
	scroll.add_child(_detail)
	_render()


func toggle() -> void:
	visible = not visible
	if visible:
		_reveal_selected.call_deferred()
		_focus_selected.call_deferred()


## Opening the journal puts keyboard focus on the shown story, so Up and Down
## walk the list and Enter or Space opens a story without the mouse. The HUD
## hands focus back when the journal closes.
func _focus_selected() -> void:
	if _list == null or not is_visible_in_tree():
		return
	var row := _list.get_node_or_null("Quest_" + selected) as Button
	if row != null:
		row.grab_focus()


func update_quests(quests: Array, skill_names: Dictionary) -> void:
	_quests = quests
	_titles.clear()
	for q: Dictionary in quests:
		_titles[q.id] = q.title
	for qid: String in _pending.keys():
		var q := _find(qid)
		if q.is_empty() or q.status != _pending[qid]:
			_pending.erase(qid)
	# A just-completed quest stays shown (with its reward) until the player
	# picks another; reset_selection() reopens on the active one.
	if selected == "" or _find(selected).is_empty():
		selected = _default_selection()
	set_meta("skill_names", skill_names)
	if is_inside_tree():
		_render()


## Rebuilding only when the visible data change keeps buttons stable while a
## press is held across server ticks and preserves the scroll position.
func _signature() -> int:
	return hash([_quests, selected, _pending.keys(), get_meta("skill_names", {})])


## Shows a quest as if the player had picked it (it stays shown).
func select(qid: String) -> void:
	selected = qid
	if is_inside_tree():
		_render()


## A fresh connection or character: show the active quest again and forget
## any pending answer from the previous session.
func reset_selection() -> void:
	selected = ""
	_shown = ""
	_pending.clear()
	_last_signature = -1
	if not _quests.is_empty():
		selected = _default_selection()


## Called when the server rejected an intent so the button becomes usable again.
func clear_pending() -> void:
	_pending.clear()
	if is_inside_tree():
		_render()


func objectives_met(q: Dictionary) -> bool:
	for o: Dictionary in q.objectives:
		if int(o.current) < int(o.required):
			return false
	return true


## The action the UI offers for a quest: "accept", "complete", "wait" or "".
func offered_action(q: Dictionary) -> String:
	match q.status:
		"available":
			return "accept"
		"active":
			return "complete" if objectives_met(q) else "wait"
	return ""


func _default_selection() -> String:
	for status in ["active", "available", "locked", "complete"]:
		for q: Dictionary in _quests:
			if q.status == status:
				return q.id
	return ""


func _find(qid: String) -> Dictionary:
	for q: Dictionary in _quests:
		if q.id == qid:
			return q
	return {}


func _render() -> void:
	if _list == null:
		return
	var sig := _signature()
	if sig == _last_signature:
		return
	_last_signature = sig
	render_count += 1
	for box: Node in [_list, _detail]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	if _quests.is_empty():
		var empty := Label.new()
		empty.text = "No quests yet."
		empty.add_theme_color_override("font_color", Hud.INK_DIM)
		_list.add_child(empty)
		return
	# Rows are rebuilt in place (the list keeps its scroll); only a newly
	# selected story's row is brought into view.
	var reveal: Button = null
	for q: Dictionary in _quests:
		var b := Button.new()
		b.name = "Quest_" + str(q.id)
		b.toggle_mode = true
		b.button_pressed = q.id == selected
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # long titles wrap inside the list
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.text = "%s\n%s" % [q.title, STATUS_TEXT.get(q.status, q.status)]
		b.focus_mode = Control.FOCUS_ALL
		_style_row(b, STATUS_COLOR.get(q.status, Hud.INK))
		var qid: String = q.id
		b.pressed.connect(func() -> void:
			selected = qid
			_render())
		_list.add_child(b)
		if q.id == selected and selected != _shown:
			reveal = b
	_shown = selected
	if reveal != null:
		_reveal.call_deferred(reveal)
	_render_detail(_find(selected))


## Scrolls a row into view once laid out (a later rebuild may have freed it).
func _reveal(row: Button) -> void:
	if is_instance_valid(row) and row.is_inside_tree():
		_list_scroll.ensure_control_visible(row)


## The selected story's row, scrolled into view when the journal opens.
func _reveal_selected() -> void:
	if _list != null:
		_reveal(_list.get_node_or_null("Quest_" + selected) as Button)


func _render_detail(q: Dictionary) -> void:
	if q.is_empty():
		return
	var skill_names: Dictionary = get_meta("skill_names", {})
	var title := Label.new()
	title.text = q.title
	title.add_theme_font_size_override("font_size", 20)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # a long story title wraps, never widening the journal
	title.custom_minimum_size.x = 340
	title.add_theme_color_override("font_color", Hud.INK)
	_detail.add_child(title)
	var status := Label.new()
	status.text = STATUS_TEXT.get(q.status, q.status)
	status.add_theme_color_override("font_color", STATUS_COLOR.get(q.status, Hud.INK))
	_detail.add_child(status)
	if q.description != "":
		var desc := Label.new()
		desc.text = q.description
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size.x = 340
		_detail.add_child(desc)
	if q.status == "locked" and q.requires != "":
		var req := Label.new()
		req.text = "Requires: %s" % _titles.get(q.requires, q.requires)
		req.add_theme_color_override("font_color", Color("e0a080"))
		_detail.add_child(req)
	if not q.objectives.is_empty():
		_detail.add_child(_heading("Objectives"))
		for o: Dictionary in q.objectives:
			var row := _objective_row(o, q.status == "active" or q.status == "complete")
			row.name = "Objective%d" % _detail.get_child_count()
			_detail.add_child(row)
	if not q.rewards.is_empty():
		_detail.add_child(_heading("Rewards"))
		var parts := PackedStringArray()
		for k: String in q.rewards:
			parts.append("+%d %s XP" % [q.rewards[k], skill_names.get(k, k.capitalize())])
		var r := Label.new()
		r.name = "Rewards"
		r.text = "\n".join(parts)   # one reward per line reads at a glance
		r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		r.custom_minimum_size.x = 320
		r.add_theme_color_override("font_color", Hud.GOLD)
		_detail.add_child(r)
	var action := offered_action(q)
	var waiting := _pending.has(q.id)
	match action:
		"accept":
			_detail.add_child(_action_button("Accept quest", not waiting, func() -> void:
				if _pending.has(q.id):
					return
				_pending[q.id] = q.status
				accept_requested.emit(q.id)
				_render()))
		"complete":
			_detail.add_child(_action_button("Complete quest", not waiting, func() -> void:
				if _pending.has(q.id):
					return
				_pending[q.id] = q.status
				complete_requested.emit(q.id)
				_render()))
		"wait":
			_detail.add_child(_action_button("Finish the objectives to complete", false, Callable()))
	if q.status == "complete":
		var lock := Label.new()
		lock.text = "\u2713 Completed. This quest cannot be repeated or claimed again."
		lock.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lock.add_theme_color_override("font_color", Color("8ed081"))
		_detail.add_child(lock)


## The current Accept/Complete/waiting button, or null when none is offered.
func action_button() -> Button:
	if _detail == null:
		return null
	for c in _detail.get_children():
		if c is Button and c.name == "ActionButton":
			return c
	return null


func _heading(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", Hud.GOLD)
	return l


func _action_button(text: String, enabled: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.name = "ActionButton"
	b.text = text
	b.disabled = not enabled
	b.custom_minimum_size = Vector2(220, 36)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	UiStyle.style_button(b)
	b.add_theme_font_size_override("font_size", 15)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


## One objective: a tick or bullet, its text, the count, and a thin bar so
## progress reads without doing the sum. Counts come from the server; a
## story not yet accepted is dimmed because progress counts after accepting.
func _objective_row(o: Dictionary, counting: bool) -> VBoxContainer:
	var req := int(o.get("required", 0))
	var need := maxi(req, 1)   # bar range only
	var have := mini(int(o.get("current", 0)), req)
	var done := have >= req
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var row := HBoxContainer.new()
	var l := Label.new()
	l.name = "Text"
	l.text = ("\u2713 " if done else "\u2022 ") + str(o.get("label", ""))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_color_override("font_color", Color("8ed081") if done else (Hud.INK if counting else Hud.INK_DIM))
	row.add_child(l)
	var count := Label.new()
	count.name = "Count"
	count.text = "%d / %d" % [have, req]
	count.add_theme_color_override("font_color", Color("8ed081") if done else Hud.INK)
	row.add_child(count)
	box.add_child(row)
	var bar := ProgressBar.new()
	bar.name = "Bar"
	bar.show_percentage = false
	bar.max_value = need
	bar.value = need if done else have
	bar.custom_minimum_size = Vector2(0, 5)
	var bg := UiStyle.box(Color(0.06, 0.045, 0.03, 0.9), UiStyle.EDGE.darkened(0.2), 3, 1, 0.0)
	var fill := UiStyle.box(Color("8ed081") if done else Hud.GOLD, Color(0, 0, 0, 0), 3, 0, 0.0)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	bar.modulate.a = 1.0 if counting else 0.5
	box.add_child(bar)
	return box


## A story row in the list: status colour, wood hover, brass selection and a
## light focus ring, matching the side panel tabs.
func _style_row(b: Button, col: Color) -> void:
	b.add_theme_stylebox_override("normal", UiStyle.box(Color(0, 0, 0, 0.18), Color(0, 0, 0, 0), 6, 0, 6.0))
	b.add_theme_stylebox_override("hover", UiStyle.box(UiStyle.WOOD_HOVER, UiStyle.EDGE, 6, 1, 6.0))
	var sel := UiStyle.box(UiStyle.WOOD_SELECTED, UiStyle.EDGE_BRIGHT, 6, 1, 6.0)
	sel.border_width_left = 3
	b.add_theme_stylebox_override("pressed", sel)
	b.add_theme_stylebox_override("hover_pressed", sel)
	b.add_theme_stylebox_override("focus", UiStyle.box(Color(0, 0, 0, 0), UiStyle.FOCUS, 6, 2, 6.0))
	b.add_theme_color_override("font_color", col)
	b.add_theme_color_override("font_hover_color", col.lightened(0.2))
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", col.lightened(0.15))
	b.add_theme_font_size_override("font_size", 14)
