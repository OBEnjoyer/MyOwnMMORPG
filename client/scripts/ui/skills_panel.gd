class_name SkillsPanel
extends VBoxContainer
## Skill list from server state: level, progress from this level's floor to the
## next threshold, total xp and perk (tooltip). Falls back to the flat xp map
## when the server sends no skill details. Nothing is computed client-side
## beyond the progress fraction.

const GLYPHS := {"woodcutting": "axe", "mining": "pick", "fishing": "fish", "foraging": "herb", "crafting": "bell"}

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


func row_text(id: String) -> String:
	if not _rows.has(id):
		return ""
	return "%s|%s" % [(_rows[id].level as Label).text, (_rows[id].xp as Label).text]


func _rebuild(entries: Array) -> void:
	for c in get_children():
		c.queue_free()
	_rows.clear()
	add_theme_constant_override("separation", 6)
	for e: Dictionary in entries:
		var root := VBoxContainer.new()
		root.mouse_filter = Control.MOUSE_FILTER_PASS
		root.add_theme_constant_override("separation", 1)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var glyph := Glyph.new(GLYPHS.get(e.id, "bell"), 24)
		line.add_child(glyph)
		var name_l := Label.new()
		name_l.text = e.name
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_l.custom_minimum_size.x = 110
		name_l.add_theme_font_size_override("font_size", 15)
		line.add_child(name_l)
		var level := Label.new()
		level.add_theme_font_size_override("font_size", 15)
		level.add_theme_color_override("font_color", Hud.GOLD)
		line.add_child(level)
		var xp := Label.new()
		xp.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		xp.custom_minimum_size.x = 70
		xp.add_theme_font_size_override("font_size", 14)
		xp.add_theme_color_override("font_color", Hud.INK_DIM)
		line.add_child(xp)
		var pad := Control.new()
		pad.custom_minimum_size.x = 12   # room for the scrollbar
		line.add_child(pad)
		root.add_child(line)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 6)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.08, 0.06, 0.04, 0.9)
		bg.set_corner_radius_all(3)
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color("d9a441")
		fill.set_corner_radius_all(3)
		bar.add_theme_stylebox_override("background", bg)
		bar.add_theme_stylebox_override("fill", fill)
		root.add_child(bar)
		add_child(root)
		_rows[e.id] = {"level": level, "xp": xp, "bar": bar, "root": root}
