class_name SpeechBubble
extends Label3D
## Brief overhead speech: fades in, holds for a time that grows with the
## message, then fades out and frees itself. A new line from the same
## speaker replaces the old bubble. Plain text only (Label3D never parses
## markup); text is cleaned and clipped like chat.

const HEIGHT := 2.35
const MAX_SHOWN := 80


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
	b.position = Vector3(0, height, 0)
	speaker.add_child(b)
	b._play(clean.length())
	return b


func _init() -> void:
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = false
	fixed_size = false
	pixel_size = 0.0042
	font_size = 44
	outline_size = 14
	modulate = Color("fff6e4")
	outline_modulate = Color(0.08, 0.06, 0.04, 0.85)
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	width = 520.0
	vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	double_sided = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Seconds the bubble stays fully visible for a message length.
static func hold_for(length: int) -> float:
	return clampf(2.5 + length * 0.06, 2.5, 8.0)


func _play(length: int) -> void:
	transparency = 1.0
	var tw := create_tween()
	tw.tween_property(self, "transparency", 0.0, 0.2)
	tw.parallel().tween_property(self, "position:y", position.y + 0.12, 0.35).set_trans(Tween.TRANS_SINE)
	tw.tween_interval(hold_for(length))
	tw.tween_property(self, "transparency", 1.0, 0.8)
	tw.tween_callback(queue_free)
