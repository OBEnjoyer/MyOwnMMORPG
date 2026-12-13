class_name NpcAttention
extends RefCounted
## Traders at their windows and carts notice a villager who comes close: they
## turn toward the nearest one within reach, never more than a set arc from
## their counter, and settle back to it when nobody is near. Presentation only:
## nothing here changes a tile, a trade or the server's state.

## How near (metres, across the ground) a villager must come to be noticed.
const REACH := 3.2
## The furthest a trader turns from the counter, either side (radians).
const ARC := 1.15
## How quickly the turn eases in (per second); settling back is slower.
const TURN := 3.2
const SETTLE := 1.4


## The yaw a trader wants: toward the nearest villager within reach, held to
## the arc either side of home, or home when nobody is near enough. Someone
## standing on the trader's own spot (closer than 0.3 m) is ignored.
static func goal_yaw(home: float, at: Vector3, villagers: Array[Vector3]) -> float:
	var nearest := REACH
	var goal := home
	for p: Vector3 in villagers:
		var d := Vector2(p.x - at.x, p.z - at.z)
		var gap := d.length()
		if gap < 0.3 or gap > nearest:
			continue
		nearest = gap
		goal = home + clampf(angle_difference(home, atan2(d.x, d.y)), -ARC, ARC)
	return goal


## Turns an idle figure a step toward its goal. A figure that is walking or
## working keeps its own facing, and its counter facing is remembered the
## first time (and again whenever it has moved to another tile).
static func attend(figure: CharacterView, villagers: Array[Vector3], delta: float) -> void:
	if figure == null or not figure.is_inside_tree():
		return
	if figure.get_meta("home_tile", Vector2i(-9999, -9999)) != figure.tile:
		figure.set_meta("home_tile", figure.tile)
		figure.set_meta("home_yaw", figure.rotation.y)
	if figure.action != "idle" or figure._speed > 0.05:
		return
	var home: float = figure.get_meta("home_yaw")
	var goal := goal_yaw(home, figure.global_position, villagers)
	var rate := TURN if not is_equal_approx(goal, home) else SETTLE
	figure.rotation.y = lerp_angle(figure.rotation.y, goal, 1.0 - exp(-delta * rate))
