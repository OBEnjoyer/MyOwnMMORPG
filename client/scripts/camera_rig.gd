class_name CameraRig
extends Node3D
## Elevated orbit camera that follows a target. Close zoom frames the 1.82 m
## villager at chest height and allows a low pitch for material close-ups.
## Tilting below the lowest orbit at near zoom keeps the camera above the
## ground and turns the view upward, so the sky and stars can be watched.
##   Right- or middle-drag: rotate and tilt.   Wheel / + -: zoom.
##   Q/E: rotate.   R/F: tilt.   Home: reset view.

const MIN_DIST := 2.2
const MAX_DIST := 26.0
const MIN_PITCH := 6.0          # lowest orbit: the camera never sinks further
const LOOK_UP_PITCH := -38.0    # tilt goal at the closest zoom: look up to the sky
const LOOK_UP_RANGE := 3.0      # metres past MIN_DIST over which look-up fades out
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
## (origin, dir) -> distance to the terrain along the ray, or INF.
var terrain_ray: Callable
## Optional (focus, camera) -> metres the camera may sit from the focus
## before rock or ground is in the way (WorldBuilder.camera_reach).
var obstruction: Callable
const NEAREST := 0.8   # the closest a pulled-in camera comes to the focus
## Backed against a wall so close that even NEAREST would be inside the
## rock, the arm swings up over the focus in SWING_STEP steps (up to
## SWING_MAX) until it clears, and eases back down once it can.
const SWING_STEP := 4.0
const SWING_MAX := 84.0
const ARM_GAP := 0.25   # first guess at the gap before whatever stopped the arm
var _swing := 0.0   # radians of extra pitch from the swing
var _swing_arm := INF   # the clear arm _swing_needed found at its pitch
var _swing_needed_last := 0.0
var _arm := INF   # the pulled-in camera distance, eased back out when clear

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
		_pitch_goal = clampf(_pitch_goal + mm.relative.y * 0.2, min_pitch_for(_dist_goal), MAX_PITCH)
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
	var field := get_viewport().gui_get_focus_owner()
	if field is LineEdit or field is TextEdit:
		return
	var turn := 0.0
	if Input.is_key_pressed(KEY_Q):
		turn += 1.0
	if Input.is_key_pressed(KEY_E):
		turn -= 1.0
	_yaw_goal += turn * 90.0 * delta
	var tilt := 0.0
	if Input.is_key_pressed(KEY_R):
		tilt += 1.0
	if Input.is_key_pressed(KEY_F):
		tilt -= 1.0
	_pitch_goal = clampf(_pitch_goal + tilt * 50.0 * delta, min_pitch_for(_dist_goal), MAX_PITCH)
	if target != null and is_instance_valid(target):
		focus = focus.lerp(target.global_position + Vector3(0, focus_height(), 0), clampf(delta * 6.0, 0.0, 1.0))
	_apply(clampf(delta * 8.0, 0.0, 1.0))


## Look-at height above the target: chest level up close, waist level far out.
func focus_height() -> float:
	return lerpf(1.3, 0.75, clampf((distance - MIN_DIST) / 10.0, 0.0, 1.0))


## Lowest tilt allowed for a distance. Close views may look across the ground
## and, nearest of all, up into the sky; far views stay elevated.
func min_pitch_for(dist: float) -> float:
	var orbit := lerpf(MIN_PITCH, 22.0, clampf((dist - MIN_DIST) / 8.0, 0.0, 1.0))
	var sky := lerpf(LOOK_UP_PITCH - MIN_PITCH, 0.0, clampf((dist - MIN_DIST) / LOOK_UP_RANGE, 0.0, 1.0))
	return orbit + sky


## Degrees the view is turned upward beyond the lowest orbit (0 when orbiting).
func look_up() -> float:
	return maxf(MIN_PITCH - pitch, 0.0)


func _apply(t: float) -> void:
	_pitch_goal = clampf(_pitch_goal, min_pitch_for(_dist_goal), MAX_PITCH)
	yaw = lerpf(yaw, _yaw_goal, t)
	pitch = lerpf(pitch, _pitch_goal, t)
	var was := distance
	distance = lerpf(distance, _dist_goal, t)
	var y := deg_to_rad(yaw)
	var p := deg_to_rad(maxf(pitch, MIN_PITCH))
	var offset := _orbit(y, p) * distance
	global_position = focus
	if obstruction.is_valid():
		var need := _swing_needed(y, p)
		_swing = need if need > _swing else lerpf(_swing, need, t)   # up at once, down gently
		offset = _orbit(y, p + _swing) * distance
	var eye := focus + offset
	if obstruction.is_valid():   # a spring arm: come in front of a cave wall or hillside
		# the longest arm whose every sample, the eye included, clears rock and
		# ground by camera_reach's margin; shorter than NEAREST only when the
		# swing topped out
		var goal: float = _swing_arm if is_equal_approx(_swing, _swing_needed_last) else clear_arm(offset.normalized(), distance)
		if goal < _arm or _arm >= was - 0.01:
			_arm = goal   # in at once, and follow the zoom while unobstructed
		else:
			_arm = lerpf(_arm, goal, t)   # back out gently once clear
		if _arm < distance:
			eye = focus + offset.normalized() * _arm
	camera.global_position = eye
	camera.look_at(focus, Vector3.UP)
	if pitch < MIN_PITCH:
		camera.rotate_object_local(Vector3.RIGHT, deg_to_rad(look_up()))


## Projects the mouse onto the ground: the terrain where terrain_ray is set
## (so a click on a bank lands on the bank, not on a tile behind it), else
## the plane y = 0. Returns null when missed.
func ground_point(screen_pos: Vector2) -> Variant:
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	if terrain_ray.is_valid():
		var hit: float = terrain_ray.call(origin, dir)
		if not is_inf(hit):
			return origin + dir * hit
	if absf(dir.y) < 1e-4:
		return null
	var t := -origin.y / dir.y
	if t < 0.0:
		return null
	return origin + dir * t


## The unit arm from the focus toward the eye for a yaw and pitch (radians).
static func _orbit(y: float, p: float) -> Vector3:
	return Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p))


## Extra pitch (radians) the arm needs before NEAREST plus its gap is clear
## of rock and ground; 0 when the plain orbit already is.
func _swing_needed(y: float, p: float) -> float:
	var lifted := p
	var top := maxf(p, deg_to_rad(SWING_MAX))
	_swing_arm = clear_arm(_orbit(y, lifted), distance)
	while _swing_arm < minf(NEAREST, distance) and lifted < top:
		lifted = minf(lifted + deg_to_rad(SWING_STEP), top)
		_swing_arm = clear_arm(_orbit(y, lifted), distance)
	_swing_needed_last = lifted - p
	return _swing_needed_last


## How far along dir (a unit vector) the eye may sit, up to dist, with the
## whole arm and the eye itself clear: camera_reach samples a segment's end,
## so a guess just short of where the arm was stopped is stepped in until a
## check of the shortened arm finds nothing. Down to 0.3 m.
func clear_arm(dir: Vector3, dist: float) -> float:
	var reach: float = obstruction.call(focus, focus + dir * dist)
	if reach == INF:
		return dist
	var arm := clampf(reach - ARM_GAP, 0.3, dist)
	while arm > 0.3 and obstruction.call(focus, focus + dir * arm) != INF:
		arm = maxf(arm - 0.1, 0.3)
	return arm
