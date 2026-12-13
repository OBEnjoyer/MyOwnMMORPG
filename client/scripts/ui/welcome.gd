extends Control
## Development selector. Never request credentials or send any login secret
## to a name-based village. The server chooses the slot for the given name.
signal enter(player_name: String, guide: bool)

const GOLD := Color("f5d495")
const INK := Color("f1eee1")
const MUTED := Color("bbcfc7")
var player := LineEdit.new()
var worlds := OptionButton.new()
var guide := CheckBox.new()
var hint := Label.new()
var music := AudioStreamPlayer.new()
var card := PanelContainer.new()
var sound := Button.new()
var launch := Button.new()
var river := Control.new()
var _time := 0.0


func _ready() -> void:
	name = "Arrival"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var shade := TextureRect.new()
	var wash := GradientTexture2D.new()
	wash.gradient = Gradient.new()
	wash.gradient.colors = PackedColorArray([Color("041716bd"), Color("071a1a14")])
	shade.texture = wash
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	add_child(card)
	card.add_theme_stylebox_override("panel", _box("102626f5", "af935f", 28))
	var rows := VBoxContainer.new()
	rows.custom_minimum_size.x = 336
	rows.add_theme_constant_override("separation", 12)
	card.add_child(rows)
	var cap := _label("T H E    F E R R Y    R E A C H", 12, GOLD)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(cap)
	var title := _label("Bellwater", 50, INK)
	var serif := SystemFont.new()
	serif.font_names = PackedStringArray(["Georgia", "Cambria", "serif"])
	title.add_theme_font_override("font", serif)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(title)
	river.custom_minimum_size.y = 34
	rows.add_child(river)
	river.draw.connect(_draw_river)
	rows.add_child(_label("World", 15, GOLD))
	worlds.add_item("Bellwater 1     /     Local playtest", 1)
	worlds.selected = 0
	_style_button(worlds)
	rows.add_child(worlds)
	rows.add_child(_label("Character name", 15, GOLD))
	player.max_length = 16
	player.placeholder_text = "Choose a name"
	player.add_theme_color_override("font_color", INK)
	player.add_theme_stylebox_override("normal", _box("0b191b", "496056", 11))
	player.add_theme_stylebox_override("focus", _box("0b191b", "dbb871", 11))
	player.text_submitted.connect(func(_value: String): _enter())
	rows.add_child(player)
	hint.text = "Reuse a name to resume its save. A new name\nstarts fresh. No password on this test server."
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", MUTED)
	rows.add_child(hint)
	guide.text = "Show the short guide"
	guide.button_pressed = true
	guide.add_theme_color_override("font_color", INK)
	rows.add_child(guide)
	launch.text = "Enter village"
	_style_button(launch, true)
	launch.pressed.connect(_enter)
	rows.add_child(launch)
	sound.flat = true
	sound.text = "Music on   ·   The Crossing at Dawn"
	sound.add_theme_font_size_override("font_size", 14)
	sound.add_theme_color_override("font_color", MUTED)
	sound.pressed.connect(_toggle_sound)
	rows.add_child(sound)
	add_child(music)
	music.stream = preload("res://assets/music/crossing.wav")
	music.volume_db = -13.0
	music.play()
	resized.connect(_layout)
	_layout()
	call_deferred("_layout")
	player.grab_focus()
	player.select_all()


## Quitting from the title leaves the theme playing; stop it and drop the
## stream so the audio server releases the WAV and its playback at exit.
func _exit_tree() -> void:
	music.stop()
	music.stream = null


func _layout() -> void:
	card.reset_size()
	var ratio := minf(1.0, minf((size.y - 24) / card.size.y, (size.x - 24) / card.size.x))
	card.scale = Vector2.ONE * maxf(0.2, ratio)
	var pad := (size - card.size * card.scale) / 2.0
	card.position = Vector2(minf(pad.x, maxf(12, size.x * 0.085)), pad.y)


func _label(caption: String, size_px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = caption
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	return l


func _box(fill: String, edge: String, margin: int) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = Color(fill)
	b.border_color = Color(edge)
	b.set_border_width_all(1)
	b.set_corner_radius_all(8)
	b.set_content_margin_all(margin)
	return b


func _style_button(b: Button, primary := false) -> void:
	b.add_theme_stylebox_override("normal", _box("eac27c" if primary else "1e3835", "b49a68", 11))
	b.add_theme_stylebox_override("hover", _box("fcdb9b" if primary else "2c4944", "d9b576", 11))
	b.add_theme_stylebox_override("pressed", _box("cb9e55" if primary else "162826", "d9b576", 11))
	for mode in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(mode, Color("142422") if primary else INK)
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND


func _process(delta: float) -> void:
	_time += delta
	river.queue_redraw()


func _draw_river() -> void:
	var center := Vector2(river.size.x * 0.5, 15)
	river.draw_arc(center, 12, PI, TAU, 32, GOLD, 1.7, true)
	for i in 3:
		var points := PackedVector2Array()
		for x in range(-140, 141, 2):
			points.append(center + Vector2(x, 3 + i * 5 + 1.7 * sin(x * 0.09 + _time + i * 0.62)))
		river.draw_polyline(points, Color(GOLD, 0.84 - i * 0.19), 1.25, true)


func _toggle_sound() -> void:
	music.stream_paused = not music.stream_paused
	sound.text = "Music off   ·   The Crossing at Dawn" if music.stream_paused else "Music on   ·   The Crossing at Dawn"


func _enter() -> void:
	var chosen := player.text.strip_edges()
	if not Protocol.is_valid_name(chosen):
		hint.text = "Start with a letter. Use up to 16 letters,\ndigits or underscores."
		hint.add_theme_color_override("font_color", Color("ffac86"))
		player.grab_focus()
		return
	launch.disabled = true
	player.release_focus()
	enter.emit(chosen, guide.button_pressed)
