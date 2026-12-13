class_name Occlusion
extends Node
## Fades buildings that stand between the camera and the player so the
## character stays visible behind walls and roofs. It needs nothing from the
## camera rig: the player is taken to be where the camera's forward ray meets
## FOCUS_Y. Each building registers its node, ground rectangle (world x/z)
## and top height. Faded meshes use GeometryInstance3D.transparency, so only
## faded buildings enter the transparent pass.

const FOCUS_Y := 1.0
const FADED := 0.72
const SAMPLES := 24
const UPDATE_EVERY := 0.1

var entries: Array[Dictionary] = []   # {node, rect, top, alpha, target, meshes}
var _clock := 0.0


func add(node: Node3D, rect: Rect2, top: float) -> void:
	var meshes: Array[GeometryInstance3D] = []
	_collect(node, meshes)
	entries.append({"node": node, "rect": rect, "top": top, "alpha": 0.0, "target": 0.0, "meshes": meshes})


func _collect(n: Node, out: Array[GeometryInstance3D]) -> void:
	for c in n.get_children():
		# chimney smoke and other particles keep their own look
		if c is GeometryInstance3D and not (c is GPUParticles3D or c is CPUParticles3D):
			out.append(c)
		_collect(c, out)


## The local villager. When set, the camera line ends at their chest, so a
## building just behind them never fades: the camera looks at chest height,
## and its ray only reaches FOCUS_Y a little past the villager.
var villager: Node3D


## Where the camera line ends: the villager's chest when there is one, else
## where the camera's forward ray reaches player height (null at the sky).
static func line_end(cam: Camera3D, who: Node3D) -> Variant:
	if who != null and is_instance_valid(who) and who.is_inside_tree():
		return who.global_position + Vector3(0, FOCUS_Y, 0)
	return focus_of(cam)


## Where the camera's forward ray reaches player height, or null when it
## points at or above the horizon.
static func focus_of(cam: Camera3D) -> Variant:
	var fwd := -cam.global_basis.z
	if fwd.y > -0.02:
		return null
	var t := minf((FOCUS_Y - cam.global_position.y) / fwd.y, 80.0)
	return cam.global_position + fwd * t


## Leaf materials that dither away along the camera line and in front of the
## lens (shaders/see_through.gdshaderinc): Forest's scenery leaves and the
## shared canopy of harvestable trees.
var foliage: Array[ShaderMaterial] = []
const CLEAR_RADIUS := 1.5


## Leaves plus every see-through bark material (Pbr.bark), so trunks and
## branches clear along the same channel as the canopy.
func see_through() -> Array[ShaderMaterial]:
	return foliage + Pbr.see_through_materials()


const LENS_CLEAR := 0.9   # mirrors see_through.gdshaderinc
var _eye := Vector3.ZERO
var _focus := Vector3.ZERO
var _clearing := false


## Mirrors seen_through(): true where leaves and bark are mostly dithered
## away (the camera line to the villager and the space before the lens), so
## hover and clicks never pick a tree through the channel the player sees by.
func cleared(point: Vector3) -> bool:
	if not _clearing:
		return false
	if point.distance_to(_eye) < LENS_CLEAR * 0.75:
		return true
	var seg := _focus - _eye
	var along := clampf((point - _eye).dot(seg) / maxf(seg.length_squared(), 0.0001), 0.0, 1.0)
	return along < 0.86 and point.distance_to(_eye + seg * along) < CLEAR_RADIUS * 0.775


## Marks every building crossed by the segment from eye to focus, and opens
## a see-through channel in the foliage along it.
func update(eye: Vector3, focus: Vector3) -> void:
	_eye = eye
	_focus = focus
	_clearing = true
	for leaves in see_through():
		leaves.set_shader_parameter("eye", eye)
		leaves.set_shader_parameter("focus", focus)
		leaves.set_shader_parameter("clear_radius", CLEAR_RADIUS)
	for e in entries:
		var rect: Rect2 = e.rect
		var top: float = e.top
		var hit := false
		for i in range(1, SAMPLES):
			var p := eye.lerp(focus, float(i) / SAMPLES)
			if p.y < top and rect.has_point(Vector2(p.x, p.z)):
				hit = true
				break
		e.target = FADED if hit else 0.0


## Other villagers' name tags (CharacterView). They draw on top of the
## scene, so a tag is hidden whole while a solid building stands between it
## and the camera: never floating through a wall, never cut at its edge.
const TAGS := &"name_tags"
const WALL_INSET := 0.38   # roof rects include the eaves; tags test the walls
const COLUMN_INSET := 0.15   # a pillar entry ("column") is solid this far inside its square


func hide_tags(eye: Vector3) -> void:
	for tag: Node in get_tree().get_nodes_in_group(TAGS):
		var label := tag as Node3D
		if label != null:
			label.visible = not walled(eye, label.global_position)


## True when an unfaded building's walls cross the segment from eye to point.
func walled(eye: Vector3, point: Vector3) -> bool:
	for e in entries:
		if float(e.target) > 0.0:
			continue   # a faded building lets names through, like the villager
		var rect: Rect2 = (e.rect as Rect2).grow(-(COLUMN_INSET if e.get("column", false) else WALL_INSET))
		var top: float = e.top
		for i in range(1, SAMPLES):
			var p := eye.lerp(point, float(i) / SAMPLES)
			if p.y < top and rect.has_point(Vector2(p.x, p.z)):
				return true
	return false


func faded() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for e in entries:
		if float(e.target) > 0.0:
			out.append(e.node)
	return out


func _process(delta: float) -> void:
	_clock += delta
	if _clock >= UPDATE_EVERY:
		_clock = 0.0
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			var f: Variant = line_end(cam, villager)
			if f != null:
				update(cam.global_position, f)
			else:
				for leaves in see_through():
					leaves.set_shader_parameter("clear_radius", 0.0)   # looking at the sky: nothing to clear
				_clearing = false
			hide_tags(cam.global_position)
	for e in entries:
		var a: float = e.alpha
		var target: float = e.target
		if is_equal_approx(a, target):
			continue
		a = move_toward(a, target, delta * 2.5)
		e.alpha = a
		for m: GeometryInstance3D in e.meshes:
			if is_instance_valid(m):
				m.transparency = a
