class_name Hud
extends CanvasLayer
## Bellwater HUD: a compact identity card, the round minimap with run and sky
## status, one collapsible side panel (Bag, Gear, Skills, Quests; F1 to F4),
## the current action, event log, cursor tooltip and connection banner.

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
## A modal HUD surface opened or closed (see modal_name()).
signal modal_changed(open: bool)

const INK := Color("f6ead2")
const INK_DIM := Color("cbb994")
const GOLD := Color("e2b664")
## Quiet surfaces are dark river green; warm brass marks what can be used
## and pale linen carries text (docs/design-bible.md, "A common visual language").
const PANEL := Color(0.065, 0.1, 0.09, 0.88)
const SLOT_EMPTY := Color(0.05, 0.08, 0.07, 0.78)
const SLOT_FILLED := Color(0.1, 0.14, 0.125, 0.94)
const ITEM_NAMES := {"wood": "Alder logs", "ore": "Russet ore", "fish": "Silverfin trout", "herbs": "Meadow herbs", "inlay": "Brass inlay", "badge": "Bellmaker badge", "willow": "Willow logs", "tin": "Tin ore", "perch": "River perch", "sage": "Wild sage", "dust": "Glimmer dust", "marks": "Marks", "reed_staff": "Reedglass staff", "rain_staff": "Rainchord staff",
	"rowan": "Rowan logs", "sunstone": "Sunstone", "heather": "Ridge heather", "dace": "Pool dace",
	"yew": "Bog yew", "shale": "Blue shale", "eel": "Lantern eel", "myrtle": "Bog myrtle",
	"peat": "Mire peat", "heartwood": "Bog heartwood", "moon_glass": "Moon glass", "veil_scale": "Veil scale", "night_pearl": "Night pearl", "chitin": "Bellglass chitin", "star_opal": "Star opal",
	"tidebrand": "Tidebrand", "reed_coat": "Reed coat", "toll_amulet": "Toll amulet", "fen_boots": "Fen boots", "kiln_gloves": "Kiln gloves", "wake_cape": "Wake cape", "chime_mantle": "Chime mantle",
	"dusk_circlet": "Dusk circlet", "bracken_guard": "Bracken guard", "moon_pendant": "Moon pendant", "briar_boots": "Briar boots", "pearl_gloves": "Pearl gloves", "star_cape": "Starfall cape", "plate": "Ferry crest plate", "rivets": "Copper rivets", "board": "Alder board", "cloth": "Sailcloth", "stew": "Silverfin stew", "bellwork": "Restored bell fitting", "chime": "Reed chime"}
const ITEM_GLYPHS := {"wood": "wood", "ore": "ore", "fish": "fish", "herbs": "herb", "inlay": "bell", "badge": "bell", "willow": "wood", "tin": "ore", "perch": "fish", "sage": "herb", "dust": "dust", "marks": "coin", "reed_staff": "magic", "rain_staff": "rainstaff",
	"rowan": "wood", "sunstone": "ore", "heather": "herb", "dace": "fish",
	"yew": "wood", "shale": "ore", "eel": "fish", "myrtle": "herb",
	"peat": "herb", "heartwood": "wood", "moon_glass": "dust", "veil_scale": "scale", "night_pearl": "pearl", "chitin": "scale", "star_opal": "pearl",
	"tidebrand": "blade", "reed_coat": "coat", "toll_amulet": "amulet", "fen_boots": "boots", "kiln_gloves": "gloves", "wake_cape": "cape", "chime_mantle": "mantle",
	"dusk_circlet": "circlet", "bracken_guard": "shield", "moon_pendant": "amulet", "briar_boots": "boots", "pearl_gloves": "gloves", "star_cape": "cape"}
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
	"chitin": Color(0.88, 0.98, 1.12), "star_opal": Color(1.12, 1.0, 1.18),
	"moon_pendant": Color(0.8, 0.9, 1.2), "briar_boots": Color(0.95, 0.66, 0.56), "pearl_gloves": Color(0.92, 0.86, 1.12), "star_cape": Color(0.72, 0.78, 1.25)}   # DEV-038 rare pieces
const BASE_ITEMS := ["wood", "ore"]
## Items the player can wear, by HUD gear slot. Clicking one asks to equip it.
const EQUIPPABLE := {"reed_staff": "weapon", "rain_staff": "weapon", "badge": "trinket", "tidebrand": "weapon", "reed_coat": "body",
	"toll_amulet": "amulet", "fen_boots": "boots", "kiln_gloves": "gloves", "wake_cape": "cape", "chime_mantle": "cape",
	"dusk_circlet": "head", "bracken_guard": "shield",
	"moon_pendant": "amulet", "briar_boots": "boots", "pearl_gloves": "gloves", "star_cape": "cape"}
## Server gear slot -> HUD slot (the HUD calls the hand slot "weapon").
const SERVER_SLOTS := {"hand": "weapon"}
const SKILL_NAMES := {"woodcutting": "Woodcutting", "mining": "Mining", "crafting": "Crafting", "harmony": "Harmony", "fishing": "Fishing", "foraging": "Foraging"}

var minimap: Minimap
var _root: Control
var _overlay: Control   # unscaled, under every panel: world-anchored marks (hit splats)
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
var side_panel: SidePanel
var quest_summary: QuestSummary
var _seen_inventory = null   # last inventory shown, for the bag tab badge
var _run_button: Button
var _run_glyph: Glyph
var _sky_glyph: Glyph
var _clock_label: Label
var _empty_label: Label
var _gear_box: GridContainer
var _craft_gear_button: Button
var _worn_slots := {}
var _skills_scroll: ScrollContainer
var total_level_text := ""   # shown in the Skills page header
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
	_overlay = Control.new()
	_overlay.name = "Overlay"
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay)   # first child: drawn beneath the HUD root and all its panels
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
	_fit_satchel.call_deferred()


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
		# A new item rebuilds the grid; keep the player's place: the same
		# item keeps keyboard focus and the scroll stays where it was.
		var vp := get_viewport()
		var focused := vp.gui_get_focus_owner() if vp != null else null
		var focus_key := str(focused.name).trim_prefix("Item_") if focused != null and focused.get_parent() == _items_box else ""
		var scroll := _satchel_scroll.scroll_vertical
		for k in _item_keys:
			_counts.erase(k)   # rows below are rebuilt; never pulse a freed label
		_item_keys = keys
		for c in _items_box.get_children():
			_items_box.remove_child(c)
			c.queue_free()
		for k in keys:
			_items_box.add_child(_count_row(k, ITEM_GLYPHS.get(k, "ore"), ITEM_NAMES.get(k, k.capitalize()), "0"))
		_restore_bag_place.call_deferred(focus_key, scroll)
	for k in keys:
		_set_count(k, str(int(inventory.get(k, 0))))
	_empty_label.visible = keys.is_empty()
	# A gain while the bag is hidden marks its tab; opening the bag clears it.
	if _seen_inventory != null:
		for k: String in inventory:
			if int(inventory[k]) > int(_seen_inventory.get(k, 0)) and k != "marks":
				side_panel.set_badge("bag", "+")
				break
	_seen_inventory = inventory.duplicate()
	side_panel.set_info("bag", "%d kind%s held" % [keys.size(), "" if keys.size() == 1 else "s"])
	var total := 0
	for s: Dictionary in skills:
		_skill_titles[s.id] = s.name
		total += int(s.level)
	total_level_text = "Total level %d" % total if total > 0 else ""
	side_panel.set_info("skills", total_level_text)
	skills_panel.update_skills(skills, xp)


func set_quests(quests: Array, skills: Array) -> void:
	var names := SKILL_NAMES.duplicate()
	for s: Dictionary in skills:
		names[s.id] = s.name
	journal.update_quests(quests, names)
	var ready_ids: Array = []
	for q: Dictionary in quests:
		if q.get("status") == "active" and q.has("objectives") and journal.objectives_met(q):
			ready_ids.append(q.id)
	quest_summary.update_quests(quests, ready_ids)
	side_panel.set_info("quests", "%d of %d done" % [quest_summary.done_count, quests.size()] if not quests.is_empty() else "")
	# The Quests tab shows how many stories wait to be handed in or started.
	var waiting := quest_summary.ready_count + quest_summary.available_count
	side_panel.set_badge("quests", str(waiting) if waiting > 0 else "")


func toggle_journal() -> void:
	journal.toggle()


func set_peers(count: int) -> void:
	_peers_label.text = "\u00b7 %d here" % count
	_peers_label.tooltip_text = "%d villager%s in this world" % [count, "" if count == 1 else "s"]
	_peers_label.mouse_filter = Control.MOUSE_FILTER_PASS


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
	# Every hover tooltip in the HUD shares the cursor tooltip's look.
	var tip := UiStyle.box(Color(0.055, 0.085, 0.075, 0.97), Color("b48a4a"), 6, 1, 8.0)
	tip.content_margin_top = 5
	tip.content_margin_bottom = 6
	tip.shadow_color = Color(0, 0, 0, 0.4)
	tip.shadow_size = 6
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_color("font_color", "TooltipLabel", INK)
	t.set_color("font_shadow_color", "TooltipLabel", Color(0, 0, 0, 0))
	t.set_font_size("font_size", "TooltipLabel", 14)
	t.set_font("font", "TooltipLabel", _body_font)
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
	# Three short rows: who you are, the connection with how many are here,
	# then the two settings side by side. The world name is on the map.
	var sb: StyleBoxFlat = _root.theme.get_stylebox("panel", "PanelContainer").duplicate()
	sb.set_content_margin_all(9)
	sb.content_margin_left = 11
	sb.content_margin_right = 11
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	p.add_child(v)
	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", 6)
	title.add_child(Glyph.new("bell", 22))
	_name_label = _label("\u2014", 18, INK, true)
	_name_label.tooltip_text = "Your character in Bellwater"
	_name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	title.add_child(_name_label)
	v.add_child(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	_status_glyph = Glyph.new("connecting", 16)
	_status_label = _label("Connecting\u2026", 13, INK_DIM)
	row.add_child(_status_glyph)
	row.add_child(_status_label)
	_peers_label = _label("", 13, INK_DIM)
	row.add_child(_peers_label)
	v.add_child(row)
	var settings := HBoxContainer.new()
	settings.name = "Settings"
	settings.add_theme_constant_override("separation", 2)
	v.add_child(settings)
	_quality_button = Button.new()
	_quality_button.name = "Quality"
	_quality_button.focus_mode = Control.FOCUS_NONE
	_quality_button.flat = true
	_quality_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_quality_button.add_theme_font_size_override("font_size", 13)
	_quality_button.add_theme_color_override("font_color", INK_DIM)
	_quality_button.tooltip_text = "Graphics quality (click to change)"
	_quality_button.pressed.connect(func() -> void: quality_requested.emit(Quality.next(_quality)))
	settings.add_child(_quality_button)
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
	settings.add_child(_sound_button)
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
	_run_button.custom_minimum_size = Vector2(50, 54)
	_run_button.size = Vector2(50, 54)
	_run_button.position = Vector2(2, Minimap.DIAMETER - 56)
	for state_name: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var bs := StyleBoxFlat.new()
		var on := state_name in ["pressed", "hover_pressed"]
		bs.bg_color = Color(0.36, 0.27, 0.12, 0.96) if on else Color(0.12, 0.09, 0.06, 0.94)
		if state_name == "hover":
			bs.bg_color = Color(0.2, 0.15, 0.09, 0.96)
		bs.border_color = Color("e2b664") if on or state_name == "focus" else Color("8a6a3a")
		bs.set_border_width_all(2)
		bs.set_corner_radius_all(14)
		bs.anti_aliasing = true
		if state_name == "focus":
			bs.bg_color = Color(0, 0, 0, 0)
			bs.border_color = UiStyle.FOCUS
		_run_button.add_theme_stylebox_override(state_name, bs)
	_run_glyph = Glyph.new("walk", 26)
	_run_glyph.position = Vector2(12, 4)
	_run_button.add_child(_run_glyph)
	# The state in words under the icon, so it never relies on the icon alone.
	var state_label := _label("Walk", 12, INK_DIM)
	state_label.name = "RunState"
	state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	state_label.position = Vector2(0, 31)
	state_label.size = Vector2(50, 16)
	_run_button.add_child(state_label)
	_run_button.toggled.connect(func(on: bool) -> void:
		_show_run_state(on)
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
	_show_run_state(on)


func _show_run_state(on: bool) -> void:
	_run_glyph.kind = "run" if on else "walk"
	_run_button.tooltip_text = "Running (click to walk)" if on else "Walking (click to run)"
	var state_label: Label = _run_button.get_node("RunState")
	state_label.text = "Run" if on else "Walk"
	state_label.add_theme_color_override("font_color", GOLD if on else INK_DIM)


func is_running() -> bool:
	return _run_button.button_pressed


## Names shown as friends (green) on the minimap.
func set_friends(names: Array, online_names: Array = []) -> void:
	minimap.set_friends(names)
	chat.set_friends(names, online_names)

## Right column below the map: one collapsible side panel with icon tabs for
## the bag, worn gear, skills and quests. One page shows at a time; each page
## scrolls inside a height fitted to the window, so nothing is pushed off
## screen and the centre of the view stays clear.
func _build_satchel() -> void:
	var col: VBoxContainer = _root.get_node("RightColumn")
	col.custom_minimum_size.x = COLUMN_WIDTH
	side_panel = SidePanel.new()
	col.add_child(side_panel)
	# Bag
	var bag := VBoxContainer.new()
	bag.name = "BagPage"
	bag.add_theme_constant_override("separation", 6)
	_satchel_scroll = ScrollContainer.new()
	_satchel_scroll.name = "SatchelScroll"
	_satchel_scroll.follow_focus = true   # keyboard focus never leaves the view
	_satchel_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_satchel_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bag.add_child(_satchel_scroll)
	_items_box = GridContainer.new()
	_items_box.name = "SatchelContent"
	_items_box.columns = PACK_COLUMNS
	_items_box.add_theme_constant_override("h_separation", 6)
	_items_box.add_theme_constant_override("v_separation", 6)
	_satchel_scroll.add_child(_items_box)
	_empty_label = _label("Empty. Gather to fill your satchel.", 14, INK_DIM)
	_empty_label.visible = false
	bag.add_child(_empty_label)
	side_panel.add_page("bag", "Bag", "bag", "F1", bag)
	# Gear
	var gear_scroll := ScrollContainer.new()
	gear_scroll.name = "GearScroll"
	gear_scroll.follow_focus = true
	gear_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var gear := VBoxContainer.new()
	gear.name = "GearPage"
	gear.add_theme_constant_override("separation", 8)
	gear.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gear_scroll.add_child(gear)
	_gear_box = GridContainer.new()
	_gear_box.name = "GearContent"
	_gear_box.columns = 3
	_gear_box.add_theme_constant_override("h_separation", 6)
	_gear_box.add_theme_constant_override("v_separation", 6)
	gear.add_child(_gear_box)
	for slot: String in GEAR_SLOTS:
		_gear_box.add_child(_gear_slot(slot))
	_craft_gear_button = Button.new()
	_craft_gear_button.name = "CraftGearButton"
	_craft_gear_button.text = "Gear crafting (G)"
	_craft_gear_button.tooltip_text = "Patterns, tiers and materials for wearable gear"
	UiStyle.style_button(_craft_gear_button)
	UiStyle.click_releases_focus(_craft_gear_button)
	_craft_gear_button.pressed.connect(func() -> void: gear_panel.toggle())
	gear.add_child(_craft_gear_button)
	side_panel.add_page("gear", "Gear", "gear", "F2", gear_scroll)
	# Skills
	_skills_scroll = ScrollContainer.new()
	_skills_scroll.name = "SkillsScroll"
	_skills_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	skills_panel = SkillsPanel.new()
	skills_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skills_scroll.add_child(skills_panel)
	side_panel.add_page("skills", "Skills", "skills", "F3", _skills_scroll)
	# Quests
	var quests := VBoxContainer.new()
	quests.name = "QuestsPage"
	quests.add_theme_constant_override("separation", 6)
	var qscroll := ScrollContainer.new()
	qscroll.name = "QuestScroll"
	qscroll.follow_focus = true
	qscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	qscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	quests.add_child(qscroll)
	quest_summary = QuestSummary.new()
	quest_summary.quest_chosen.connect(_open_quest)
	qscroll.add_child(quest_summary)
	var jb := Button.new()
	jb.name = "JournalButton"
	jb.text = "Open journal (J)"
	jb.tooltip_text = "Open the quest journal"
	UiStyle.style_button(jb)
	UiStyle.click_releases_focus(jb)
	jb.pressed.connect(toggle_journal)
	quests.add_child(jb)
	side_panel.add_page("quests", "Quests", "quests", "F4", quests)
	side_panel.select("bag")
	side_panel.collapsed_changed.connect(func(_on: bool) -> void: _fit_satchel.call_deferred())


## Tab names from the old stacked layout map onto the side panel's pages.
const PAGE_FOR_TAB := {"Satchel": "bag", "Bag": "bag", "Gear": "gear", "Skills": "skills", "Quests": "quests"}
## F1 to F4 open the side panel tabs; the open tab's key folds the panel.
const TAB_KEYS := {KEY_F1: "bag", KEY_F2: "gear", KEY_F3: "skills", KEY_F4: "quests"}


func _show_pack_tab(tab: String) -> void:
	side_panel.select(str(PAGE_FOR_TAB.get(tab, tab)))


## Opens one quest in the full journal from the Quests tab.
func _open_quest(qid: String) -> void:
	journal.select(qid)
	if not journal.visible:
		journal.toggle()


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
		icon.modulate = TIER_TINTS.get(item, Color.WHITE)   # a rare piece reads apart from its common twin
		caption.text = ITEM_NAMES.get(item, slot.capitalize()) if item != "" else slot.capitalize()
		caption.add_theme_color_override("font_color", INK if item != "" else INK_DIM)
		var effect := str(_gear_effects.get(item, ""))
		var worn_text := "%s%s\nWorn: %s\nClick to remove" % [ITEM_NAMES.get(item, item), ("\n" + effect) if effect != "" else "", slot.capitalize()]
		cell.tooltip_text = worn_text if item != "" else "%s: empty" % slot.capitalize()
		cell.set_meta("item", item)
		cell.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if item != "" else Control.CURSOR_ARROW
		(cell.find_child("Ghost", true, false) as Control).visible = item == ""


func _slot_style(filled: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = SLOT_FILLED if filled else SLOT_EMPTY
	sb.border_color = Color("6e5a36") if filled else Color("2c443b")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(7)
	sb.set_content_margin_all(2)
	return sb


func _gear_slot(slot: String) -> PanelContainer:
	var cell := PanelContainer.new()
	cell.name = slot.capitalize()
	cell.custom_minimum_size = Vector2(86, 58)
	cell.mouse_filter = Control.MOUSE_FILTER_PASS
	cell.add_theme_stylebox_override("panel", _slot_style(false))
	cell.tooltip_text = "%s: empty" % slot.capitalize()
	cell.set_meta("item", "")
	cell.focus_mode = Control.FOCUS_ALL   # Enter or Space removes the worn piece
	cell.gui_input.connect(func(e: InputEvent) -> void:
		var worn := str(cell.get_meta("item", ""))
		if worn != "" and ((e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or e.is_action_pressed("ui_accept")):
			unequip_requested.emit(worn)
			cell.accept_event()
	)
	_hover_slot(cell)
	UiStyle.click_releases_focus(cell)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(v)
	# A faint ghost of what belongs here while the slot is empty, in the
	# icon's place, so empty slots name themselves and nothing jumps on equip.
	var server_slot: Variant = SERVER_SLOTS.find_key(slot)
	var ghost := Glyph.new(str(SLOT_GLYPHS.get(server_slot if server_slot != null else slot, "bell")), 26)
	ghost.name = "Ghost"
	ghost.modulate = EMPTY_GHOST
	ghost.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ghost)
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
	cell.tooltip_text = item_tooltip(key, int(value))
	if EQUIPPABLE.has(key):
		cell.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		cell.focus_mode = Control.FOCUS_ALL   # Tab to a wearable, Enter or Space to equip
		cell.gui_input.connect(func(e: InputEvent) -> void:
			if (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or e.is_action_pressed("ui_accept"):
				equip_requested.emit(key)
				cell.accept_event()
		)
	cell.add_theme_stylebox_override("panel", _slot_style(true))
	_hover_slot(cell)
	UiStyle.click_releases_focus(cell)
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
		var l: Label = _counts[key]
		l.text = short_count(int(text)) if text.is_valid_int() else text
		var cell := l.get_parent() as Control
		if cell != null and text.is_valid_int():
			cell.tooltip_text = item_tooltip(key, int(text))


## A stack size that always fits its slot corner: 9999, 12.5k, 1.2M. The
## exact number is in the tooltip.
static func short_count(n: int) -> String:
	if n < 10000:
		return str(n)
	if n < 1000000:
		return ("%.1fk" % (n / 1000.0)).replace(".0k", "k") if n < 100000 else "%dk" % (n / 1000)
	return ("%.1fM" % (n / 1000000.0)).replace(".0M", "M")


## One tooltip shape for every bag item: name and exact count, what it does
## when worn, then what a click does.
func item_tooltip(key: String, count: int) -> String:
	var lines := PackedStringArray()
	lines.append("%s  \u00d7%d" % [ITEM_NAMES.get(key, key.capitalize()), count] if count > 1 else str(ITEM_NAMES.get(key, key.capitalize())))
	if EQUIPPABLE.has(key):
		if _gear_effects.has(key):
			lines.append(str(_gear_effects[key]))
		lines.append("Worn: %s" % str(EQUIPPABLE[key]).capitalize())
		lines.append("Click to equip")
	return "\n".join(lines)


## Slots brighten under the pointer and show a light ring with keyboard focus.
func _hover_slot(cell: PanelContainer) -> void:
	var normal: StyleBox = cell.get_theme_stylebox("panel")
	var hot := _slot_style(true)
	hot.bg_color = Color(0.15, 0.2, 0.17, 0.97)
	hot.border_color = GOLD
	var ring := hot.duplicate() as StyleBoxFlat
	ring.border_color = UiStyle.FOCUS
	ring.set_border_width_all(2)
	cell.mouse_entered.connect(func() -> void: cell.add_theme_stylebox_override("panel", ring if cell.has_focus() else hot))
	cell.mouse_exited.connect(func() -> void: cell.add_theme_stylebox_override("panel", ring if cell.has_focus() else normal))
	cell.focus_entered.connect(func() -> void: cell.add_theme_stylebox_override("panel", ring))
	cell.focus_exited.connect(func() -> void: cell.add_theme_stylebox_override("panel", normal))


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
	_gather_bar.custom_minimum_size = Vector2(180, 10)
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
	_gather_label.custom_minimum_size.x = 120
	_gather_row.add_child(_gather_label)
	_gather_row.visible = false
	v.add_child(_gather_row)
	# A short reminder keeps the centre clear; the full list is the tooltip.
	p.tooltip_text = "Click: walk or gather\nRight-drag or Q/E: rotate\nWheel: zoom\nEsc: stop\nHome: reset view\nF1 to F4: bag, gear, skills, quests\nJ: journal   G: gear crafting   H: guide"
	var hint := _label("Click: walk  \u00b7  Q/E: turn  \u00b7  Wheel: zoom  \u00b7  H: help", 13, INK_DIM)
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
	# One brass button look across every counter, bench and exchange.
	var counter := UiStyle.counter_theme()
	for panel: Control in CENTRE_ORDER.map(func(n: String) -> Control: return get(n)):
		panel.theme = counter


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
			cell.tooltip_text = item_tooltip(k, int(_seen_inventory.get(k, 0)) if _seen_inventory != null else 0)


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


## Keys a modal HUD surface (the journal) lets through to the game: J closes
## it, Enter opens chat, F1 to F4 work the side panel. Ctrl and Alt chords
## (UI scale) also pass. Everything else waits until the journal closes.
const MODAL_PASS := [KEY_J, KEY_ENTER, KEY_KP_ENTER, KEY_F1, KEY_F2, KEY_F3, KEY_F4]
## The centre windows, front first: an open exchange hides the others.
const CENTRE_ORDER := ["exchange", "bank", "trader", "gear_panel", "clothier"]
## An empty gear slot's ghost icon: faint river green, clearly not worn.
const EMPTY_GHOST := Color(0.62, 0.8, 0.72, 0.3)


## The modal HUD surface that is open now ("journal"), or "". While it is
## open the HUD holds back gameplay keys (1 to 4, Space, movement, M, B, G,
## H, Esc) before main.gd's _unhandled_input sees them; Esc closes it.
## Combat and main.gd can read this, or modal_changed, to gate polled input.
func modal_name() -> String:
	return "journal" if journal != null and journal.visible else ""


## True while typing, while a modal surface is open, or while the keyboard
## is driving a HUD button (Tab into the strongbox, exchange, friends or a
## tab): no gameplay orders. main.gd polls WASD and the arrow keys for
## walking, and the arrows also move HUD focus, so polled movement must
## check this. A click on the world first lets go of HUD keyboard focus, so
## gating world clicks on it never leaves the world unclickable.
func blocks_gameplay_input() -> bool:
	return is_typing() or modal_name() != "" or focused_button() != null


## A full-screen layer for marks placed in viewport units at world points
## (Combat's hit splats): drawn beneath every HUD panel, ignoring the
## mouse, and never scaled with the panels. Parent such marks here, not to
## the panels' root, so a later small-window enlargement of the panels
## cannot move them off their targets.
func overlay_layer() -> Control:
	return _overlay


## The centre window in front, or null: an exchange first, as it hides the rest.
func open_window() -> Control:
	for n: String in CENTRE_ORDER:
		var panel: Control = get(n)
		if panel != null and panel.visible:
			return panel
	return null


## Tab with nothing focused steps into the open centre window (its own
## first stack or button) rather than the HUD's first control, so the
## strongbox or exchange is usable from the keyboard alone.
func focus_open_window() -> bool:
	var panel := open_window()
	if panel == null:
		return false
	var first: Control = panel.call("first_focus") if panel.has_method("first_focus") else UiStyle.first_focusable(panel)
	if first == null:
		return false
	first.grab_focus()
	return true


## The HUD button holding keyboard focus, or null.
func focused_button() -> BaseButton:
	var held := get_viewport().gui_get_focus_owner() as BaseButton
	if held != null and held.is_visible_in_tree() and _root.is_ancestor_of(held):
		return held
	return null


func _input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null:
		# A press on the world hands the keyboard back to the game before
		# main.gd sees the click (and before any blocks_gameplay_input gate).
		if mb.pressed and focused_button() != null and not is_over_ui(mb.position):
			get_viewport().gui_release_focus()
		return
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or k.keycode != KEY_TAB or k.shift_pressed or k.ctrl_pressed or k.alt_pressed:
		return
	if get_viewport().gui_get_focus_owner() != null or chat.is_typing() or modal_name() != "":
		return
	if focus_open_window():
		get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null:
		return
	# Godot calls this before any _unhandled_input, so consuming here keeps a
	# key pressed over the journal from reaching combat or movement.
	if k.pressed and modal_name() != "" and not chat.is_typing() and not k.ctrl_pressed and not k.alt_pressed and not MODAL_PASS.has(k.keycode):
		if k.keycode == KEY_ESCAPE and not k.echo:
			journal.toggle()
		get_viewport().set_input_as_handled()
		return
	# While typing, keys the text field did not take (F-keys, held repeats)
	# never reach the game; Esc leaves the field.
	if k.pressed and chat.is_typing():
		if k.keycode == KEY_ESCAPE and not k.echo:
			chat.end_typing()
		get_viewport().set_input_as_handled()
		return
	# A focused HUD button presses on release and lets the key-down through:
	# keep Enter from also opening chat and Space from reaching the game.
	if event.is_action("ui_accept") and focused_button() != null:
		get_viewport().set_input_as_handled()
		return
	# While the keyboard drives a HUD button, gameplay keys (WASD, 1 to 4,
	# M, B, G, H...) wait, as over the journal: J, Enter and F1 to F4 still
	# pass. Esc (if no open window took it first) hands the keys back.
	# main.gd's polled walking needs its own blocks_gameplay_input() guard.
	if k.pressed and focused_button() != null and not k.ctrl_pressed and not k.alt_pressed and not MODAL_PASS.has(k.keycode):
		if k.keycode == KEY_ESCAPE and not k.echo:
			get_viewport().gui_release_focus()
		get_viewport().set_input_as_handled()
		return
	if not k.pressed or k.echo:
		return
	if k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER:
		chat.focus_input()
		get_viewport().set_input_as_handled()
	elif k.ctrl_pressed or k.alt_pressed:
		return
	elif TAB_KEYS.has(k.keycode):
		side_panel.press(TAB_KEYS[k.keycode])
		get_viewport().set_input_as_handled()

func _build_banner() -> void:
	_banner = _panel("Banner")
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb: StyleBoxFlat = _root.theme.get_stylebox("panel", "PanelContainer").duplicate()
	sb.bg_color = Color(0.32, 0.12, 0.08, 0.9)
	sb.border_color = Color("e08a5a")
	_banner.add_theme_stylebox_override("panel", sb)
	# A warning shape beside the words, so the banner reads in grayscale too.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_banner.add_child(row)
	var mark := TabIcon.new("warning", 22)
	mark.name = "Warning"
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(mark)
	_banner_label = _label("", 16, INK)
	row.add_child(_banner_label)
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
	journal.visibility_changed.connect(_on_journal_visibility)
	_root.add_child(journal)

## Fits the side panel's pages to the window: one fixed page height for every
## tab (so switching never makes the column jump), as tall as PAGE_MAX and
## never past the bottom edge or into the action bar beneath it.
const PAGE_MAX := 300.0
const PAGE_MIN := 120.0


func _fit_satchel() -> void:
	if side_panel == null or side_panel.page_area == null:
		return
	var view := _root.size if _root.size.y > 0.0 else _root.get_viewport_rect().size
	var col: Control = _root.get_node("RightColumn")
	var map_panel: Control = col.get_node("Map")
	var area := side_panel.page_area
	var chrome := side_panel.get_combined_minimum_size().y - area.get_combined_minimum_size().y
	var bottom := view.y - 16.0
	var bar: Control = _root.get_node_or_null("ActionBar")
	if bar != null and bar.visible:
		# Plan for the bar at its largest (with the progress row), so a
		# starting activity never pushes it into the column.
		var bar_size := bar.get_combined_minimum_size()
		var row := _gather_row.get_combined_minimum_size()
		if not _gather_row.visible:
			bar_size.y += row.y + 4.0
		bar_size.x = maxf(bar_size.x, row.x + 24.0)
		var left := view.x - 16.0 - col.get_combined_minimum_size().x
		if (view.x + bar_size.x) * 0.5 > left:
			bottom = minf(bottom, view.y - 16.0 - bar_size.y - 10.0)
	var room := bottom - 16.0 - map_panel.get_combined_minimum_size().y - 10.0 - chrome
	area.custom_minimum_size = Vector2(0, clampf(room, PAGE_MIN, PAGE_MAX))
	_skills_scroll.custom_minimum_size = Vector2.ZERO


## True when the skills list is taller than its page.
func satchel_scrolls() -> bool:
	return skills_panel.get_combined_minimum_size().y > side_panel.page_area.custom_minimum_size.y + 0.5


var _focus_before_modal: Control


## The journal is modal: it remembers what had keyboard focus when it opened
## and hands it back on close (a hidden row cannot keep focus), and tells
## listeners through modal_changed.
func _on_journal_visibility() -> void:
	var vp := get_viewport()
	if journal.visible:
		var owner_now := vp.gui_get_focus_owner() if vp != null else null
		_focus_before_modal = owner_now if owner_now != null and not journal.is_ancestor_of(owner_now) else null
	else:
		var back := _focus_before_modal
		_focus_before_modal = null
		if back != null and is_instance_valid(back) and back.is_visible_in_tree() and back.focus_mode != Control.FOCUS_NONE:
			back.grab_focus.call_deferred()
	modal_changed.emit(journal.visible)


func _restore_bag_place(focus_key: String, scroll: int) -> void:
	if not is_inside_tree():
		return
	_satchel_scroll.scroll_vertical = scroll
	if focus_key != "":
		var cell := _items_box.get_node_or_null("Item_" + focus_key) as Control
		if cell != null and cell.focus_mode != Control.FOCUS_NONE and cell.is_visible_in_tree():
			cell.grab_focus()
