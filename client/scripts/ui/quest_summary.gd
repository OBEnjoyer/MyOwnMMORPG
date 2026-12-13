class_name QuestSummary
extends VBoxContainer
## The Quests tab: one compact row per quest in server order, a status mark
## and the title. A quest whose objectives are all met is marked ready to
## hand in. Clicking a row opens it in the full journal (J), where Accept and
## Complete stay, so there is one place to act on a quest.

signal quest_chosen(id: String)

const MARKS := {"locked": "\u25cb", "available": "\u25c6", "active": "\u25b6", "complete": "\u2713"}

var _signature := -1
var ready_count := 0
var available_count := 0
var done_count := 0


func _init() -> void:
	name = "QuestList"
	add_theme_constant_override("separation", 2)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


## Rebuilds the rows only when the quests change. `ready` holds the ids of
## active quests whose objectives are all met.
func update_quests(quests: Array, ready_ids: Array) -> void:
	var sig := hash([quests, ready_ids])
	ready_count = ready_ids.size()
	available_count = 0
	done_count = 0
	for q: Dictionary in quests:
		if q.get("status") == "available":
			available_count += 1
		elif q.get("status") == "complete":
			done_count += 1
	if sig == _signature:
		return
	_signature = sig
	for c in get_children():
		remove_child(c)
		c.queue_free()
	if quests.is_empty():
		var none := Label.new()
		none.name = "Empty"
		none.text = "No stories yet. Talk to villagers."
		none.add_theme_font_size_override("font_size", 14)
		none.add_theme_color_override("font_color", Hud.INK_DIM)
		add_child(none)
		return
	for q: Dictionary in quests:
		add_child(_row(q, ready_ids.has(q.get("id"))))


func _row(q: Dictionary, is_ready: bool) -> Button:
	var status := str(q.get("status", "locked"))
	var b := Button.new()
	b.name = "Row_" + str(q.get("id", ""))
	b.flat = true
	b.focus_mode = Control.FOCUS_ALL
	UiStyle.click_releases_focus(b)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.custom_minimum_size = Vector2(0, 28)
	var mark := "\u2605" if is_ready else str(MARKS.get(status, "\u00b7"))
	b.text = "%s  %s" % [mark, q.get("title", q.get("id", ""))]
	var col: Color = Color("ffe08a") if is_ready else QuestJournal.STATUS_COLOR.get(status, Hud.INK)
	b.add_theme_color_override("font_color", col)
	b.add_theme_color_override("font_hover_color", col.lightened(0.25))
	b.add_theme_color_override("font_focus_color", col.lightened(0.2))
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_stylebox_override("hover", UiStyle.box(UiStyle.WOOD_HOVER, UiStyle.EDGE, 5, 1, 4.0))
	b.add_theme_stylebox_override("focus", UiStyle.box(Color(0, 0, 0, 0), UiStyle.FOCUS, 5, 1, 4.0))
	b.add_theme_stylebox_override("normal", UiStyle.box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 5, 0, 4.0))
	b.add_theme_stylebox_override("pressed", UiStyle.box(UiStyle.WOOD_SELECTED, UiStyle.EDGE_BRIGHT, 5, 1, 4.0))
	var state_text := "Ready to complete" if is_ready else str(QuestJournal.STATUS_TEXT.get(status, status)).substr(2)
	b.tooltip_text = "%s\n%s\nClick to open in the journal" % [q.get("title", ""), state_text]
	var qid := str(q.get("id", ""))
	b.pressed.connect(func() -> void: quest_chosen.emit(qid))
	return b


func summary_text() -> String:
	return "%d done" % done_count if get_child_count() > 0 else ""
