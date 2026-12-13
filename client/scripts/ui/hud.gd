class_name Hud
extends CanvasLayer
## Bellwater HUD: identity and connection card, minimap, satchel and skills,
## current action, event log, cursor tooltip and connection banner.

signal minimap_clicked(tile: Vector2i)
signal accept_requested(id: String)
signal complete_requested(id: String)
signal run_toggled(on: bool)
signal chat_sent(channel: String, text: String)
signal friend_add_requested(friend_name: String)
signal friend_remove_requested(friend_name: String)
signal event_accepted(id: String)
signal event_dismissed(id: String)
signal quality_requested(level: String)
signal equip_requested(id: String)
signal unequip_requested(id: String)
signal trade_requested(kind: String, id: String)
signal gear_craft_requested(id: String)
signal sound_toggled(on: bool)
signal bank_transfer_requested(kind: String, id: String, count: int, revision: int)
signal bank_deposit_all_requested(revision: int)
signal exchange_join_requested(token: String)
signal exchange_cancel_requested(token: String)
signal exchange_offer_requested(token: String, revision: int, id: String, count: int)
signal exchange_confirm_requested(token: String, revision: int)
signal dye_buy_requested(id: String)
signal dye_wear_requested(id: String)

const INK := Color("f6ead2")
const INK_DIM := Color("cbb994")
const GOLD := Color("e2b664")
const PANEL := Color(0.13, 0.1, 0.075, 0.86)
const ITEM_NAMES := {"wood": "Alder logs", "ore": "Russet ore", "fish": "Silverfin trout", "herbs": "Meadow herbs", "inlay": "Brass inlay", "badge": "Bellmaker badge", "willow": "Willow logs", "tin": "Tin ore", "perch": "River perch", "sage": "Wild sage", "dust": "Glimmer dust", "marks": "Marks", "reed_staff": "Reedglass staff", "rain_staff": "Rainchord staff",
	"rowan": "Rowan logs", "sunstone": "Sunstone", "heather": "Ridge heather", "dace": "Pool dace",
	"yew": "Bog yew", "shale": "Blue shale", "eel": "Lantern eel", "myrtle": "Bog myrtle",
	"peat": "Mire peat", "heartwood": "Bog heartwood", "moon_glass": "Moon glass", "veil_scale": "Veil scale", "night_pearl": "Night pearl", "chitin": "Bellglass chitin", "star_opal": "Star opal",
	"tidebrand": "Tidebrand", "reed_coat": "Reed coat", "toll_amulet": "Toll amulet", "fen_boots": "Fen boots", "kiln_gloves": "Kiln gloves", "wake_cape": "Wake cape", "chime_mantle": "Chime mantle",
	"dusk_circlet": "Dusk circlet", "bracken_guard": "Bracken guard", "plate": "Ferry crest plate", "rivets": "Copper rivets", "board": "Alder board", "cloth": "Sailcloth", "stew": "Silverfin stew", "bellwork": "Restored bell fitting", "chime": "Reed chime"}
const ITEM_GLYPHS := {"wood": "wood", "ore": "ore", "fish": "fish", "herbs": "herb", "inlay": "bell", "badge": "bell", "willow": "wood", "tin": "ore", "perch": "fish", "sage": "herb", "dust": "dust", "marks": "coin", "reed_staff": "magic", "rain_staff": "rainstaff",
	"rowan": "wood", "sunstone": "ore", "heather": "herb", "dace": "fish",
	"yew": "wood", "shale": "ore", "eel": "fish", "myrtle": "herb",
	"peat": "herb", "heartwood": "wood", "moon_glass": "dust", "veil_scale": "scale", "night_pearl": "pearl", "chitin": "scale", "star_opal": "pearl",
	"tidebrand": "blade", "reed_coat": "coat", "toll_amulet": "amulet", "fen_boots": "boots", "kiln_gloves": "gloves", "wake_cape": "cape", "chime_mantle": "mantle",
	"dusk_circlet": "circlet", "bracken_guard": "shield"}
## Placeholder icon for an empty slot or an unknown piece, by server slot.
const SLOT_GLYPHS := {"hand": "blade", "body": "coat", "amulet": "amulet", "boots": "boots", "gloves": "gloves", "cape": "cape", "trinket": "bell", "head": "circlet", "shield": "shield"}
const SKILL_GLYPHS := {"woodcutting": "axe", "mining": "pick", "fishing": "fish", "foraging": "herb"}
const TICK_SECONDS := 0.25
const COLUMN_WIDTH := 300.0
const SLOT := 62.0
const PACK_COLUMNS := 4
const PACK_ROWS := 3
const GEAR_SLOTS := ["head", "cape", "amulet", "weapon", "body", "shield", "gloves", "boots", "trinket"]
## Higher tiers reuse a base icon with a distinct tint until HD icons land.
const TIER_TINTS := {"willow": Color(0.86, 1.0, 0.78), "tin": Color(0.82, 0.9, 1.05), "perch": Color(1.05, 0.95, 0.8), "sage": Color(0.85, 0.95, 1.0),
	"rowan": Color(1.08, 0.82, 0.76), "sunstone": Color(1.12, 0.96, 0.62), "heather": Color(1.02, 0.8, 1.08), "dace": Color(0.8, 0.95, 1.1),
	"yew": Color(0.98, 0.72, 0.66), "shale": Color(0.78, 0.88, 1.15), "eel": Color(0.82, 1.08, 1.02), "myrtle": Color(1.06, 0.98, 0.72),
	"peat": Color(0.7, 0.6, 0.45), "heartwood": Color(0.78, 0.6, 0.5), "moon_glass": Color(0.85, 0.9, 1.15),
	"chitin": Color(0.88, 0.98, 1.12), "star_opal": Color(1.12, 1.0, 1.18)}
const BASE_ITEMS := ["wood", "ore"]
## Items the player can wear, by HUD gear slot. Clicking one asks to equip it.
const EQUIPPABLE := {"reed_staff": "weapon", "rain_staff": "weapon", "badge": "trinket", "tidebrand": "weapon", "reed_coat": "body",
	"toll_amulet": "amulet", "fen_boots": "boots", "kiln_gloves": "gloves", "wake_cape": "cape", "chime_mantle": "cape",
	"dusk_circlet": "head", "bracken_guard": "shield"}
## Server gear slot -> HUD slot (the HUD calls the hand slot "weapon").
const SERVER_SLOTS := {"hand": "weapon"}
const SKILL_NAMES := {"woodcutting": "Woodcutting", "mining": "Mining", "crafting": "Crafting", "harmony": "Harmony", "fishing": "Fishing", "foraging": "Foraging"}

var minimap: Minimap
var _root: Control
var _name_label: Label
var _status_glyph: Glyph
var _status_label: Label
var _banner: PanelContainer
var _banner_label: Label
var _counts := {}      # key -> Label (items and skills)
var _action_glyph: Glyph
var _action_label: Label
var _log: VBoxContainer
var _tooltip: PanelContainer
var _tooltip_label: Label
var _heading_font: SystemFont
var _body_font: SystemFont
var _peers_label: Label
var skills_panel: SkillsPanel
var journal: QuestJournal
var _items_box: GridContainer
var _item_keys: PackedStringArray = []
var _satchel_scroll: ScrollContainer
var _gather_row: HBoxContainer
var _gather_glyph: Glyph
var _gather_bar: ProgressBar
var _gather_label: Label
var _gather := {}
var _gather_age := 0.0
var _skill_titles := SKILL_NAMES.duplicate()
var _pack_tabs := {}
var _run_button: Button
var _run_glyph: Glyph
var _sky_glyph: Glyph
var _clock_label: Label
var _empty_label: Label
var _gear_box: GridContainer
var _craft_gear_button: Button
var _worn_slots := {}
var _skills_scroll: ScrollContainer
var _total_label: Label
var chat: ChatPanel
var _quality_button: Button
var _sound_button: Button
var _quality := Quality.DEFAULT
var event_card: EventCard
var trader: TraderPanel
var bank: BankPanel
var exchange: ExchangePanel
var clothier: ClothierPanel
var gear_panel: GearPanel
var _gear_effects := SHOP_EFFECTS.duplicate()   # item id -> battle effect text from state.gear_recipes
## Effects of gear bought from a trader rather than crafted (no recipe row
## carries them). DEV-034 adds the Rainchord staff.
const SHOP_EFFECTS := {"reed_staff": "Spark deals 2 more damage.", "rain_staff": "Spark +1, +1, +6. Repeats."}


func _ready() -> void:
	layer = 10
	_heading_font = SystemFont.new()
	_heading_font.font_names = PackedStringArray(["Georgia", "Palatino Linotype", "Book Antiqua", "Cambria", "serif"])
	_heading_font.font_weight = 700
	_body_font = SystemFont.new()
	_body_font.font_names = PackedStringArray(["Segoe UI", "Trebuchet MS", "Verdana", "sans-serif"])
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = _make_theme()
	add_child(_root)
	_build_identity()
	_build_minimap()
	_build_satchel()
	_build_action_bar()
	_build_log()
	_build_social()
	_build_banner()
	_build_journal()
	_build_tooltip()
	_place.call_deferred()
	get_viewport().size_changed.connect(_fit_satchel)


func _place() -> void:
	(_root.get_node("Identity") as Control).set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	var col: Control = _root.get_node("RightColumn")
	col.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	col.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	var bar: Control = _root.get_node("ActionBar")
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 16)
	chat.grow_vertical = Control.GROW_DIRECTION_BEGIN
	chat.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	_log.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_log.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 20)
	_place_log()
	event_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	event_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 70)
	trader.grow_horizontal = Control.GROW_DIRECTION_BOTH
	trader.grow_vertical = Control.GROW_DIRECTION_BOTH
	trader.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	bank.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bank.grow_vertical = Control.GROW_DIRECTION_BOTH
	bank.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	exchange.grow_horizontal = Control.GROW_DIRECTION_BOTH
	exchange.grow_vertical = Control.GROW_DIRECTION_BOTH
	exchange.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	clothier.grow_horizontal = Control.GROW_DIRECTION_BOTH
	clothier.grow_vertical = Control.GROW_DIRECTION_BOTH
	clothier.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	gear_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	gear_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	gear_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 18)
	journal.grow_horizontal = Control.GROW_DIRECTION_BOTH
	journal.grow_vertical = Control.GROW_DIRECTION_BOTH
	journal.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


# --- Public API ----------------------------------------------------------------

func set_player_name(n: String) -> void:
	_name_label.text = n


func set_connection(kind: String, text: String) -> void:
	_status_glyph.kind = kind
	_status_label.text = text


func show_banner(text: String) -> void:
	_banner_label.text = text
	_banner.visible = text != ""


func set_counts(inventory: Dictionary, xp: Dictionary, skills: Array = []) -> void:
	var keys := PackedStringArray()
	for k: String in BASE_ITEMS:
		keys.append(k)
	for k: String in inventory:
		if not keys.has(k) and int(inventory[k]) > 0:
			keys.append(k)
	if keys != _item_keys:
		for k in _item_keys:
			_counts.erase(k)   # rows below are rebuilt; never pulse a freed label
		_item_keys = keys
		for c in _items_box.get_children():
			_items_box.remove_child(c)
			c.queue_free()
		for k in keys:
			_items_box.add_child(_count_row(k, ITEM_GLYPHS.get(k, "ore"), ITEM_NAMES.get(k, k.capitalize()), "0"))
	for k in keys:
		_set_count(k, str(int(inventory.get(k, 0))))
	_empty_label.visible = _satchel_scroll.visible and keys.is_empty()
	var rows := clampi(ceili(float(keys.size()) / PACK_COLUMNS), 1, PACK_ROWS)
	var pack_h := SLOT * rows + 6.0 * (rows - 1)
	if not is_equal_approx(_satchel_scroll.custom_minimum_size.y, pack_h):
		_satchel_scroll.custom_minimum_size.y = pack_h
		_fit_satchel.call_deferred()
	var total := 0
	for s: Dictionary in skills:
		_skill_titles[s.id] = s.name
		total += int(s.level)
	_total_label.text = "Total level %d" % total if total > 0 else ""
	skills_panel.update_skills(skills, xp)


func set_quests(quests: Array, skills: Array) -> void:
	var names := SKILL_NAMES.duplicate()
	for s: Dictionary in skills:
		names[s.id] = s.name
	journal.update_quests(quests, names)


func toggle_journal() -> void:
	journal.toggle()


func set_peers(count: int) -> void:
	_peers_label.text = "%d villager%s here" % [count, "" if count == 1 else "s"]


func set_action(glyph: String, text: String) -> void:
	_action_glyph.kind = glyph
	_action_label.text = text


## Shows the local player's current timed activity, or hides it for {}.
## gather = {id, skill, elapsed, steps}; steps are personal 250 ms ticks set by
## the server from the matching skill level. The bar eases between ticks.
func set_gather_progress(gather: Dictionary) -> void:
	var steps := int(gather.get("steps", 0))
	if gather.is_empty() or steps <= 0:
		_gather = {}
		_gather_row.visible = false
		return
	var same: bool = not _gather.is_empty() and _gather.get("id") == gather.get("id") and int(_gather.get("elapsed", -1)) == int(gather.get("elapsed", 0))
	if not same:
		_gather_age = 0.0
	_gather = gather.duplicate()
	var skill := str(gather.get("skill", ""))
	_gather_glyph.kind = SkillsPanel.glyph_for(skill)
	_gather_bar.max_value = steps
	_gather_row.visible = true
	_refresh_gather()


func gather_progress() -> float:
	if _gather.is_empty():
		return 0.0
	return clampf(_gather_bar.value / maxf(_gather_bar.max_value, 1.0), 0.0, 1.0)


func _process(delta: float) -> void:
	if not _gather.is_empty():
		_gather_age += delta
		_refresh_gather()


func _refresh_gather() -> void:
	var steps := int(_gather.steps)
	var elapsed := int(_gather.get("elapsed", 0))
	var shown := minf(float(elapsed) + minf(_gather_age / TICK_SECONDS, 1.0), float(steps))
	_gather_bar.value = shown
	var remaining := maxf(float(steps) - shown, 0.0) * TICK_SECONDS
	_gather_label.text = "%s   %.1fs" % [_skill_titles.get(str(_gather.get("skill", "")), str(_gather.get("skill", "")).capitalize()), remaining]


func log_event(text: String, tone: String = "info") -> void:
	var l := Label.new()
	l.text = ("! " if tone == "warn" else "\u2022 ") + text
	l.add_theme_color_override("font_color", Color("ffb4a0") if tone == "warn" else (GOLD if tone == "gain" else INK))
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 4)
	_log.add_child(l)
	while _log.get_child_count() > 6:
		_log.get_child(0).free()
	var tw := l.create_tween()
	tw.tween_interval(7.0)
	tw.tween_property(l, "modulate:a", 0.0, 1.5)
	tw.tween_callback(l.queue_free)


func show_tooltip(text: String, screen_pos: Vector2) -> void:
	_tooltip_label.text = text
	_tooltip.visible = true
	_tooltip.reset_size()
	var vp := _root.get_viewport_rect().size
	var p := screen_pos + Vector2(18, 14)
	p.x = minf(p.x, vp.x - _tooltip.size.x - 8)
	p.y = minf(p.y, vp.y - _tooltip.size.y - 8)
	_tooltip.position = p


func hide_tooltip() -> void:
	_tooltip.visible = false


func pulse_count(key: String) -> void:
	var l: Label = _counts.get(key)
	if l == null:
		return
	l.pivot_offset = l.size * 0.5
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector2(1.35, 1.35), 0.12)
	tw.tween_property(l, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)


func is_over_ui(screen_pos: Vector2) -> bool:
	for c: Control in [_root.get_node("Identity"), _root.get_node("RightColumn"), _root.get_node("ActionBar"), journal, chat, event_card, trader, gear_panel, bank, exchange, clothier]:
		if c.visible and c.get_global_rect().has_point(screen_pos):
			return true
	return false


# --- Layout --------------------------------------------------------------------

func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = _body_font
	t.default_font_size = 16
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL
	sb.border_color = Color("b48a4a")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 3)
	sb.set_content_margin_all(12)
	t.set_stylebox("panel", "PanelContainer", sb)
	t.set_color("font_color", "Label", INK)
	return t


func _panel(node_name: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = node_name
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p


func _label(text: String, size: int, color: Color = INK, heading: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if heading:
		l.add_theme_font_override("font", _heading_font)
	return l


func _build_identity() -> void:
	var p := _panel("Identity")
	_root.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	var title := HBoxContainer.new()
	title.add_child(Glyph.new("bell", 26))
	title.add_child(_label("Bellwater", 22, GOLD, true))
	v.add_child(title)
	_name_label = _label("\u2014", 18, INK, true)
	v.add_child(_name_label)
	var row := HBoxContainer.new()
	_status_glyph = Glyph.new("connecting", 18)
	_status_label = _label("Connecting\u2026", 14, INK_DIM)
	row.add_child(_status_glyph)
	row.add_child(_status_label)
	v.add_child(row)
	_peers_label = _label("", 13, INK_DIM)
	v.add_child(_peers_label)
	_quality_button = Button.new()
	_quality_button.name = "Quality"
	_quality_button.focus_mode = Control.FOCUS_NONE
	_quality_button.flat = true
	_quality_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_quality_button.add_theme_font_size_override("font_size", 13)
	_quality_button.add_theme_color_override("font_color", INK_DIM)
	_quality_button.tooltip_text = "Graphics quality (click to change)"
	_quality_button.pressed.connect(func() -> void: quality_requested.emit(Quality.next(_quality)))
	v.add_child(_quality_button)
	set_quality(Quality.DEFAULT)
	_sound_button = Button.new()
	_sound_button.name = "Sound"
	_sound_button.focus_mode = Control.FOCUS_NONE
	_sound_button.flat = true
	_sound_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_sound_button.add_theme_font_size_override("font_size", 13)
	_sound_button.add_theme_color_override("font_color", INK_DIM)
	_sound_button.tooltip_text = "Sound effects (click to switch)"
	_sound_button.toggle_mode = true
	_sound_button.toggled.connect(func(on: bool) -> void:
		_sound_button.text = "Sound: On" if on else "Sound: Off"
		sound_toggled.emit(on)
	)
	v.add_child(_sound_button)
	set_sound(true)


func _build_minimap() -> void:
	var col := VBoxContainer.new()
	col.name = "RightColumn"
	col.add_theme_constant_override("separation", 10)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(col)
	var p := _panel("Map")
	var sb: StyleBoxFlat = _root.theme.get_stylebox("panel", "PanelContainer").duplicate()
	sb.set_content_margin_all(8)
	p.add_theme_stylebox_override("panel", sb)
	var holder := Control.new()
	holder.name = "MapHolder"
	holder.custom_minimum_size = Vector2(COLUMN_WIDTH - 16.0, Minimap.DIAMETER)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(holder)
	minimap = Minimap.new()
	minimap.tile_clicked.connect(func(t: Vector2i) -> void: minimap_clicked.emit(t))
	minimap.position = Vector2((COLUMN_WIDTH - 16.0 - Minimap.DIAMETER) * 0.5 + 18.0, 0)
	minimap.size = Vector2(Minimap.DIAMETER, Minimap.DIAMETER)
	holder.add_child(minimap)
	var place := _label("Bellwater", 13, GOLD, true)
	place.name = "WorldName"
	place.position = Vector2(2, 0)
	holder.add_child(place)
	var region := _label("", 12, INK_DIM, true)
	region.name = "RegionName"
	region.position = Vector2(2, 17)
	holder.add_child(region)
	# server clock and weather, top right of the map
	var sky := VBoxContainer.new()
	sky.name = "SkyInfo"
	sky.alignment = BoxContainer.ALIGNMENT_BEGIN
	sky.add_theme_constant_override("separation", 0)
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky.position = Vector2(COLUMN_WIDTH - 16.0 - 50.0, 0)
	sky.custom_minimum_size = Vector2(50, 0)
	_sky_glyph = Glyph.new("sun", 30)
	_sky_glyph.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sky.add_child(_sky_glyph)
	_clock_label = _label("", 13, INK, true)
	_clock_label.name = "Clock"
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sky.add_child(_clock_label)
	sky.visible = false
	holder.add_child(sky)
	_run_button = Button.new()
	_run_button.name = "RunToggle"
	_run_button.toggle_mode = true
	_run_button.focus_mode = Control.FOCUS_ALL
	_run_button.tooltip_text = "Run (toggle)"
	_run_button.custom_minimum_size = Vector2(48, 48)
	_run_button.size = Vector2(48, 48)
	_run_button.position = Vector2(4, Minimap.DIAMETER - 52)
	for state_name: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var bs := StyleBoxFlat.new()
		var on := state_name in ["pressed", "hover_pressed"]
		bs.bg_color = Color(0.36, 0.27, 0.12, 0.96) if on else Color(0.12, 0.09, 0.06, 0.94)
		bs.border_color = Color("e2b664") if on or state_name == "focus" else Color("8a6a3a")
		bs.set_border_width_all(2)
		bs.set_corner_radius_all(24)
		if state_name == "focus":
			bs.bg_color = Color(0, 0, 0, 0)
		_run_button.add_theme_stylebox_override(state_name, bs)
	_run_glyph = Glyph.new("walk", 30)
	_run_glyph.position = Vector2(9, 9)
	_run_button.add_child(_run_glyph)
	_run_button.toggled.connect(func(on: bool) -> void:
		_run_glyph.kind = "run" if on else "walk"
		_run_button.tooltip_text = "Running (click to walk)" if on else "Walking (click to run)"
		run_toggled.emit(on)
	)
	holder.add_child(_run_button)
	col.add_child(p)


## Shows the server's world name, clock and weather beside the minimap from
## state.world {name, minute, weather}. An empty dictionary hides the clock.
func set_world(world: Dictionary) -> void:
	var sky: Control = _sky_glyph.get_parent()
	if world.is_empty() or not world.has("minute"):
		sky.visible = false
		return
	sky.visible = true
	var m := int(fposmod(float(world["minute"]), 1440.0))
	_clock_label.text = "%02d:%02d" % [m / 60, m % 60]
	var w := str(world.get("weather", "clear"))
	var is_night := m < 330 or m >= 1110
	var k := "moon" if is_night else "sun"
	if w in ["cloudy", "rain", "mist"]:
		k = w
	_sky_glyph.kind = k
	var names := {"clear": "Clear", "cloudy": "Cloudy", "rain": "Rain", "mist": "Mist"}
	sky.tooltip_text = "%s, %s" % [names.get(w, w.capitalize()), _clock_label.text]
	var place: Label = sky.get_parent().get_node("WorldName")
	place.text = str(world.get("name", "Bellwater"))


## DEV-023: the named area the player stands in, under the world name.
const REGION_NAMES := {"bellwater": "Village", "bracken": "Bracken Rise", "starwell": "The Starwell", "lowmere": "Lowmere", "hollow": "Bellglass Hollow", "larkcross": "Larkcross"}


func set_region(region: String) -> void:
	var label: Label = minimap.get_parent().get_node("RegionName")
	label.text = REGION_NAMES.get(region, "")


func region_name() -> String:
	return (minimap.get_parent().get_node("RegionName") as Label).text


func world_clock() -> String:
	return _clock_label.text if _sky_glyph.get_parent().visible else ""


## Reflects the sound effects setting without emitting sound_toggled.
func set_sound(on: bool) -> void:
	_sound_button.set_pressed_no_signal(on)
	_sound_button.text = "Sound: On" if on else "Sound: Off"


## Shows the active graphics preset.
func set_quality(level: String) -> void:
	_quality = level
	_quality_button.text = "Graphics: %s" % Quality.TITLES.get(level, level)


## Reflects the server's run state without emitting run_toggled.
func set_running(on: bool) -> void:
	_run_button.set_pressed_no_signal(on)
	_run_glyph.kind = "run" if on else "walk"
	_run_button.tooltip_text = "Running (click to walk)" if on else "Walking (click to run)"


func is_running() -> bool:
	return _run_button.button_pressed


## Names shown as friends (green) on the minimap.
func set_friends(names: Array, online_names: Array = []) -> void:
	minimap.set_friends(names)
	chat.set_friends(names, online_names)

## Right column below the map: a pack panel (Satchel and Gear tabs, each a
## bounded slot grid) and a separate skills panel with its own scroll, so
## neither can push the other off screen.
func _build_satchel() -> void:
	var col: VBoxContainer = _root.get_node("RightColumn")
	col.custom_minimum_size.x = COLUMN_WIDTH
	var p := _panel("Satchel")
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 4)
	_pack_tabs = {}
	for tab: String in ["Satchel", "Gear"]:
		var tb := Button.new()
		tb.name = tab + "Tab"
		tb.text = tab
		tb.toggle_mode = true
		tb.focus_mode = Control.FOCUS_ALL
		tb.add_theme_font_override("font", _heading_font)
		tb.add_theme_font_size_override("font_size", 15)
		tb.pressed.connect(_show_pack_tab.bind(tab))
		head.add_child(tb)
		_pack_tabs[tab] = tb
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	var jb := Button.new()
	jb.name = "JournalButton"
	jb.text = "Journal (J)"
	jb.tooltip_text = "Open the quest journal"
	jb.pressed.connect(toggle_journal)
	head.add_child(jb)
	v.add_child(head)
	_satchel_scroll = ScrollContainer.new()
	_satchel_scroll.name = "SatchelScroll"
	_satchel_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_satchel_scroll.custom_minimum_size = Vector2(0, SLOT)
	v.add_child(_satchel_scroll)
	_items_box = GridContainer.new()
	_items_box.name = "SatchelContent"
	_items_box.columns = PACK_COLUMNS
	_items_box.add_theme_constant_override("h_separation", 6)
	_items_box.add_theme_constant_override("v_separation", 6)
	_satchel_scroll.add_child(_items_box)
	_empty_label = _label("Empty. Gather to fill your satchel.", 14, INK_DIM)
	_empty_label.visible = false
	v.add_child(_empty_label)
	_gear_box = GridContainer.new()
	_gear_box.name = "GearContent"
	_gear_box.columns = 3
	_gear_box.add_theme_constant_override("h_separation", 6)
	_gear_box.add_theme_constant_override("v_separation", 6)
	_gear_box.visible = false
	v.add_child(_gear_box)
	for slot: String in GEAR_SLOTS:
		_gear_box.add_child(_gear_slot(slot))
	_craft_gear_button = Button.new()
	_craft_gear_button.name = "CraftGearButton"
	_craft_gear_button.text = "Gear crafting (G)"
	_craft_gear_button.tooltip_text = "Patterns, tiers and materials for wearable gear"
	_craft_gear_button.visible = false
	_craft_gear_button.pressed.connect(func() -> void: gear_panel.toggle())
	v.add_child(_craft_gear_button)
	col.add_child(p)

	var sp := _panel("Skills")
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 6)
	sp.add_child(sv)
	var sh := HBoxContainer.new()
	var sk := _label("Skills", 16, GOLD, true)
	sk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh.add_child(sk)
	_total_label = _label("", 13, INK_DIM)
	sh.add_child(_total_label)
	sv.add_child(sh)
	_skills_scroll = ScrollContainer.new()
	_skills_scroll.name = "SkillsScroll"
	_skills_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sv.add_child(_skills_scroll)
	skills_panel = SkillsPanel.new()
	skills_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skills_panel.minimum_size_changed.connect(_fit_satchel)
	_skills_scroll.add_child(skills_panel)
	col.add_child(sp)
	_show_pack_tab("Satchel")


func _show_pack_tab(tab: String) -> void:
	for k: String in _pack_tabs:
		(_pack_tabs[k] as Button).set_pressed_no_signal(k == tab)
	_satchel_scroll.visible = tab == "Satchel"
	_empty_label.visible = tab == "Satchel" and _item_keys.is_empty()
	_gear_box.visible = tab == "Gear"
	_craft_gear_button.visible = tab == "Gear"


## Equipped items by slot, e.g. {"trinket": "badge"}. Unknown slots are ignored.
func set_equipment(slots: Dictionary) -> void:
	_worn_slots = slots.duplicate()
	for slot: String in GEAR_SLOTS:
		var cell: Control = _gear_box.get_node_or_null(slot.capitalize())
		if cell == null:
			continue
		var item := str(slots.get(slot, ""))
		var icon: Glyph = cell.find_child("Icon", true, false)
		var caption: Label = cell.find_child("Caption", true, false)
		icon.visible = item != ""
		icon.kind = ITEM_GLYPHS.get(item, "bell")
		caption.text = ITEM_NAMES.get(item, slot.capitalize()) if item != "" else slot.capitalize()
		caption.add_theme_color_override("font_color", INK if item != "" else INK_DIM)
		var effect := str(_gear_effects.get(item, ""))
		var worn_text := "%s: %s%s\nClick to remove" % [slot.capitalize(), ITEM_NAMES.get(item, item), ("\n" + effect) if effect != "" else ""]
		cell.tooltip_text = worn_text if item != "" else "%s: empty" % slot.capitalize()
		cell.set_meta("item", item)
		cell.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if item != "" else Control.CURSOR_ARROW


func _slot_style(filled: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.22, 0.17, 0.12, 0.92) if filled else Color(0.12, 0.09, 0.07, 0.75)
	sb.border_color = Color("8c6a3c") if filled else Color("4d3b25")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(7)
	sb.set_content_margin_all(2)
	return sb


func _gear_slot(slot: String) -> PanelContainer:
	var cell := PanelContainer.new()
	cell.name = slot.capitalize()
	cell.custom_minimum_size = Vector2(92, 58)
	cell.mouse_filter = Control.MOUSE_FILTER_PASS
	cell.add_theme_stylebox_override("panel", _slot_style(false))
	cell.tooltip_text = "%s: empty" % slot.capitalize()
	cell.set_meta("item", "")
	cell.gui_input.connect(func(e: InputEvent) -> void:
		var worn := str(cell.get_meta("item", ""))
		if worn != "" and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			unequip_requested.emit(worn)
	)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(v)
	var icon := Glyph.new("bell", 26)
	icon.name = "Icon"
	icon.visible = false
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(icon)
	var cap := _label(slot.capitalize(), 12, INK_DIM)
	cap.name = "Caption"
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.clip_text = true
	v.add_child(cap)
	return cell


## One satchel slot: icon, count in the corner, item name as tooltip.
func _count_row(key: String, glyph: String, title: String, value: String) -> Control:
	var cell := PanelContainer.new()
	cell.name = "Item_" + key
	cell.custom_minimum_size = Vector2(SLOT, SLOT)
	cell.mouse_filter = Control.MOUSE_FILTER_PASS
	cell.tooltip_text = title
	if EQUIPPABLE.has(key):
		if _gear_effects.has(key):
			cell.tooltip_text += "\n" + str(_gear_effects[key])
		cell.tooltip_text += "\nClick to equip"
		cell.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		cell.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				equip_requested.emit(key)
		)
	cell.add_theme_stylebox_override("panel", _slot_style(true))
	var icon := Glyph.new(glyph, SLOT - 18.0)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.modulate = TIER_TINTS.get(key, Color.WHITE)
	cell.add_child(icon)
	var count := _label(value, 15, INK, true)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	count.size_flags_horizontal = Control.SIZE_FILL
	count.size_flags_vertical = Control.SIZE_FILL
	count.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	count.add_theme_constant_override("outline_size", 4)
	cell.add_child(count)
	_counts[key] = count
	return cell

func _set_count(key: String, text: String) -> void:
	if _counts.has(key):
		(_counts[key] as Label).text = text


func _build_action_bar() -> void:
	var p := _panel("ActionBar")
	_root.add_child(p)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(v)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_action_glyph = Glyph.new("bell", 24)
	_action_label = _label("Waiting for the village\u2026", 18, INK, true)
	row.add_child(_action_glyph)
	row.add_child(_action_label)
	v.add_child(row)
	_gather_row = HBoxContainer.new()
	_gather_row.name = "GatherProgress"
	_gather_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_gather_row.add_theme_constant_override("separation", 10)
	_gather_glyph = Glyph.new("axe", 22)
	_gather_row.add_child(_gather_glyph)
	_gather_bar = ProgressBar.new()
	_gather_bar.show_percentage = false
	_gather_bar.custom_minimum_size = Vector2(300, 12)
	_gather_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.06, 0.04, 0.9)
	bg.border_color = Color("7a5a33")
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(6)
	var fill := StyleBoxFlat.new()
	fill.bg_color = GOLD
	fill.set_corner_radius_all(6)
	_gather_bar.add_theme_stylebox_override("background", bg)
	_gather_bar.add_theme_stylebox_override("fill", fill)
	_gather_row.add_child(_gather_bar)
	_gather_label = _label("", 14, INK_DIM)
	_gather_label.custom_minimum_size.x = 150
	_gather_row.add_child(_gather_label)
	_gather_row.visible = false
	v.add_child(_gather_row)
	var hint := _label("Click: walk / gather   \u00b7   Right-drag or Q/E: rotate   \u00b7   Wheel: zoom   \u00b7   Esc: stop   \u00b7   Home: reset view", 13, INK_DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hint)


func _build_log() -> void:
	_log = VBoxContainer.new()
	_log.name = "Log"
	_log.alignment = BoxContainer.ALIGNMENT_END
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_log)


func _build_social() -> void:
	chat = ChatPanel.new()
	_root.add_child(chat)
	chat.message_sent.connect(func(ch: String, text: String) -> void: chat_sent.emit(ch, text))
	chat.friend_add_requested.connect(func(n: String) -> void: friend_add_requested.emit(n))
	chat.friend_remove_requested.connect(func(n: String) -> void: friend_remove_requested.emit(n))
	chat.collapsed_changed.connect(func(_on: bool) -> void: _place_log.call_deferred())
	chat.resized.connect(_place_log)
	event_card = EventCard.new()
	_root.add_child(event_card)
	event_card.accepted.connect(func(id: String) -> void: event_accepted.emit(id))
	event_card.dismissed.connect(func(id: String) -> void: event_dismissed.emit(id))
	trader = TraderPanel.new()
	_root.add_child(trader)
	trader.trade_requested.connect(func(kind: String, id: String) -> void: trade_requested.emit(kind, id))
	gear_panel = GearPanel.new()
	_root.add_child(gear_panel)
	gear_panel.craft_requested.connect(func(id: String) -> void: gear_craft_requested.emit(id))
	# The trader and the gear bench share the centre of the screen.
	gear_panel.visibility_changed.connect(func() -> void:
		if gear_panel.visible:
			trader.hide()
	)
	trader.visibility_changed.connect(func() -> void:
		if trader.visible:
			gear_panel.hide()
			bank.hide()
	)
	bank = BankPanel.new()
	_root.add_child(bank)
	bank.transfer_requested.connect(func(kind: String, id: String, count: int, revision: int) -> void: bank_transfer_requested.emit(kind, id, count, revision))
	bank.deposit_all_requested.connect(func(revision: int) -> void: bank_deposit_all_requested.emit(revision))
	# One centre panel at a time: the strongbox, the trader or the gear bench.
	bank.visibility_changed.connect(func() -> void:
		if bank.visible:
			trader.hide()
			gear_panel.hide()
	)
	gear_panel.visibility_changed.connect(func() -> void:
		if gear_panel.visible:
			bank.hide()
	)
	clothier = ClothierPanel.new()
	_root.add_child(clothier)
	clothier.buy_requested.connect(func(id: String) -> void: dye_buy_requested.emit(id))
	clothier.wear_requested.connect(func(id: String) -> void: dye_wear_requested.emit(id))
	# The dye book is another centre panel: one at a time.
	var centre: Array[Control] = [trader, gear_panel, bank, clothier]
	for panel: Control in centre:
		panel.visibility_changed.connect(func() -> void:
			if panel.visible:
				for other: Control in centre:
					if other != panel:
						other.hide()
		)
	exchange = ExchangePanel.new()
	_root.add_child(exchange)
	exchange.join_requested.connect(func(token: String) -> void: exchange_join_requested.emit(token))
	exchange.cancel_requested.connect(func(token: String) -> void: exchange_cancel_requested.emit(token))
	exchange.offer_requested.connect(func(token: String, revision: int, id: String, count: int) -> void: exchange_offer_requested.emit(token, revision, id, count))
	exchange.confirm_requested.connect(func(token: String, revision: int) -> void: exchange_confirm_requested.emit(token, revision))
	# An open exchange owns the centre of the screen until it ends.
	exchange.visibility_changed.connect(func() -> void:
		if exchange.visible:
			for other: Control in [trader, gear_panel, bank, clothier]:
				other.hide()
	)
	for other: Control in [trader, gear_panel, bank, clothier]:
		other.visibility_changed.connect(func() -> void:
			if other.visible and exchange.visible:
				other.hide.call_deferred()
		)


## Battle effects by item from state.gear_recipes and SHOP_EFFECTS, for slot
## and satchel tooltips.
func set_gear_catalog(recipes: Array) -> void:
	var effects := SHOP_EFFECTS.duplicate()
	for r: Dictionary in recipes:
		if str(r.get("effect", "")) != "":
			effects[r.id] = str(r.effect)
	if effects == _gear_effects:
		return
	_gear_effects = effects
	set_equipment(_worn_slots)
	for k in _item_keys:   # refresh satchel tooltips already built
		var cell: Control = _items_box.get_node_or_null("Item_" + k)
		if cell != null and EQUIPPABLE.has(k):
			cell.tooltip_text = str(ITEM_NAMES.get(k, k.capitalize())) + (("\n" + str(effects[k])) if effects.has(k) else "") + "\nClick to equip"


## HUD slot an item is worn in, or "" when it is not wearable.
static func wear_slot(item: String) -> String:
	return str(EQUIPPABLE.get(item, ""))


## Keeps the fading event log just above the chat panel.
func _place_log() -> void:
	if _log == null or chat == null:
		return
	chat.reset_size()
	_log.offset_bottom = -(16.0 + chat.get_combined_minimum_size().y + 8.0)
	_log.offset_top = _log.offset_bottom - _log.get_combined_minimum_size().y


## A chat line from the server: channel local|global, sender, text.
func add_chat(channel: String, from: String, text: String, own: bool = false) -> void:
	chat.add_message(channel, from, text, own)


## An optional event offer from the server; {} hides the card.
func show_event(ev: Dictionary) -> void:
	event_card.show_event(ev)


## True while the player types in chat or the friend field. Movement keys
## (WASD, arrows) and hotkeys should be ignored then.
func is_typing() -> bool:
	return chat.is_typing()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if (k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER) and not chat.is_typing():
		chat.focus_input()
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_ESCAPE and chat.is_typing():
		get_viewport().gui_release_focus()
		get_viewport().set_input_as_handled()

func _build_banner() -> void:
	_banner = _panel("Banner")
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb: StyleBoxFlat = _root.theme.get_stylebox("panel", "PanelContainer").duplicate()
	sb.bg_color = Color(0.32, 0.12, 0.08, 0.9)
	sb.border_color = Color("e08a5a")
	_banner.add_theme_stylebox_override("panel", sb)
	_banner_label = _label("", 16, INK)
	_banner.add_child(_banner_label)
	_banner.visible = false
	_root.add_child(_banner)


func _build_tooltip() -> void:
	_tooltip = _panel("Tooltip")
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip.top_level = true
	var sb: StyleBoxFlat = _root.theme.get_stylebox("panel", "PanelContainer").duplicate()
	sb.set_content_margin_all(7)
	sb.set_corner_radius_all(6)
	_tooltip.add_theme_stylebox_override("panel", sb)
	_tooltip_label = _label("", 14)
	_tooltip.add_child(_tooltip_label)
	_tooltip.visible = false
	_root.add_child(_tooltip)


func _build_journal() -> void:
	journal = QuestJournal.new()
	journal.accept_requested.connect(func(id: String) -> void: accept_requested.emit(id))
	journal.complete_requested.connect(func(id: String) -> void: complete_requested.emit(id))
	_root.add_child(journal)

## Keeps the satchel and skill list inside the window: the panel grows with its
## content until it would pass the bottom edge, then it scrolls.
func _fit_satchel() -> void:
	if _skills_scroll == null:
		return
	var view_h := _root.get_viewport_rect().size.y
	var map_panel: Control = _root.get_node("RightColumn/Map")
	var pack: Control = _root.get_node("RightColumn/Satchel")
	# margins, column gaps and the skills panel chrome (header + padding)
	var used := 16.0 + map_panel.get_combined_minimum_size().y + 10.0 + pack.get_combined_minimum_size().y + 10.0 + 64.0 + 16.0
	var want := skills_panel.get_combined_minimum_size().y
	_skills_scroll.custom_minimum_size = Vector2(0, clampf(want, 0.0, maxf(view_h - used, 120.0)))


## True when the skills list is taller than its bounded area.
func satchel_scrolls() -> bool:
	return skills_panel.get_combined_minimum_size().y > _skills_scroll.custom_minimum_size.y + 0.5