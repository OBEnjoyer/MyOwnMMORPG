class_name EventCard
extends PanelContainer
## An optional world event offer from the server ({id, title, text, reward}).
## Taking part or dismissing only emits a request; declining never blocks
## anything. Escape dismisses the card while it is shown.

signal accepted(id: String)
signal dismissed(id: String)

const INK := Color("f6ead2")
const INK_DIM := Color("cbb994")
const GOLD := Color("e2b664")

var event_id := ""
var _title: Label
var _text: Label
var _reward: Label


func _init() -> void:
	name = "EventCard"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(380, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	head.add_child(Glyph.new("bell", 24))
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 19)
	_title.add_theme_color_override("font_color", GOLD)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	var close := Button.new()
	close.name = "Close"
	close.text = "\u00d7"
	close.tooltip_text = "Dismiss"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(dismiss)
	head.add_child(close)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_size_override("font_size", 15)
	_text.add_theme_color_override("font_color", INK)
	v.add_child(_text)
	_reward = Label.new()
	_reward.add_theme_font_size_override("font_size", 14)
	_reward.add_theme_color_override("font_color", INK_DIM)
	v.add_child(_reward)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	var no := Button.new()
	no.name = "Dismiss"
	no.text = "Not now"
	no.pressed.connect(dismiss)
	row.add_child(no)
	var yes := Button.new()
	yes.name = "Accept"
	yes.text = "Take part"
	yes.pressed.connect(accept)
	row.add_child(yes)


## Shows an offer; an empty dictionary or missing id hides the card.
func show_event(ev: Dictionary) -> void:
	event_id = str(ev.get("id", ""))
	if event_id == "":
		visible = false
		return
	_title.text = ChatPanel.clean(str(ev.get("title", "A village happening")))
	_text.text = ChatPanel.clean(str(ev.get("text", "")))
	var reward := ChatPanel.clean(str(ev.get("reward", "")))
	_reward.text = ("Reward: " + reward) if reward != "" else "Optional. You can ignore it freely."
	_reward.visible = true
	visible = true


func accept() -> void:
	if not visible:
		return
	visible = false
	accepted.emit(event_id)


func dismiss() -> void:
	if not visible:
		return
	visible = false
	dismissed.emit(event_id)


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_pressed() and (event as InputEventKey).keycode == KEY_ESCAPE:
		dismiss()
		get_viewport().set_input_as_handled()
