extends PanelContainer
## Optional, replayable prompts that leave the world playable.
const PAGES := [
	["Find your feet", "Click the ground or the round map to walk. WASD and the arrow keys also move you. Turn the view with Q and E."],
	["Earn your first XP", "Click an alder or fishing spot. Stay until the progress bar fills. The satchel holds your loot. Raise the matching skill to gather faster."],
	["A village promise", "Press J to open your journal. Accept a quest, meet its requirements and return to the journal for a one-time reward."],
	["Meet the Glimmer moth", "Press M and choose the moth. Try Quick or Spark, then Ward when the warning appears. A victory grants XP for the techniques you used. Esc retreats."],
	["Make something", "Press B for the village workshop. Turn your materials into goods and help restore the ferry bell."],
	["Visit the trader", "Find Nella's trade cart in the village and click her. Sell spare loot for marks or buy a Reedglass staff; each offer shows its price and what you hold."],
	["Wear your gear", "Press G for gear patterns at the workbench. Each shows the skill level and materials it needs. Click a piece in your satchel to wear it; gear helps only in battle. Press H anytime to replay this guide."]
]
var _page := 0
var _heading := Label.new()
var _body := Label.new()
var next := Button.new()
var dismiss := Button.new()


func _ready() -> void:
	name = "Introduction"
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.x = 355
	add_child(stack)
	_heading.add_theme_font_size_override("font_size", 18)
	_heading.add_theme_color_override("font_color", Color("f5d495"))
	stack.add_child(_heading)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size.x = 355   # wrap at the panel width, not at zero before layout
	stack.add_child(_body)
	var actions := HBoxContainer.new()
	stack.add_child(actions)
	dismiss.text = "Skip guide"
	dismiss.focus_mode = FOCUS_NONE
	dismiss.pressed.connect(hide)
	actions.add_child(dismiss)
	next.focus_mode = FOCUS_NONE
	next.size_flags_horizontal = SIZE_EXPAND_FILL
	next.pressed.connect(_advance)
	actions.add_child(next)
	hide()


func replay() -> void:
	_page = -1
	_advance()


func _advance() -> void:
	_page += 1
	if _page >= PAGES.size():
		hide()
		return
	_heading.text = "%d / %d    %s" % [_page + 1, PAGES.size(), PAGES[_page][0]]
	_body.text = PAGES[_page][1]
	next.text = "Finish" if _page == PAGES.size() - 1 else "Next"
	show()
	size = Vector2.ZERO   # shrink to this page before centring
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 18)
