class_name SpeechBubble
extends Label3D
## Brief overhead speech: fades in, holds for a time that grows with the
## message, then fades out and frees itself. A new line from the same
## speaker replaces the old bubble. Plain text only (Label3D never parses
## markup); text is cleaned and clipped like chat.
##
## The text sits on a rounded plate with a tail toward the speaker. Like
## name tags, a bubble draws over the scene and Occlusion hides it whole
## while a solid building stands in front, so it is never cut at a wall or
## a roof edge. A bubble starting beside another speaker's rises above it.

const HEIGHT := 2.35
const MAX_SHOWN := 80
const WIDTH_PX := 380.0   # 1.6 m: about a shoulder-width either side of the speaker
const PIXEL := 0.0042
const FONT_PX := 36
const PAD := Vector2(0.11, 0.07)   # metres around the text
const TAIL := 0.09
const NEIGHBOUR := 2.4   # bubbles closer than this (metres, across) stack
const GAP := 0.06

var plate: MeshInstance3D
## Metres the plate covers, panel only (tests, stacking).
var panel_size := Vector2.ZERO
## DEV-040: parts still to say after this one, in turn (say_all).
var _next: Array[String] = []
var _height := HEIGHT


## Shows text above speaker (a character root at its feet) and returns it.
static func say(speaker: Node3D, text: String, height: float = HEIGHT) -> SpeechBubble:
	var old := speaker.get_node_or_null("SpeechBubble")
	if old != null:
		old.free()
	var clean := ChatPanel.clean(text)
	if clean.length() > MAX_SHOWN:
		clean = clean.substr(0, MAX_SHOWN - 1) + "\u2026"
	var b := SpeechBubble.new()
	b.name = "SpeechBubble"
	b.text = clean
	b._fit_plate()
	b.position = Vector3(0, height + b._stack_lift(speaker, height), 0)
	speaker.add_child(b)
	b._play(clean.length())
	return b


## Says each part in turn above the speaker: the next replaces this one when
## its hold ends, so a long line is never cut.
static func say_all(speaker: Node3D, parts: Array[String], height: float = HEIGHT) -> SpeechBubble:
	if parts.is_empty():
		return null
	var b := say(speaker, parts[0], height)
	b._next = parts.slice(1)
	b._height = height
	return b


func _init() -> void:
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = true   # drawn over the scene; Occlusion hides it behind walls
	render_priority = 4    # over name tags (2) and its own plate (3)
	fixed_size = false
	pixel_size = PIXEL
	font_size = FONT_PX
	outline_size = 10
	modulate = Color("fff6e4")
	outline_modulate = Color(0.05, 0.04, 0.03, 0.8)
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	width = WIDTH_PX
	vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	double_sided = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_to_group(Occlusion.TAGS)


## Size of the wrapped text in metres, from the same font and width the
## label draws with.
func text_size() -> Vector2:
	var f: Font = font if font != null else ThemeDB.fallback_font
	var px := f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, -1,
		TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE)
	return px * pixel_size


## The plate: the text's bounds plus padding, with the tail below. The label
## is bottom-aligned, so its text rises from its origin; the shader lifts the
## plate to match, along the camera's up like the words.
func _fit_plate() -> void:
	var s := text_size()
	panel_size = s + PAD * 2.0
	if plate == null:
		plate = MeshInstance3D.new()
		plate.name = "Plate"
		plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/speech_plate.gdshader")
		m.render_priority = 3
		plate.material_override = m
		add_child(plate)
	var quad := QuadMesh.new()
	quad.size = Vector2(panel_size.x, panel_size.y + TAIL)
	plate.mesh = quad
	plate.position = Vector3.ZERO
	var mat := plate.material_override as ShaderMaterial
	mat.set_shader_parameter("panel", panel_size)
	mat.set_shader_parameter("tail", TAIL)
	mat.set_shader_parameter("lift", s.y * 0.5 - TAIL * 0.5)
	plate.custom_aabb = AABB(Vector3(-panel_size.x, -panel_size.y, -0.1), Vector3(panel_size.x * 2.0, panel_size.y * 2.0 + TAIL, 0.2))


## How far to raise a new bubble so it clears the bubbles of speakers
## standing beside this one.
func _stack_lift(speaker: Node3D, height: float) -> float:
	if not speaker.is_inside_tree():
		return 0.0
	var lift := 0.0
	var here := speaker.global_position
	for other: Node in speaker.get_tree().get_nodes_in_group(Occlusion.TAGS):
		var b := other as SpeechBubble
		if b == null or b == self or b.is_queued_for_deletion() or b.get_parent() == speaker:
			continue
		var there: Vector3 = b.get_parent().global_position
		if Vector2(there.x - here.x, there.z - here.z).length() >= NEIGHBOUR:
			continue
		# its plate top, measured from this speaker's feet
		var top := (there.y - here.y) + b.position.y + b.panel_size.y - PAD.y + GAP
		lift = maxf(lift, top - height + PAD.y + TAIL)
	return lift


## Seconds the bubble stays fully visible for a message length.
static func hold_for(length: int) -> float:
	return clampf(2.5 + length * 0.06, 2.5, 8.0)


func _play(length: int) -> void:
	transparency = 1.0
	var tw := create_tween()
	tw.tween_property(self, "transparency", 0.0, 0.2)
	tw.parallel().tween_property(self, "position:y", position.y + 0.12, 0.35).set_trans(Tween.TRANS_SINE)
	tw.tween_interval(hold_for(length))
	tw.tween_callback(_continue)
	tw.tween_property(self, "transparency", 1.0, 0.8)
	tw.tween_callback(queue_free)


func _process(_delta: float) -> void:
	if plate != null:
		(plate.material_override as ShaderMaterial).set_shader_parameter("fade", transparency)   # the plate fades with the words


## When this part's hold ends, the next part takes its place.
func _continue() -> void:
	if _next.is_empty() or get_parent() == null:
		return
	var speaker := get_parent() as Node3D
	var rest := _next
	_next = []
	name = "SpeechBubbleSaid"   # so say() leaves this one to fade out
	hide()
	queue_free()
	SpeechBubble.say_all(speaker, rest, _height)
