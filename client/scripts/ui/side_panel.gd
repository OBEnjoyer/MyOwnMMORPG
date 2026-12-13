class_name SidePanel
extends PanelContainer
## One compact, collapsible panel under the minimap. A row of icon tabs (Bag,
## Gear, Skills, Quests) shows one page at a time, so the view stays clear.
## Clicking the open tab again, or the chevron, folds the panel down to its
## tab row. F1 to F4 select a tab from the keyboard (wired by the HUD).
## Tabs can carry a small badge for activity on a hidden page.

signal tab_changed(id: String)
signal collapsed_changed(collapsed: bool)

const TAB_HEIGHT := 44.0
const ICON := 28.0

var current := ""
var collapsed := false
var _order: PackedStringArray = []
var _tabs := {}       # id -> Button
var _icons := {}      # id -> TabIcon
var _badges := {}     # id -> Label
var _pages := {}      # id -> Control
var _titles := {}     # id -> String
var _info := {}       # id -> String shown on the header's right
var _strip: HBoxContainer
var _body: VBoxContainer
var _title: Label
var _info_label: Label
var _collapse: Button
var _collapse_icon: TabIcon
## Holds the pages; the HUD sets its minimum height to fit the window.
var page_area: Control


func _init() -> void:
	name = "SidePanel"
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	if _strip == null:
		_build()


func _build() -> void:
	var v := VBoxContainer.new()
	v.name = "Layout"
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	_strip = HBoxContainer.new()
	_strip.name = "Tabs"
	_strip.add_theme_constant_override("separation", 4)
	v.add_child(_strip)
	_body = VBoxContainer.new()
	_body.name = "Body"
	_body.add_theme_constant_override("separation", 6)
	v.add_child(_body)
	var head := HBoxContainer.new()
	head.name = "Header"
	_title = Label.new()
	_title.name = "Title"
	_title.add_theme_font_size_override("font_size", 16)
	_title.add_theme_color_override("font_color", Hud.GOLD)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_info_label = Label.new()
	_info_label.name = "Info"
	_info_label.add_theme_font_size_override("font_size", 13)
	_info_label.add_theme_color_override("font_color", Hud.INK_DIM)
	head.add_child(_info_label)
	_body.add_child(head)
	page_area = VBoxContainer.new()
	page_area.name = "Pages"
	_body.add_child(page_area)
	_collapse = Button.new()
	_collapse.name = "Collapse"
	_collapse.focus_mode = Control.FOCUS_ALL
	_collapse.custom_minimum_size = Vector2(34, TAB_HEIGHT)
	_collapse.tooltip_text = "Hide panel"
	UiStyle.style_tab(_collapse)
	UiStyle.click_releases_focus(_collapse)
	_collapse_icon = TabIcon.new("chevron_up", 18)
	_collapse_icon.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_collapse.add_child(_collapse_icon)
	_collapse.pressed.connect(func() -> void: set_collapsed(not collapsed))


## Adds a tab and its page. The first page added is selected.
func add_page(id: String, title: String, icon_kind: String, shortcut: String, page: Control) -> Button:
	if _strip == null:
		_build()
	var b := Button.new()
	b.name = id.capitalize() + "Tab"
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, TAB_HEIGHT)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.tooltip_text = "%s (%s)" % [title, shortcut] if shortcut != "" else title
	UiStyle.style_tab(b)
	UiStyle.click_releases_focus(b)
	var icon := TabIcon.new(icon_kind, ICON)
	icon.name = "Icon"
	icon.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	b.add_child(icon)
	var badge := Label.new()
	badge.name = "Badge"
	badge.visible = false
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", 11)
	badge.add_theme_color_override("font_color", Color("1a1209"))
	badge.add_theme_stylebox_override("normal", UiStyle.box(Hud.GOLD, Color("1a1209"), 8, 1, 1.0))
	badge.custom_minimum_size = Vector2(16, 16)
	badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	badge.position = Vector2(-18, 2)
	b.add_child(badge)
	b.pressed.connect(press.bind(id))
	# Name the tab on keyboard focus too (hover already has the tooltip).
	if "accessibility_name" in b:
		b.set("accessibility_name", title)
	b.focus_entered.connect(func() -> void: _info_label.text = "%s (%s), Enter opens" % [title, shortcut] if shortcut != "" else title)
	b.focus_exited.connect(func() -> void: _info_label.text = _info.get(current, ""))
	_strip.add_child(b)
	if _collapse.get_parent() == null:
		_strip.add_child(_collapse)
	else:
		_strip.move_child(_collapse, -1)
	page.visible = false
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page_area.add_child(page)
	_order.append(id)
	_tabs[id] = b
	_icons[id] = icon
	_badges[id] = badge
	_pages[id] = page
	_titles[id] = title
	if current == "":
		select(id)
	else:
		_sync()
	return b


## Shows a page (unfolding the panel if needed) and clears its badge.
func select(id: String) -> void:
	if not _pages.has(id):
		return
	var changed := id != current
	current = id
	set_badge(id, "")
	if collapsed:
		collapsed = false
		collapsed_changed.emit(false)
	_sync()
	if changed:
		tab_changed.emit(id)


## A tab click or its shortcut: the open tab folds the panel, any other tab
## opens its page.
func press(id: String) -> void:
	if id == current and not collapsed:
		set_collapsed(true)
	else:
		select(id)


func set_collapsed(on: bool) -> void:
	if on == collapsed:
		_sync()
		return
	collapsed = on
	_sync()
	collapsed_changed.emit(on)


## A small count or mark on a tab; "" hides it. The open page never shows one.
func set_badge(id: String, text: String) -> void:
	var badge: Label = _badges.get(id)
	if badge == null:
		return
	badge.text = text
	badge.visible = text != "" and (id != current or collapsed)


func badge_text(id: String) -> String:
	var badge: Label = _badges.get(id)
	return badge.text if badge != null and badge.visible else ""


## Right side of the header for one page (e.g. a total level).
func set_info(id: String, text: String) -> void:
	_info[id] = text
	if id == current:
		_info_label.text = text


func page(id: String) -> Control:
	return _pages.get(id)


func tab(id: String) -> Button:
	return _tabs.get(id)


func ids() -> PackedStringArray:
	return _order


func title_text() -> String:
	return _title.text


func _sync() -> void:
	for id: String in _order:
		var b: Button = _tabs[id]
		var on: bool = id == current and not collapsed
		b.set_pressed_no_signal(on)
		(_icons[id] as TabIcon).dim = not on
		(_pages[id] as Control).visible = id == current
	_body.visible = not collapsed
	_title.text = _titles.get(current, "")
	_info_label.text = _info.get(current, "")
	_collapse_icon.kind = "chevron_down" if collapsed else "chevron_up"
	_collapse.tooltip_text = "Show panel" if collapsed else "Hide panel"
	update_minimum_size()
