extends VBoxContainer
## Player orders. Keep buttons alive across network ticks so a press and release
## can span snapshots. All progression, inventory and timing come from the server.

signal order(kind: String, id: String)

const NAMES := {
	"wood": "alder log", "ore": "ore", "herbs": "mint", "fish": "silverfin",
	"inlay": "inlay", "board": "board", "flax": "flax", "cloth": "sailcloth",
	"rivets": "rivets", "plate": "crest", "skiff": "skiff", "stew": "stew",
	"chart": "chart", "bellwork": "bell fitting", "badge": "badge"
}

var opener := Button.new()
var panel := PanelContainer.new()
var encounter := Button.new()
var timing := ProgressBar.new()
var info := Label.new()
var equipment := Button.new()
var recipes := VBoxContainer.new()
var scroll := ScrollContainer.new()
var choices := {}
var _catalog: Array = []
var _state: WorldState


func _ready() -> void:
	name = "VillageActivities"
	position = Vector2(16, 146)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)
	add_child(opener)
	_style(opener, true)
	opener.pressed.connect(toggle)
	add_child(panel)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 7)
	panel.add_child(body)
	var title := _heading("Reed sprite")
	body.add_child(title)
	body.add_child(info)
	info.add_theme_font_size_override("font_size", 14)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.x = 310
	body.add_child(timing)
	timing.custom_minimum_size.y = 9
	timing.show_percentage = false
	body.add_child(encounter)
	_style(encounter, true)
	encounter.pressed.connect(_challenge)
	body.add_child(HSeparator.new())
	body.add_child(_heading("Village workshop"))
	body.add_child(equipment)
	_style(equipment)
	equipment.pressed.connect(_wear_badge)
	body.add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	recipes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(recipes)
	get_viewport().size_changed.connect(_resize)
	_resize()
	_set_open(false)
	hide()


func _resize() -> void:
	var h := get_viewport_rect().size.y
	scroll.custom_minimum_size = Vector2(334, clampf(h - 536.0, 80.0, 353.0))
	position.y = 146.0 if h > 620.0 else 12.0
	position.x = 16.0 if h > 620.0 else 210.0


func _heading(title: String) -> Label:
	var label := Label.new()
	label.text = title
	label.add_theme_color_override("font_color", Hud.GOLD)
	label.add_theme_font_size_override("font_size", 18)
	return label


func _style(button: Button, accent := false) -> void:
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size.y = 34
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", Hud.INK)
	button.add_theme_color_override("font_disabled_color", Color("c2b8a7"))
	var base := StyleBoxFlat.new()
	base.bg_color = Color("214e48") if accent else Color("463627")
	base.set_corner_radius_all(5)
	base.set_content_margin_all(6)
	base.content_margin_left = 10
	base.content_margin_right = 10
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var box := base.duplicate() as StyleBoxFlat
		if state == "hover":
			box.bg_color = base.bg_color.lightened(0.14)
		elif state == "pressed":
			box.bg_color = base.bg_color.darkened(0.14)
		elif state == "disabled":
			box.bg_color = Color("2a231d")
		button.add_theme_stylebox_override(state, box)


func _set_open(on: bool) -> void:
	panel.visible = on
	opener.text = "Close activities   [B]" if on else "Village activities   [B]"
	reset_size()


func toggle() -> void:
	if visible:
		_set_open(not panel.visible)


func close() -> void:
	_set_open(false)


func contains(p: Vector2) -> bool:
	return visible and (opener.get_global_rect().has_point(p) or
		(panel.visible and panel.get_global_rect().has_point(p)))


func refresh(state: WorldState) -> void:
	_state = state
	visible = state.has_state and (not state.workshop.is_empty() or not state.encounter.is_empty())
	if not visible:
		close()
		return
	_refresh_encounter(state.encounter)
	var wearing: bool = state.local_player().get("equipped", "") == "badge"
	var owned := int(state.inventory.get("badge", 0)) > 0
	equipment.visible = wearing or owned
	equipment.text = "Remove badge" if wearing else "Equip badge for faster gathering"
	var rows: Array = []
	if not state.workshop.is_empty():
		var w := state.workshop
		for id: String in ["badge", "inlay"]:
			rows.append({"id": id, "skill": "crafting", "xp": w.xp,
				"name": "Make a bellmaker's badge" if id == "badge" else "Shape a brass inlay",
				"tool": "", "inputs": {"wood": w.wood, "ore": w.ore}})
	rows.append_array(state.recipes)
	if rows != _catalog:
		_rebuild(rows)
	for row: Dictionary in _catalog:
		var button: Button = choices[row.id]
		var needs := PackedStringArray()
		var ready := true
		for item: String in row.inputs:
			var count := int(state.inventory.get(item, 0))
			var cost := int(row.inputs[item])
			needs.append("%s %d/%d" % [NAMES.get(item, item), count, cost])
			ready = ready and count >= cost
		if row.tool != "":
			var has_tool := int(state.inventory.get(row.tool, 0)) > 0
			needs.append(("using " if has_tool else "need ") + str(NAMES.get(row.tool, row.tool)))
			ready = ready and has_tool
		if row.id == "badge" and (owned or wearing):
			needs = PackedStringArray(["Equipped" if wearing else "In satchel"])
			ready = false
		button.text = "%s   +%d %s XP\n%s" % [row.name, row.xp, row.skill.capitalize(), "   ".join(needs)]
		button.disabled = not ready
		button.tooltip_text = "%s   |   %s" % [row.name, ", ".join(needs)]


func _rebuild(rows: Array) -> void:
	_catalog = rows.duplicate(true)
	for child in recipes.get_children():
		recipes.remove_child(child)
		child.queue_free()
	choices.clear()
	for row: Dictionary in rows:
		var button := Button.new()
		_style(button)
		button.add_theme_font_size_override("font_size", 14)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.pressed.connect(_craft.bind(row.id))
		recipes.add_child(button)
		choices[row.id] = button


func _craft(id: String) -> void:
	order.emit("craft", id)


func _wear_badge() -> void:
	var wearing: bool = _state.local_player().get("equipped") == "badge"
	order.emit("unequip" if wearing else "equip", "badge")


func _refresh_encounter(e: Dictionary) -> void:
	encounter.disabled = true
	timing.visible = false
	if e.is_empty():
		info.text = "Waiting for the river."
		encounter.text = "Unavailable"
		return
	match e.phase:
		"ready":
			info.text = "Travel to the river. Guard when the sprite glows."
			encounter.disabled = false
			encounter.text = "Challenge   +%d Harmony XP" % e.xp
		"rest":
			info.text = "The sprite is resting in the reeds."
			encounter.text = "Returns in %ds" % ceili(e.rest_ms / 1000.0)
		"duel":
			info.text = "%s   %d/%d      Sprite   %d/%d" % [e.opponent, e.player_hp, e.player_max_hp, e.hp, e.max_hp]
			timing.visible = true
			timing.max_value = maxi(1, e.pulse_steps)
			timing.value = e.pulse_steps - e.pulse_in
			if e.opponent != _state.you:
				encounter.text = "In a duel"
			elif e.guarding:
				encounter.text = "Guard raised"
			elif e.pulse_in <= e.guard_steps:
				encounter.text = "Guard now   [Space]"
				encounter.disabled = false
			else:
				encounter.text = "Watch for the glow"


func _challenge() -> void:
	if _state.encounter.get("phase") == "ready":
		order.emit("challenge", "reed")
	else:
		guard()


func guard() -> void:
	if visible and _state.encounter.get("phase") == "duel" and not encounter.disabled:
		order.emit("guard", "")
