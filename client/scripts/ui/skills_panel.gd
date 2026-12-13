class_name SkillsPanel
extends GridContainer
## Skill grid from server state, two compact cells per row: icon, name, level
## and progress from this level's floor to the next threshold. Exact xp,
## the next threshold and the perk are in each cell's tooltip. Falls back to the flat xp map
## when the server sends no skill details. Nothing is computed client-side
## beyond the progress fraction.

const GLYPHS := {"woodcutting": "axe", "mining": "pick", "fishing": "fish", "foraging": "herb"}
const CELL_WIDTH := 132.0


func _init() -> void:
	columns = 2
	add_theme_constant_override("h_separation", 8)
	add_theme_constant_override("v_separation", 7)

var _rows := {}   # id -> {level: Label, xp: Label, bar: ProgressBar, root: Control}
var _order: PackedStringArray = []


func update_skills(skills: Array, flat_xp: Dictionary) -> void:
	var entries: Array = skills
	if entries.is_empty():
		entries = []
		for k: String in flat_xp:
			entries.append({"id": k, "name": k.capitalize(), "xp": flat_xp[k], "level": -1, "floor": 0, "next": 0, "perk": ""})
	var ids := PackedStringArray()
	for e: Dictionary in entries:
		ids.append(e.id)
	if ids != _order:
		_rebuild(entries)
		_order = ids
	for e: Dictionary in entries:
		var row: Dictionary = _rows[e.id]
		(row.level as Label).text = "Lv %d" % e.level if e.level >= 0 else ""
		(row.short as Label).text = str(e.level) if e.level >= 0 else str(e.xp)
		(row.xp as Label).text = "%d xp" % e.xp
		var bar: ProgressBar = row.bar
		var span: int = int(e.next) - int(e.floor)
		bar.visible = e.level >= 0
		bar.value = 100.0 if span <= 0 else clampf(float(int(e.xp) - int(e.floor)) / span * 100.0, 0.0, 100.0)
		var tip := "%s: %d xp" % [e.name, e.xp]
		if span > 0:
			tip += "\nNext level at %d xp (%d to go)" % [e.next, int(e.next) - int(e.xp)]
		elif e.level >= 0:
			tip += "\nMastered"
		if e.perk != "":
			tip += "\nPerk: %s" % e.perk
		(row.root as Control).tooltip_text = tip


static func glyph_for(id: String) -> String:
	if GLYPHS.has(id):
		return GLYPHS[id]
	return id if id in Glyph.KINDS else "bell"


func row_text(id: String) -> String:
	if not _rows.has(id):
		return ""
	return "%s|%s" % [(_rows[id].level as Label).text, (_rows[id].xp as Label).text]


func _rebuild(entries: Array) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_rows.clear()
	for e: Dictionary in entries:
		var root := PanelContainer.new()
		root.name = "Skill_" + str(e.id)
		root.mouse_filter = Control.MOUSE_FILTER_PASS
		root.custom_minimum_size.x = CELL_WIDTH
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.17, 0.13, 0.09, 0.85)
		sb.border_color = Color("5c4529")
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(6)
		sb.content_margin_left = 6
		sb.content_margin_right = 6
		sb.content_margin_top = 4
		sb.content_margin_bottom = 5
		root.add_theme_stylebox_override("panel", sb)
		var col := VBoxContainer.new()
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_theme_constant_override("separation", 3)
		root.add_child(col)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 5)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(Glyph.new(glyph_for(str(e.id)), 20))
		var name_l := Label.new()
		name_l.text = e.name
		name_l.clip_text = true
		name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_l.add_theme_font_size_override("font_size", 13)
		line.add_child(name_l)
		var short := Label.new()
		short.add_theme_font_size_override("font_size", 15)
		short.add_theme_color_override("font_color", Hud.GOLD)
		line.add_child(short)
		col.add_child(line)
		# full texts kept for tests and screen readers; tooltip shows details
		var level := Label.new()
		level.visible = false
		col.add_child(level)
		var xp := Label.new()
		xp.visible = false
		col.add_child(xp)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 5)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.06, 0.05, 0.03, 0.95)
		bg.set_corner_radius_all(3)
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color("d9a441")
		fill.set_corner_radius_all(3)
		bar.add_theme_stylebox_override("background", bg)
		bar.add_theme_stylebox_override("fill", fill)
		col.add_child(bar)
		add_child(root)
		_rows[e.id] = {"level": level, "xp": xp, "short": short, "bar": bar, "root": root}