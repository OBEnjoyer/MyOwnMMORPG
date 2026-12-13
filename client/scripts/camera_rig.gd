class_name CameraRig
extends Node3D
## Elevated orbit camera that follows a target. Close zoom frames the 1.82 m
## villager at chest height and allows a low pitch for material close-ups.
##   Right- or middle-drag: rotate and tilt.   Wheel / + -: zoom.
##   Q/E or Left/Right: rotate.   R/F or Up/Down: tilt.   Home: reset view.

const MIN_DIST := 2.2
const MAX_DIST := 26.0
const MIN_PITCH := 6.0
const MAX_PITCH := 78.0
const DEFAULT_YAW := 32.0
const DEFAULT_PITCH := 42.0
const DEFAULT_DIST := 11.0

var target: Node3D
var focus := Vector3(10, 0, 8)
var yaw := DEFAULT_YAW
var pitch := DEFAULT_PITCH
var distance := DEFAULT_DIST
var camera: Camera3D

var _yaw_goal := DEFAULT_YAW
var _pitch_goal := DEFAULT_PITCH
var _dist_goal := DEFAULT_DIST
var _dragging := false
var _drag_moved := 0.0


func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 42.0
	camera.near = 0.1
	camera.far = 200.0
	add_child(camera)
	camera.make_current()
	_qa_view()
	_apply(1.0)


## QA hook: --camera=x,z,yaw,pitch,distance fixes the initial view for
## reproducible close-up captures (ignored when malformed).
func _qa_view() -> void:
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--camera="):
			continue
		var parts := arg.trim_prefix("--camera=").split(",")
		if parts.size() != 5:
			return
		for p in parts:
			if not p.is_valid_float():
				return
		_yaw_goal = parts[2].to_float()
		yaw = _yaw_goal
		_dist_goal = clampf(parts[4].to_float(), MIN_DIST, MAX_DIST)
		distance = _dist_goal
		_pitch_goal = clampf(parts[3].to_float(), min_pitch_for(_dist_goal), MAX_PITCH)
		pitch = _pitch_goal
		focus = Vector3(parts[0].to_float(), focus_height(), parts[1].to_float())


func reset_view() -> void:
	_yaw_goal = DEFAULT_YAW
	_pitch_goal = DEFAULT_PITCH
	_dist_goal = DEFAULT_DIST


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed
			_drag_moved = 0.0
			get_viewport().set_input_as_handled()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist_goal = clampf(_dist_goal * 0.9, MIN_DIST, MAX_DIST)
			get_viewport().set_input_as_handled()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist_goal = clampf(_dist_goal * 1.1, MIN_DIST, MAX_DIST)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_yaw_goal -= mm.relative.x * 0.3
		_pitch_goal = clampf(_pitch_goal + mm.relative.y * 0.2, MIN_PITCH, MAX_PITCH)
		_drag_moved += mm.relative.length()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).keycode:
			KEY_HOME:
				reset_view()
			KEY_EQUAL, KEY_KP_ADD:
				if not (event as InputEventKey).ctrl_pressed:
					_dist_goal = clampf(_dist_goal * 0.85, MIN_DIST, MAX_DIST)
			KEY_MINUS, KEY_KP_SUBTRACT:
				if not (event as InputEventKey).ctrl_pressed:
					_dist_goal = clampf(_dist_goal * 1.15, MIN_DIST, MAX_DIST)


func _process(delta: float) -> void:
	var turn := 0.0
	if Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_LEFT):
		turn += 1.0
	if Input.is_key_pressed(KEY_E) or Input.is_key_pressed(KEY_RIGHT):
		turn -= 1.0
	_yaw_goal += turn * 90.0 * delta
	var tilt := 0.0
	if Input.is_key_pressed(KEY_R) or Input.is_key_pressed(KEY_UP):
		tilt += 1.0
	if Input.is_key_pressed(KEY_F) or Input.is_key_pressed(KEY_DOWN):
		tilt -= 1.0
	_pitch_goal = clampf(_pitch_goal + tilt * 50.0 * delta, MIN_PITCH, MAX_PITCH)
	if target != null and is_instance_valid(target):
		focus = focus.lerp(target.global_position + Vector3(0, focus_height(), 0), clampf(delta * 6.0, 0.0, 1.0))
	_apply(clampf(delta * 8.0, 0.0, 1.0))


## Look-at height above the target: chest level up close, waist level far out.
func focus_height() -> float:
	return lerpf(1.3, 0.75, clampf((distance - MIN_DIST) / 10.0, 0.0, 1.0))


## Steepest pitch allowed for a distance; close views may look across the ground.
func min_pitch_for(dist: float) -> float:
	return lerpf(MIN_PITCH, 22.0, clampf((dist - MIN_DIST) / 8.0, 0.0, 1.0))


func _apply(t: float) -> void:
	_pitch_goal = clampf(_pitch_goal, min_pitch_for(_dist_goal), MAX_PITCH)
	yaw = lerpf(yaw, _yaw_goal, t)
	pitch = lerpf(pitch, _pitch_goal, t)
	distance = lerpf(distance, _dist_goal, t)
	var y := deg_to_rad(yaw)
	var p := deg_to_rad(pitch)
	var offset := Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p)) * distance
	global_position = focus
	camera.global_position = focus + offset
	camera.look_at(focus, Vector3.UP)


## Projects the mouse onto the ground plane (y = 0). Returns null when missed.
func ground_point(screen_pos: Vector2) -> Variant:
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	if absf(dir.y) < 1e-4:
		return null
	var t := -origin.y / dir.y
	if t < 0.0:
		return null
	return origin + dir * t
