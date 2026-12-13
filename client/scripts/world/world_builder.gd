class_name WorldBuilder
extends Node3D
## Builds the Bellwater scenery: a PBR splat terrain from the shared material
## library, refractive water, wind-blown grass, timber-framed buildings, a
## leaf-card forest and an Atmosphere (sky, sun, moon, fog, rain, night lamps)
## driven by the server clock through set_world. Inside the valley (33x29) and
## Larkcross the ground stays flat at y = 0, except on solid ridge, town wall
## and escarpment rock and the dace pool.

const GRID_MIN := Vector2(-0.5, -0.5)
const GRID_MAX := Vector2(32.5, 28.5)   # DEV-029: Lowmere reaches y = 28
## DEV-035 Larkcross, the open town east of Bracken Rise (world x/z).
const LARK_MIN := Vector2(32.5, -0.5)
const LARK_MAX := Vector2(55.5, 16.5)
## The paved square between the two rows of town buildings.
const TOWN_SQUARE_MIN := Vector2(38.6, 5.7)
const TOWN_SQUARE_MAX := Vector2(49.4, 10.4)
const POND := Vector2(-5.0, 11.0)
## DEV-040: the sluice gate across the race below the watermill, at river tile
## (15, 1), and the height of its cross beam, where the Racehob lies.
const SLUICE := Vector2(15.0, 1.0)
const SLUICE_TOP := 0.12
const MARSH_POOL := Vector2(-4.6, 23.0)   # DEV-029: a reedy pool in the marsh west of Lowmere
## Reedy pools of the marsh, all off the grid: west of Lowmere and south of its fence.
const MARSH_POOLS := [MARSH_POOL, Vector2(4.0, 33.6), Vector2(-2.6, 32.2)]
## A waymark cairn on the hill shoulder beside the mouth of Bellglass Hollow.
const HILL_CAIRN := Vector2(33.2, 17.7)
## DEV-031 Bellglass Hollow: the cave floor (world x/z) under the eastern
## hills, its ceiling height and the hillside cut around it.
const HOLLOW_MIN := Vector2(32.5, 18.5)
const HOLLOW_MAX := Vector2(42.5, 27.5)
const HOLLOW_ROOF := 4.2
const HOLLOW_CLIFF := 5.6
## Lowmere tiles proposed for resources (DEV-030): bog yew, blue shale and bog
## myrtle. Reeds and bedded stones leave them and their corners clear.
const LOWMERE_SITES: Array[Vector2i] = [Vector2i(5, 20), Vector2i(26, 20), Vector2i(6, 26)]
const TERRAIN_MIN := Vector2(-16.0, -14.0)
const TERRAIN_MAX := Vector2(68.0, 44.0)   # DEV-035: past Larkcross to the windmill
const CELL := 0.5
const SPLAT_PER_M := 5.0
## Lanes as [from, to, half width] in world metres (tile centres).
const EARTH_LANES := [
	[Vector2(4, 6), Vector2(10, 6), 0.55], [Vector2(4, 6), Vector2(4, 7.4), 0.5], [Vector2(10, 6), Vector2(10, 7.4), 0.5],
	[Vector2(7, -6), Vector2(7, 13), 0.6], [Vector2(7, 13), Vector2(13, 13), 0.5],
	[Vector2(17, 8), Vector2(17, 11), 0.5], [Vector2(17, 11), Vector2(19, 11), 0.45],
	[Vector2(29, 8), Vector2(29, 3.2), 0.32], [Vector2(-4, 8), Vector2(-4, 9), 0.5],
	# DEV-029: down x = 10 through the escarpment gate (narrow between its posts,
	# as at the Starwell) and across Lowmere by the south bridge on y = 23
	[Vector2(10, 13), Vector2(10, 16.2), 0.5], [Vector2(10, 16.2), Vector2(10, 17.8), 0.28], [Vector2(10, 17.8), Vector2(10, 23), 0.5],
	[Vector2(3, 23), Vector2(28, 23), 0.5], [Vector2(1.6, 23), Vector2(3, 23), 0.32], [Vector2(28, 23), Vector2(33.6, 23), 0.36],   # west, a track that peters out short of the fence; east, into Bellglass Hollow
	[Vector2(44, -1.6), Vector2(44, -7.5), 0.42],   # DEV-035: the Larkcross street goes on north as a hill track
]
## The east road (y = 8) and, in Larkcross, the north-south street (x = 44)
## and the short lane from the square to the tower door.
const COBBLE_ROADS := [[Vector2(-16, 8), Vector2(68, 8), 0.7], [Vector2(44, -1.6), Vector2(44, 16.5), 0.62], [Vector2(41, 10), Vector2(41, 11.3), 0.5]]
## Off-grid landmarks east of Larkcross (DEV-035 moved them out of the town).
const WINDMILL := Vector2(61.0, 2.6)
const EAST_FARM := Vector2(61.5, 13.2)
## Flush star mosaic in the Starwell (walkable, no collision).
const STARWELL_MOSAIC := Vector2(31.0, 3.5)

var noise := FastNoiseLite.new()
var path_tiles := {}
var animated: Array[Dictionary] = []   # {node, axis, speed} spinning parts
var bell: Node3D
var sun: DirectionalLight3D
var atmosphere: Atmosphere
## Fades buildings between the camera and the player.
var occlusion: Occlusion
## DEV-031 Bellglass Hollow: wall, mouth, roof, pillars and glass.
var hollow: Hollow
## Occasional birds, breaching fish and a river punt.
var wildlife: Wildlife
## Meadows, tree belts and mountains beyond the terrain.
var horizon: Horizon
## DEV-040: reeds, threads, basket and night eyes of A Knock in the Millrace.
var millrace: MillraceTrail
## Lantern positions of the street lamps, lit at dusk by Atmosphere.
var lamps: Array[Vector3] = []
var splat: Image
var grass_maps := {}
var grass_clumps := 0
## Building footprints (world x/z rects) that grass and scatter avoid.
var footprints: Array[Rect2] = []
## Solid props outside buildings as (x, z, radius) for clearance checks.
var obstacles: Array[Vector3] = []
## Roof outlines for the minimap: [{rect: Rect2, color: Color}].
var roofs: Array[Dictionary] = []
## Scenery tree trunks (world x/z) and crown radii for the minimap.
var tree_spots: Array[Vector3] = []
## Painted top-down terrain for the HUD minimap, shared by all minimaps.
static var map_texture: Texture2D
static var map_bounds := Rect2()
const MAP_PX_PER_M := 5.0
var _time := 0.0


func build() -> void:
	noise.seed = 1207
	noise.frequency = 0.07
	noise.fractal_octaves = 3
	_define_paths()
	_build_terrain()
	horizon = Horizon.new()
	add_child(horizon)
	horizon.build(height_at, TERRAIN_MIN, TERRAIN_MAX, CELL)
	_build_water()
	occlusion = Occlusion.new()
	occlusion.name = "Occlusion"
	add_child(occlusion)
	occlusion.foliage = [Forest.leaf_material(), ResourceNodeView.Nature.canopy_material()]
	_build_cottages()
	Buildings.bridge(self, Vector3(Grid.BRIDGE.x, 0, Grid.BRIDGE.y))
	Buildings.bridge(self, Vector3(Grid.SOUTH_BRIDGE.x, 0, Grid.SOUTH_BRIDGE.y), "SouthBridge")   # DEV-029: Lowmere crossing
	_build_border()
	_build_ridge()
	_build_escarpment()
	_build_lowmere()
	hollow = Hollow.new()   # DEV-031
	add_child(hollow)
	hollow.build(obstacles, noise, occlusion)
	_build_larkcross()   # DEV-035: before the forest, which keeps clear of it
	_build_beyond()
	_build_ground_detail()
	_paint_map()
	_build_environment()   # last: night lamps come from the square props
	wildlife = Wildlife.new()
	add_child(wildlife)
	wildlife.build(height_at)


func _process(delta: float) -> void:
	if hollow != null:
		hollow.set_inside(_villager_in_hollow())
		hollow.set_lights(atmosphere == null or atmosphere.lamps_enabled)
	_time += delta
	if wildlife != null and atmosphere != null:
		wildlife.set_conditions(atmosphere.night, atmosphere.weather)
	for a in animated:
		(a.node as Node3D).rotate_object_local(a.axis, a.speed * delta)
	if bell != null:
		bell.rotation.x = sin(_time * 1.4) * 0.12
	if town_bell != null:
		town_bell.rotation.x = sin(_time * 1.1 + 1.3) * 0.08
	if not south_gate_leaves.is_empty():
		_swing_south_gate(delta)
	if not gate_leaves.is_empty():
		_swing_gate(delta)
	if mist_material != null and _mist_now != _mist_target:
		_mist_now = move_toward(_mist_now, _mist_target, delta * 0.01)   # about 15 s between weathers
		mist_material.set_shader_parameter("density", _mist_now)


# --- Height field ------------------------------------------------------------

func height_at(x: float, z: float) -> float:
	if x > HOLLOW_MIN.x and x < HOLLOW_MAX.x and z > HOLLOW_MIN.y and z < HOLLOW_MAX.y:
		return _hollow_rock_lift(x, z)   # DEV-031: a flat cave floor and its wall
	var d := play_dist(x, z)
	var h := 0.0
	var pool := _marsh_pool_dist(x, z) if z > 17.5 and x < 9.5 else INF   # every pool is over 5.5 m away outside
	if d > 0.0:
		var n := (noise.get_noise_2d(x, z) + 1.0) * 0.5
		h = d * 0.04 + smoothstep(3.0, 13.0, d) * (0.6 + n * 3.8)
		if z > Grid.ESCARPMENT_Y:
			h *= lerpf(0.3, 1.45, smoothstep(10.0, 21.0, x))   # Lowmere: marsh lowland west, rocky hills east
		if z < GRID_MIN.y and z > -8.0 and x > 0.0 and x < 20.0:
			h *= 0.12 + smoothstep(-6.5, -9.5, z) * 0.88   # northern square
		var pd := Vector2(x, z).distance_to(POND)
		h *= smoothstep(2.4, 5.0, pd)
		h *= smoothstep(2.4, 5.0, pool)
		var dh := _rect_dist(x, z, HOLLOW_MIN, HOLLOW_MAX)
		if dh < 9.0:   # the hill the hollow is cut into: sheer close to it, easing out
			h = maxf(h, HOLLOW_CLIFF * smoothstep(0.0, 0.7, dh) * (1.0 - smoothstep(3.0, 9.0, dh)) * smoothstep(0.0, 1.2, d))
		h *= smoothstep(0.6, 3.0, absf(z - 8.0)) * 0.85 + 0.15 if x > LARK_MAX.x and x < LARK_MAX.x + 7.0 else 1.0   # the east road climbs gently
	var rd := absf(x - Grid.RIVER_X)
	if d > 0.0:
		h *= smoothstep(0.9, 3.5, rd)
	h -= 0.55 * (1.0 - smoothstep(0.4, 0.8, rd))
	var pond_d := Vector2(x, z).distance_to(POND)
	h -= 0.5 * (1.0 - smoothstep(1.8, 2.7, pond_d))
	h -= 0.5 * (1.0 - smoothstep(1.8, 2.7, pool))
	if d == 0.0:
		h += _ridge_lift(x, z) + _escarpment_lift(x, z)
		h -= 0.32 * (1.0 - smoothstep(0.12, 0.46, Vector2(x, z).distance_to(Vector2(Grid.EAST_POND))))
	return h


## How far a point lies outside the play area: the valley or Larkcross
## (DEV-035). Zero on the grid, where the ground stays flat.
func play_dist(x: float, z: float) -> float:
	return minf(_rect_dist(x, z, GRID_MIN, GRID_MAX), _rect_dist(x, z, LARK_MIN, LARK_MAX))


## Distance to the nearest marsh pool centre. Callers look within 5 m; height_at
## only asks inside Lowmere's west, where the pools are.
func _marsh_pool_dist(x: float, z: float) -> float:
	var best := INF
	for c: Vector2 in MARSH_POOLS:
		best = minf(best, Vector2(x, z).distance_to(c))
	return best


## No terrain stands higher than this (test_world checks it), so a ray may
## skip the open air above it.
const RAY_TOP := 10.0
## No roof, tower or windmill stands higher than this (test_world checks it).
const SIGHT_TOP := 14.0

## Distance along a ray to where it first meets the terrain (the escarpment
## and ridge banks included), or INF within reach. Picking uses it so nothing
## is chosen through the ground: a tree beyond a bank is out of sight.
func ray_ground(origin: Vector3, dir: Vector3, reach: float = 70.0) -> float:
	return _march(origin, dir, reach, false)


## Distance along a ray to the first thing that hides what lies beyond it:
## the terrain, the drystone ridge wall, or a building that is not faded for
## the camera. Hover and clicks use it, so a monster, trader or tree behind a
## wall or cottage is out of reach just as it is out of sight.
func ray_sight(origin: Vector3, dir: Vector3, reach: float = 70.0) -> float:
	return _march(origin, dir, reach, true)


## How far the camera may sit from its focus toward `eye` before the ground,
## a hillside, the hollow wall or its drawn roof is in the way (with 0.3 m of
## clearance over the ground). CameraRig pulls in to it, like a spring arm,
## so the view inside Bellglass Hollow never shows only the back of a rock.
func camera_reach(focus: Vector3, eye: Vector3) -> float:
	const STEP := 0.2
	const CLEARANCE := 0.3
	var reach := focus.distance_to(eye)
	if reach < 1e-3:
		return reach
	var dir := (eye - focus) / reach
	var roof := hollow != null and hollow.roof_shown()
	var cave := Rect2(Hollow.ROOF_MIN, Hollow.ROOF_MAX - Hollow.ROOF_MIN)
	var t := STEP
	while t < reach + STEP:
		var p := focus + dir * minf(t, reach)
		if p.y < height_at(p.x, p.z) + CLEARANCE:
			return t - STEP
		if roof and p.y > HOLLOW_ROOF - 0.3 and p.y < HOLLOW_CLIFF + 1.1 and cave.has_point(Vector2(p.x, p.z)):
			return t - STEP
		if _in_hollow_wall(p):
			return t - STEP
		t += STEP
	return INF


## Inside the rock masses of the x = 33 wall (wider than its terrain lift),
## except through the open arch of the mouth.
func _in_hollow_wall(p: Vector3) -> bool:
	if absf(p.x - Grid.HOLLOW.position.x) > 0.6 or p.z < Hollow.ROOF_MIN.y or p.z > Hollow.ROOF_MAX.y or p.y > HOLLOW_CLIFF + 0.4:
		return false
	return absf(p.z - Grid.HOLLOW_GATE.y) > 0.45 or p.y > 3.0


func _march(origin: Vector3, dir: Vector3, reach: float, scenery: bool) -> float:
	const STEP := 0.35   # finer than the banks and the wall are wide
	var t := 0.0
	var top := SIGHT_TOP if scenery else RAY_TOP
	if dir.y < 0.0 and origin.y > top:
		t = (origin.y - top) / -dir.y   # skip the open air above all ground and roofs
	var roofs: Array = _roofs_along(origin, dir, reach) if scenery else []
	var prev := t
	while t < reach:
		t += STEP
		var p := origin + dir * t
		if dir.y >= 0.0 and p.y > top:
			return INF   # climbing into open sky
		if _blocks(p, t, scenery, roofs):
			var lo := prev
			var hi := t
			for i in 6:
				var mid := (lo + hi) * 0.5
				if _blocks(origin + dir * mid, mid, scenery, roofs):
					hi = mid
				else:
					lo = mid
			return hi
		prev = t
	return INF


## Unfaded buildings the ray crosses, as [rect, top, t_in, t_out, column], plus the
## ridge wall's rows as [Rect2(), 0, t_in, t_out] (an empty rect marks it).
func _roofs_along(origin: Vector3, dir: Vector3, reach: float) -> Array:
	var out: Array = []
	var ridge := Rect2(Grid.RIDGE_X - 0.5, -0.5, Grid.LARKCROSS.position.x + 1 - Grid.RIDGE_X, Grid.RIDGE_Y + 1.0)   # with the town wall at x = 33
	var span := _ray_span(origin, dir, reach, ridge)
	if span.x <= span.y:
		out.append([Rect2(), 0.0, span.x, span.y])
	if hollow != null and hollow.roof_shown():   # the hollow's roof, while drawn, as [rect, -1, t_in, t_out]
		var cave := Rect2(Hollow.ROOF_MIN, Hollow.ROOF_MAX - Hollow.ROOF_MIN)
		span = _ray_span(origin, dir, reach, cave)
		if span.x <= span.y:
			out.append([cave, -1.0, span.x, span.y])
	if occlusion == null:
		return out
	for e: Dictionary in occlusion.entries:
		if e.target != 0.0:
			continue
		span = _ray_span(origin, dir, reach, e.rect)
		if span.x <= span.y:
			out.append([e.rect, e.top, span.x, span.y, e.get("column", false)])
	return out


## The stretch of the ray (as distances) over a ground rect, from a slab
## test in x and z. Empty when x > y.
static func _ray_span(origin: Vector3, dir: Vector3, reach: float, rect: Rect2) -> Vector2:
	var lo := 0.0
	var hi := reach
	for axis in 2:
		var o := origin.x if axis == 0 else origin.z
		var d := dir.x if axis == 0 else dir.z
		var a := rect.position.x if axis == 0 else rect.position.y
		var b := rect.end.x if axis == 0 else rect.end.y
		if absf(d) < 1e-6:
			if o < a or o > b:
				return Vector2(1, 0)
			continue
		var t0 := (a - o) / d
		var t1 := (b - o) / d
		lo = maxf(lo, minf(t0, t1))
		hi = minf(hi, maxf(t0, t1))
	return Vector2(lo - 0.01, hi + 0.01)


func _blocks(p: Vector3, t: float, scenery: bool, roofs: Array) -> bool:
	var ground := height_at(p.x, p.z)
	if p.y <= ground:
		return true
	if not scenery:
		return false
	for r: Array in roofs:
		if t < r[2] or t > r[3]:
			continue
		if r[1] == 0.0:
			if p.y <= ground + WALL_HEIGHT and _in_ridge_wall(p.x, p.z):
				return true
		elif r[1] < 0.0:
			if p.y > HOLLOW_ROOF - 0.3 and p.y < HOLLOW_CLIFF + 1.1:
				return true
		elif r[4]:   # a hollow pillar: solid from the floor to its top
			if p.y < r[1] and (r[0] as Rect2).grow(-Occlusion.COLUMN_INSET).has_point(Vector2(p.x, p.z)):
				return true
		elif _in_building(r[0], r[1], p):
			return true
	return false


## Inside a building's outline: walls inset EAVE_OVERHANG from its roof rect
## up to EAVE_SHARE of its top, then a roof rising to the top at the middle.
## The open space under the eaves, beside the walls, does not hide anything.
func _in_building(rect: Rect2, top: float, p: Vector3) -> bool:
	const EAVE_SHARE := 0.6
	const EAVE_OVERHANG := 0.38   # roof rect = walls + 0.76 (WorldBuilder._house)
	var at := Vector2(p.x, p.z)
	if p.y >= top or not rect.has_point(at):
		return false
	var c := rect.get_center()
	var edge := maxf(absf(p.x - c.x) / (rect.size.x * 0.5), absf(p.z - c.y) / (rect.size.y * 0.5))
	var line := lerpf(top, top * EAVE_SHARE, edge)
	if p.y >= line:
		return false
	return rect.grow(-EAVE_OVERHANG).has_point(at) or p.y > top * EAVE_SHARE - 0.25   # walls, or the roof slab over the eaves


## Inside the drystone wall on the ridge: along x = RIDGE_X down to the
## corner and along y = RIDGE_Y beside the gate, WALL_HALF either side.
func _in_ridge_wall(x: float, z: float) -> bool:
	var t := Vector2i(roundi(x), roundi(z))
	if not _banked(t):
		return false
	if t.x == Grid.LARKCROSS.position.x:   # DEV-035: the town wall
		return absf(x - t.x) < WALL_HALF
	return (t.x == Grid.RIDGE_X and absf(x - t.x) < WALL_HALF) or (t.y == Grid.RIDGE_Y and absf(z - t.y) < WALL_HALF)


## Raised rock under the permanent ridge wall. It runs on unbroken between
## neighbouring ridge cells and falls to zero at every other cell edge, so
## the walkable neighbours (and the gate) stay flat.
func _ridge_lift(x: float, z: float) -> float:
	var t := Vector2i(roundi(x), roundi(z))
	if not _banked(t):
		return 0.0
	var ix := 0.5 - absf(x - t.x)
	var iz := 0.5 - absf(z - t.y)
	if _banked(t + Vector2i(roundi(signf(x - t.x)), 0)):
		ix = 0.5
	if _banked(t + Vector2i(0, roundi(signf(z - t.y)))):
		iz = 0.5
	return 0.9 * smoothstep(0.0, 0.4, minf(ix, iz))


## A drystone tile on its bank: the ridge, or the Larkcross town wall down
## x = 33 that carries it on to the fence (DEV-035).
static func _banked(t: Vector2i) -> bool:
	return Grid.is_ridge(t) or (t.x == Grid.LARKCROSS.position.x and Grid.is_town_block(t))


## DEV-031: the rock wall of Bellglass Hollow down x = 33, as tall as the
## hillside around it, unbroken along the column and into the hill at both
## ends, falling to the floor at its walkable sides and at the mouth.
func _hollow_rock_lift(x: float, z: float) -> float:
	var t := Vector2i(roundi(x), roundi(z))
	if t.x != Grid.HOLLOW.position.x or not Grid.is_hollow_rock(t):
		return 0.0
	var ix := 0.5 - absf(x - t.x)
	var iz := 0.5 - absf(z - t.y)
	var along := t + Vector2i(0, roundi(signf(z - t.y)))
	if Grid.is_hollow_rock(along) or not Grid.in_bounds(along):
		iz = 0.5
	var crag := (noise.get_noise_2d(x * 2.2 + 50.0, z * 2.2) + 1.0) * 0.5
	return HOLLOW_CLIFF * (0.86 + 0.14 * crag) * smoothstep(0.0, 0.42, minf(ix, iz))


## DEV-029: the escarpment bank along y = 17. Higher and craggier than the
## ridge, unbroken from cell to cell along the row, and falling to zero at
## both row edges, the south gate and the river gorge, so every walkable
## neighbour stays flat.
func _escarpment_lift(x: float, z: float) -> float:
	var t := Vector2i(roundi(x), roundi(z))
	if not Grid.is_escarpment(t):
		return 0.0
	var ix := 0.5 - absf(x - t.x)
	var iz := 0.5 - absf(z - t.y)
	if Grid.is_escarpment(t + Vector2i(roundi(signf(x - t.x)), 0)):
		ix = 0.5
	var crag := (noise.get_noise_2d(x * 2.6, z * 2.6) + 1.0) * 0.5
	return (1.0 + 0.7 * crag) * smoothstep(0.0, 0.42, minf(ix, iz))


## DEV-029 Lowmere ground south of the escarpment, as (wet, earth, rock):
## patches of soft wet peat in the western marsh and bare rock among the
## eastern hills, thinning toward the escarpment and never on a lane.
func _lowmere_ground(x: float, z: float, lane: float) -> Vector3:
	var south := smoothstep(Grid.ESCARPMENT_Y + 0.6, Grid.ESCARPMENT_Y + 2.2, z) * (1.0 - lane)
	if south <= 0.0:
		return Vector3.ZERO
	var patch := smoothstep(0.05, 0.45, noise.get_noise_2d(x * 0.42 + 40.0, z * 0.42))
	var east := smoothstep(Grid.RIVER_X - 1.0, Grid.RIVER_X + 3.0, x)
	var marsh := patch * (1.0 - east) * south
	var crop := smoothstep(0.05, 0.4, noise.get_noise_2d(x * 0.5 - 30.0, z * 0.5))   # stony patches in turf, east
	var stone := crop * east * south
	return Vector3(marsh * 0.62, marsh * 0.4 + stone * 0.22, stone * 0.55)


# --- Paths -------------------------------------------------------------------

func _define_paths() -> void:
	var segs := [
		[Vector2i(-7, 8), Vector2i(55, 8)], [Vector2i(44, 0), Vector2i(44, 16)], [Vector2i(41, 9), Vector2i(41, 11)],   # DEV-035 Larkcross
		[Vector2i(4, 6), Vector2i(10, 6)], [Vector2i(4, 6), Vector2i(4, 7)], [Vector2i(10, 6), Vector2i(10, 7)],
		[Vector2i(7, -6), Vector2i(7, 13)], [Vector2i(7, 13), Vector2i(13, 13)],
		[Vector2i(17, 8), Vector2i(17, 11)], [Vector2i(18, 11), Vector2i(19, 11)],
		[Vector2i(29, 3), Vector2i(29, 8)], [Vector2i(-4, 8), Vector2i(-4, 9)],
		[Vector2i(10, 13), Vector2i(10, 23)], [Vector2i(2, 23), Vector2i(30, 23)],
	]
	for s in segs:
		var a: Vector2i = s[0]
		var b: Vector2i = s[1]
		for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
			for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
				path_tiles[Vector2i(x, y)] = true
	for x in range(4, 15):
		for y in range(-6, -1):
			path_tiles[Vector2i(x, y)] = true   # bell square
	for x in range(39, 50):
		for y in range(6, 11):
			path_tiles[Vector2i(x, y)] = true   # Larkcross square


func is_path(x: float, z: float) -> bool:
	return path_tiles.has(Vector2i(roundi(x), roundi(z)))


# --- Sky, light, atmosphere --------------------------------------------------

func _build_environment() -> void:
	atmosphere = Atmosphere.new()
	add_child(atmosphere)
	atmosphere.build(lamps)
	sun = atmosphere.sun


## Applies the server's shared clock and weather (state.world) to the sky,
## sun, moon, fog, rain and night lamps. Safe to call with every snapshot.
func set_world(world: Dictionary) -> void:
	if atmosphere != null:
		atmosphere.set_world(world)
	if town_belfry != null and world.has("minute"):
		Buildings.set_clock(town_belfry, float(world.minute))   # the Larkcross clocks keep server time
	set_mist_weather(str(world.get("weather", "clear")))
	if millrace != null and world.has("minute"):
		millrace.set_minute(float(world.minute))


## Eases the marsh mist toward the density for the server's weather; the
## first call (at build) sets it at once.
func set_mist_weather(weather: String) -> void:
	_mist_target = float(MIST_DENSITY.get(weather, MIST_DENSITY.clear))
	if _mist_now < 0.0 and mist_material != null:
		_mist_now = _mist_target
		mist_material.set_shader_parameter("density", _mist_now)


# --- Terrain -----------------------------------------------------------------

## Smooth heightfield with one PBR splat shader. Inside the play grid the
## ground stays at y = 0 so it matches the server's walkable tiles exactly.
func _build_terrain() -> void:
	var nx := int((TERRAIN_MAX.x - TERRAIN_MIN.x) / CELL)
	var nz := int((TERRAIN_MAX.y - TERRAIN_MIN.y) / CELL)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	verts.resize((nx + 1) * (nz + 1))
	normals.resize(verts.size())
	uvs.resize(verts.size())
	for iz in nz + 1:
		for ix in nx + 1:
			var x := TERRAIN_MIN.x + ix * CELL
			var z := TERRAIN_MIN.y + iz * CELL
			var i := iz * (nx + 1) + ix
			verts[i] = Vector3(x, height_at(x, z), z)
			var e := 0.25
			var dx := height_at(x + e, z) - height_at(x - e, z)
			var dz := height_at(x, z + e) - height_at(x, z - e)
			normals[i] = Vector3(-dx, 2.0 * e, -dz).normalized()
			uvs[i] = Vector2(x, z)
	for iz in nz:
		for ix in nx:
			var a := iz * (nx + 1) + ix
			var b := a + 1
			var c := a + nx + 1
			var d := c + 1
			idx.append_array([a, b, d, a, d, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = mesh
	mi.material_override = _terrain_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	add_child(mi)


func _terrain_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/terrain.gdshader")
	for key in ["grass", "earth", "cobble", "rock"]:
		var maps := Pbr.maps(key)
		m.set_shader_parameter(key + "_albedo", maps.albedo)
		m.set_shader_parameter(key + "_normal", maps.normal)
		m.set_shader_parameter(key + "_rough", maps.roughness)
		m.set_shader_parameter(key + "_scale", maps.scale)
	grass_maps = Pbr.maps("grass")
	_paint_splat()
	m.set_shader_parameter("splat", ImageTexture.create_from_image(splat))
	m.set_shader_parameter("splat_rect", Vector4(TERRAIN_MIN.x, TERRAIN_MIN.y, TERRAIN_MAX.x - TERRAIN_MIN.x, TERRAIN_MAX.y - TERRAIN_MIN.y))
	var macro := NoiseTexture2D.new()
	macro.width = 256
	macro.height = 256
	macro.seamless = true
	macro.generate_mipmaps = true
	var mn := FastNoiseLite.new()
	mn.seed = 77
	mn.frequency = 0.02
	mn.fractal_octaves = 4
	macro.noise = mn
	m.set_shader_parameter("macro", macro)
	return m


## Paints earth lanes, the cobbled road and square, wet banks and a few
## trodden patches into an RGBA weight image (r earth, g cobble, b rock, a wet).
func _paint_splat() -> void:
	var w := int((TERRAIN_MAX.x - TERRAIN_MIN.x) * SPLAT_PER_M)
	var h := int((TERRAIN_MAX.y - TERRAIN_MIN.y) * SPLAT_PER_M)
	splat = Image.create(w, h, false, Image.FORMAT_RGBA8)
	var edge := FastNoiseLite.new()
	edge.seed = 31
	edge.frequency = 0.9
	edge.fractal_octaves = 2
	# Only lanes whose box reaches a row, and then a pixel, are evaluated there.
	var earth_boxes := _lane_boxes(EARTH_LANES, 0.22)
	var cobble_boxes := _lane_boxes(COBBLE_ROADS, 0.11)
	for py in h:
		var rz := TERRAIN_MIN.y + (py + 0.5) / SPLAT_PER_M
		var row_earth := earth_boxes.filter(func(s: Array) -> bool: return rz >= (s[3] as Rect2).position.y and rz <= (s[3] as Rect2).end.y)
		var row_cobble := cobble_boxes.filter(func(s: Array) -> bool: return rz >= (s[3] as Rect2).position.y and rz <= (s[3] as Rect2).end.y)
		for px in w:
			var x := TERRAIN_MIN.x + (px + 0.5) / SPLAT_PER_M
			var z := rz
			var wobble := edge.get_noise_2d(x, z) * 0.22
			var earth := 0.0
			for s: Array in row_earth:
				if x >= (s[3] as Rect2).position.x and x <= (s[3] as Rect2).end.x:
					earth = maxf(earth, _band(x, z, s[0], s[1], s[2] + wobble))
			var lane := earth
			var cobble := 0.0
			for s: Array in row_cobble:
				if x >= (s[3] as Rect2).position.x and x <= (s[3] as Rect2).end.x:
					cobble = maxf(cobble, _band(x, z, s[0], s[1], s[2] + wobble * 0.5))
			if x > 3.6 and x < 14.4 and z > -6.4 and z < -1.6:
				cobble = maxf(cobble, 1.0 - smoothstep(-0.2, 0.3, _rect_signed(x, z, Vector2(4.0, -6.0), Vector2(14.0, -2.0)) + wobble))
			if x > TOWN_SQUARE_MIN.x - 0.4 and x < TOWN_SQUARE_MAX.x + 0.4 and z > TOWN_SQUARE_MIN.y - 0.4 and z < TOWN_SQUARE_MAX.y + 0.4:
				cobble = maxf(cobble, 1.0 - smoothstep(-0.2, 0.2, _rect_signed(x, z, TOWN_SQUARE_MIN, TOWN_SQUARE_MAX) + wobble * 0.5))   # DEV-035 Larkcross square
			# trodden dirt where the road meets the cobbles and around doors
			earth = maxf(earth, cobble * 0.35)
			var rd := absf(x - Grid.RIVER_X)
			var pond := minf(Vector2(x, z).distance_to(POND), _marsh_pool_dist(x, z))
			var wet := maxf(1.0 - smoothstep(0.75, 1.25 + wobble, rd), 1.0 - smoothstep(2.4, 2.9 + wobble, pond))
			if Grid.is_bridge(Vector2i(roundi(x), roundi(z))):
				wet *= 0.4
			var bank := maxf(1.0 - smoothstep(0.9, 1.6 + wobble, rd), 1.0 - smoothstep(2.6, 3.3, pond))
			earth = maxf(earth, bank * 0.65)
			var rock := (1.0 - smoothstep(0.0, 0.6, rd)) * 0.8
			rock = maxf(rock, smoothstep(0.08, 0.7, _escarpment_lift(x, z)))   # bare rock on the escarpment bank
			if z > Grid.ESCARPMENT_Y + 0.6:
				var low := _lowmere_ground(x, z, maxf(lane, cobble))
				wet = maxf(wet, low.x)
				earth = maxf(earth, low.y)
				rock = maxf(rock, low.z)
			if _rect_dist(x, z, HOLLOW_MIN, HOLLOW_MAX) < 0.05 + wobble * 0.2:
				rock = 1.0   # DEV-031: bare stone underfoot in Bellglass Hollow
				wet = 0.0
			cobble = minf(cobble, 1.0 - rock)
			earth = minf(earth, 1.0 - cobble - rock)
			splat.set_pixel(px, py, Color(clampf(earth, 0.0, 1.0), clampf(cobble, 0.0, 1.0), clampf(rock, 0.0, 1.0), clampf(wet, 0.0, 1.0)))


## Lanes as [from, to, half width, box]: the box holds every point a band
## of that half width (plus wobble) can paint, so other points may skip it.
static func _lane_boxes(lanes: Array, wobble: float) -> Array:
	var out := []
	for s: Array in lanes:
		var reach: float = s[2] + wobble + 0.2   # _band fades out 0.18 past its half width
		var box := Rect2(s[0], Vector2.ZERO).expand(s[1]).grow(reach)
		out.append([s[0], s[1], s[2], box])
	return out


func _band(x: float, z: float, a: Vector2, b: Vector2, half_width: float) -> float:
	var p := Vector2(x, z)
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	var d := p.distance_to(a + ab * t)
	return 1.0 - smoothstep(half_width - 0.18, half_width + 0.18, d)


func _rect_dist(x: float, z: float, lo: Vector2, hi: Vector2) -> float:
	var dx := maxf(maxf(lo.x - x, x - hi.x), 0.0)
	var dz := maxf(maxf(lo.y - z, z - hi.y), 0.0)
	return sqrt(dx * dx + dz * dz)


## Signed distance to a rect: negative inside, by the distance to its edge.
func _rect_signed(x: float, z: float, lo: Vector2, hi: Vector2) -> float:
	var outside := _rect_dist(x, z, lo, hi)
	return outside if outside > 0.0 else -minf(minf(x - lo.x, hi.x - x), minf(z - lo.y, hi.y - z))


## 0..1 how much a point lies on a road or lane (paint edges excluded).
## The market square counts only when include_square is set: stalls and the
## well may stand in it, but never on the lanes that cross it.
func lane_weight(x: float, z: float, include_square: bool = true) -> float:
	var best := 0.0
	for s in EARTH_LANES + COBBLE_ROADS:
		best = maxf(best, _band(x, z, s[0], s[1], s[2]))
	if include_square and x > 3.6 and x < 14.4 and z > -6.4 and z < -1.6:
		best = maxf(best, 1.0 - smoothstep(-0.2, 0.3, _rect_signed(x, z, Vector2(4.0, -6.0), Vector2(14.0, -2.0))))
	if include_square and _rect_dist(x, z, TOWN_SQUARE_MIN, TOWN_SQUARE_MAX) < 0.3:
		best = maxf(best, 1.0 - smoothstep(-0.2, 0.2, _rect_signed(x, z, TOWN_SQUARE_MIN, TOWN_SQUARE_MAX)))
	return best


## Splat weights at a world point (for placement of grass and props).
func ground_at(x: float, z: float) -> Color:
	var px := clampi(int((x - TERRAIN_MIN.x) * SPLAT_PER_M), 0, splat.get_width() - 1)
	var py := clampi(int((z - TERRAIN_MIN.y) * SPLAT_PER_M), 0, splat.get_height() - 1)
	return splat.get_pixel(px, py)


# --- Water -------------------------------------------------------------------

func _build_water() -> void:
	var water := Palette.water()
	var river := PlaneMesh.new()
	river.size = Vector2(2.6, TERRAIN_MAX.y - TERRAIN_MIN.y)
	river.subdivide_width = 6
	river.subdivide_depth = int((TERRAIN_MAX.y - TERRAIN_MIN.y) * 3.6)
	var mi := Palette.mesh_instance(river, water, self, false)
	mi.name = "River"
	mi.position = Vector3(Grid.RIVER_X, -0.13, (TERRAIN_MAX.y + TERRAIN_MIN.y) * 0.5)
	var pond := PlaneMesh.new()
	pond.size = Vector2(6.0, 6.0)
	pond.subdivide_width = 24
	pond.subdivide_depth = 24
	var pm := Palette.mesh_instance(pond, water, self, false)
	pm.name = "Pond"
	pm.position = Vector3(POND.x, -0.13, POND.y)
	for i in MARSH_POOLS.size():
		var marsh := Palette.mesh_instance(pond, water, self, false)
		marsh.name = "MarshPool" if i == 0 else "MarshPool%d" % i
		marsh.position = Vector3(MARSH_POOLS[i].x, -0.13, MARSH_POOLS[i].y)
	# Reeds around the pond, lily pads and a timber jetty.
	var b := Pbr.Batch.new()
	var r := RandomNumberGenerator.new()
	r.seed = 61
	_ring_reeds(b, POND, 70, r)
	var pad := Pbr.plain(Color("3f6a32"), 0.45)
	for i in 9:
		var a := r.randf() * TAU
		var p := POND + Vector2(cos(a), sin(a)) * r.randf_range(0.6, 1.8)
		b.cylinder(0.17, 0.17, 0.008, Vector3(p.x, -0.12, p.y), pad, Vector3.ZERO, 14)
	var deck := Pbr.material("timber", Color("b9a48c"))
	for i in 7:
		b.box(Vector3(1.0, 0.05, 0.2), Vector3(-2.9, 0.08, 9.4 + i * 0.22), deck, Vector3(0, r.randf_range(-2, 2), 0))
	for sx in [-1, 1]:
		for sz in [0, 1]:
			b.cylinder(0.06, 0.06, 0.9, Vector3(-2.9 + sx * 0.45, -0.25, 9.35 + sz * 1.3), Pbr.material("bark"), Vector3.ZERO, 8)
	for c: Vector2 in MARSH_POOLS:
		_ring_reeds(b, c, 90, r)
	b.commit(self, "Pond")
	_build_sluice()
	millrace = MillraceTrail.new()
	add_child(millrace)
	millrace.build(height_at)


## A small sluice across the race: two wet oak posts standing in the water, a
## cross beam and a gate board hanging into the current on the downstream side.
## All of it stays inside the river tile, so the banks at (14, 1) and (16, 1)
## stay clear for walking and for a challenge from either side.
func _build_sluice() -> void:
	var b := Pbr.Batch.new()
	var oak := Pbr.material("timber", Color("8a6f52"))
	var wet := Pbr.material("timber", Color("564536"))
	for sx: float in [-0.42, 0.42]:
		b.box(Vector3(0.11, 0.9, 0.11), Vector3(SLUICE.x + sx, SLUICE_TOP - 0.45, SLUICE.y), wet)
	b.box(Vector3(0.95, 0.09, 0.15), Vector3(SLUICE.x, SLUICE_TOP - 0.045, SLUICE.y), oak)
	b.box(Vector3(0.72, 0.36, 0.04), Vector3(SLUICE.x, SLUICE_TOP - 0.3, SLUICE.y + 0.1), wet, Vector3(-6, 0, 0))
	b.commit(self, "Sluice")


## Reeds standing round a pool's bank.
func _ring_reeds(b: Pbr.Batch, center: Vector2, count: int, r: RandomNumberGenerator) -> void:
	var reed := Pbr.plain(Color("6f7f45"), 0.7)
	for i in count:
		var a := r.randf() * TAU
		var p := center + Vector2(cos(a), sin(a)) * r.randf_range(2.05, 2.7)
		var tall := r.randf_range(0.7, 1.3)
		var lean := Vector3(r.randf_range(-6, 6), r.randf() * 360.0, r.randf_range(-6, 6))
		b.cylinder(0.008, 0.003, tall, Vector3(p.x, height_at(p.x, p.y) + tall * 0.5 - 0.05, p.y), reed, lean, 4)


# --- Paths, cottages, fence ---------------------------------------------------

func _build_cottages() -> void:
	# The two contract houses fill tiles x3..5 and x9..11 over y3..5; doors face the lane at y=6.
	# No yard clutter: every tile around them is walkable.
	_house(Vector3(4, 0, 4), 0.0, {"name": "CottageWest", "plaster": Color("eee5d2"), "shutter": Color("56786f"), "clutter": false})
	_house(Vector3(10, 0, 4), 0.0, {"name": "CottageEast", "plaster": Color("e9d8b9"), "shutter": Color("8a4b3a"), "roof": Color(0.8, 0.84, 0.9), "cupola": true, "clutter": false})


## Places a cottage and records its footprint so grass and scatter avoid it.
func _house(pos: Vector3, yaw: float, o: Dictionary) -> Node3D:
	var root := Buildings.cottage(self, pos, yaw, o)
	var w: float = o.get("w", 2.9) + 0.6
	var d: float = o.get("d", 2.9) + 1.4
	var size := Vector2(w, d) if absf(fmod(yaw, 180.0)) < 45.0 else Vector2(d, w)
	footprints.append(Rect2(Vector2(pos.x, pos.z) - size * 0.5, size))
	var rw: float = o.get("w", 2.9) + 0.76
	var rd: float = o.get("d", 2.9) + 0.76 + (0.44 if o.get("storeys", 1) > 1 else 0.0)
	var rsize := Vector2(rw, rd) if absf(fmod(yaw, 180.0)) < 45.0 else Vector2(rd, rw)
	roofs.append({"rect": Rect2(Vector2(pos.x, pos.z) - rsize * 0.5, rsize), "color": (o.get("roof", Color(0.9, 0.92, 0.96)) as Color) * Color(0.42, 0.45, 0.5)})
	var storeys: int = o.get("storeys", 1)
	var ridge := 0.3 + 2.35 + (storeys - 1) * 2.2 + (float(o.get("d", 2.9)) * 0.5 + 0.3) * tan(deg_to_rad(float(o.get("pitch", 47.0))))
	occlusion.add(root, Rect2(Vector2(pos.x, pos.z) - rsize * 0.5, rsize), pos.y + ridge)
	return root


func _build_border() -> void:
	var b := Pbr.Batch.new()
	var mats := Buildings._m()
	var e := 0.75
	var x0 := -e
	var x1 := Grid.VALLEY_WIDTH - 1 + e
	var z0 := -e
	var z1 := Grid.HEIGHT - 1 + e
	var lx1 := Grid.LARKCROSS.end.x - 1 + e
	var lz1 := Grid.LARKCROSS.end.y - 1 + e
	var runs := [
		# the north edge has gaps for the lane at x=7 and the river; Lowmere's south
		# edge only for the river (the escarpment divides the village from Lowmere)
		[Vector3(x0, 0, z0), Vector3(6.3, 0, z0)], [Vector3(7.7, 0, z0), Vector3(14.0, 0, z0)], [Vector3(16.0, 0, z0), Vector3(x1, 0, z0)],
		[Vector3(x0, 0, z1), Vector3(14.0, 0, z1)], [Vector3(16.0, 0, z1), Vector3(x1, 0, z1)],
		# west and east edges with gaps for the road at y=8
		[Vector3(x0, 0, z0), Vector3(x0, 0, 7.2)], [Vector3(x0, 0, 8.8), Vector3(x0, 0, z1)],
		# DEV-035: no east fence any more. Bracken Rise opens into Larkcross, whose
		# outer edge is fenced instead: along the north (a gap where the street
		# goes on as a hill track), the east (a gap for the road) and the south,
		# below the hill Bellglass Hollow is cut into (DEV-031).
		[Vector3(x1, 0, z0), Vector3(Grid.TOWN_STREET_X - 0.7, 0, z0)], [Vector3(Grid.TOWN_STREET_X + 0.7, 0, z0), Vector3(lx1, 0, z0)],
		[Vector3(lx1, 0, z0), Vector3(lx1, 0, 7.2)], [Vector3(lx1, 0, 8.8), Vector3(lx1, 0, lz1)],
		[Vector3(x1, 0, lz1), Vector3(lx1, 0, lz1)],
	]
	for r in runs:
		Buildings.fence(b, mats, r[0], r[1], height_at)
	# masonry gate piers where the road and lane pass the fence
	for p in [Vector3(x0, 0, 7.15), Vector3(x0, 0, 8.85), Vector3(lx1, 0, 7.15), Vector3(lx1, 0, 8.85), Vector3(6.25, 0, z0), Vector3(7.75, 0, z0),
			Vector3(Grid.TOWN_STREET_X - 0.75, 0, z0), Vector3(Grid.TOWN_STREET_X + 0.75, 0, z0)]:
		p.y = maxf(height_at(p.x, p.z), 0.0)
		b.box(Vector3(0.36, 1.25, 0.36), p + Vector3(0, 0.55, 0), mats.masonry)
		b.box(Vector3(0.44, 0.08, 0.44), p + Vector3(0, 1.21, 0), mats.masonry)
	b.commit(self, "Fence")


# --- Bracken Rise: ridge, Starwell gate and mosaic (DEV-023) --------------------

## Stacked weathered stones on every permanent ridge tile, kept inside their
## own cells; a masonry gate at Grid.GATE with lanterns and two oak leaves
## that open for characters the server lets through; a flush star mosaic in
## the Starwell. Only the ridge tiles are solid (obstacles feed the shared
## collision manifest); the gate tile and the mosaic stay clear.
var gate_leaves: Array[Node3D] = []
var ridge_meshes: Array[MeshInstance3D] = []
var gate_lanterns: Array[Vector3] = []
var _gate_open := false
var _gate_angle := 0.0


func _build_ridge() -> void:
	var b := Pbr.Batch.new()
	var mats := Buildings._m()
	var stone := Pbr.material("rock", Color(0.8, 0.76, 0.68))
	var dark := Pbr.material("rock", Color(0.62, 0.6, 0.56))
	var r := RandomNumberGenerator.new()
	r.seed = 2707
	var tints: Array[Material] = [stone, dark, Pbr.material("rock", Color(0.72, 0.7, 0.6))]
	var moss := Pbr.plain(Color(0.3, 0.4, 0.17), 0.95)
	# One continuous drystone wall down x = 27 to the fence, and one along
	# y = 6 broken only by the gate. Every stone stays inside the ridge cells.
	var runs := [
		[Vector3(Grid.RIDGE_X, 0, -0.72), Vector3(Grid.RIDGE_X, 0, Grid.RIDGE_Y + 0.33)],
		[Vector3(Grid.RIDGE_X + 0.33, 0, Grid.RIDGE_Y), Vector3(Grid.GATE.x - 0.68, 0, Grid.RIDGE_Y)],
		[Vector3(Grid.GATE.x + 0.68, 0, Grid.RIDGE_Y), Vector3(Grid.VALLEY_WIDTH - 0.28, 0, Grid.RIDGE_Y)],
		# DEV-035: the Larkcross town wall carries the ridge on down x = 33
		[Vector3(Grid.LARKCROSS.position.x, 0, -0.72), Vector3(Grid.LARKCROSS.position.x, 0, Grid.RIDGE_Y + 0.33)],
	]
	for run: Array in runs:
		_drystone(b, run[0], run[1], r, tints, moss)
	for t: Vector2i in Grid.permanent_solids():
		if _banked(t):   # the ridge and the town wall
			obstacles.append(Vector3(t.x, t.y, 0.45))
	# Gate piers stand on the ridge tiles either side of the gate.
	var g := Vector3(Grid.GATE.x, 0, Grid.GATE.y)
	for side in [-1.0, 1.0]:
		var p := g + Vector3(side * 0.75, 0, 0)
		b.box(Vector3(0.36, 2.4, 0.42), p + Vector3(0, 1.2, 0), mats.masonry)
		b.box(Vector3(0.44, 0.1, 0.5), p + Vector3(0, 2.45, 0), mats.masonry)
		obstacles.append(Vector3(p.x, p.z, 0.2))
		var lantern := p + Vector3(0, 2.0, 0.33)
		b.box(Vector3(0.16, 0.24, 0.16), lantern, mats.lit_glass)
		b.cylinder(0.0, 0.14, 0.1, lantern + Vector3(0, 0.17, 0), mats.iron, Vector3(0, 45, 0), 4)
		b.box(Vector3(0.05, 0.05, 0.14), lantern + Vector3(0, 0.1, -0.13), mats.iron)
		lamps.append(lantern)
		gate_lanterns.append(lantern)
	b.box(Vector3(1.86, 0.2, 0.34), g + Vector3(0, 2.6, 0), mats.oak)   # lintel, overhead only
	# Star mosaic: a flush stone disc with pale glowing inlay.
	var m := Vector3(STARWELL_MOSAIC.x, 0.006, STARWELL_MOSAIC.y)
	b.cylinder(0.95, 0.95, 0.012, m, mats.masonry, Vector3.ZERO, 28)
	var glow := Pbr.plain(Color(0.5, 0.62, 0.78), 0.35, 0.0, 0.45)   # soft by day, still traced at night
	for i in 8:
		var a := i * 45.0
		var ray := 0.85 if i % 2 == 0 else 0.5
		var dir := Vector3(sin(deg_to_rad(a)), 0, cos(deg_to_rad(a)))
		b.box(Vector3(0.05, 0.012, ray), m + dir * ray * 0.5 + Vector3(0, 0.008, 0), glow, Vector3(0, a, 0))
	ridge_meshes = b.commit(self, "Ridge")
	for side in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.name = "GateLeafW" if side < 0 else "GateLeafE"
		hinge.position = g + Vector3(side * 0.55, 0, 0)
		add_child(hinge)
		_gate_leaf(hinge, side, mats, r)
		gate_leaves.append(hinge)
	set_gate_open(false)


## One ledged and braced oak leaf, hinged at its outer edge: four upright
## planks whose tops rise to a shallow arch where the leaves meet, ledges
## and a diagonal brace on the Starwell face, strap hinges and a ring pull
## facing the road.
func _gate_leaf(hinge: Node3D, side: float, mats: Dictionary, r: RandomNumberGenerator) -> void:
	var b := Pbr.Batch.new()
	var width := 0.54
	var inward := -side   # from the hinge toward the middle of the gate
	for k in 4:
		var mid := (k + 0.5) * width / 4.0
		var top := 1.8 + 0.12 * smoothstep(0.0, width, mid)
		var plank := Vector3(width / 4.0 - 0.006, top - 0.08, 0.04)
		b.box(plank, Vector3(inward * mid, 0.08 + plank.y * 0.5, 0.0), mats.oak, Vector3(0, 0, r.randf_range(-0.4, 0.4)))
	for y: float in [0.3, 1.0, 1.62]:
		b.box(Vector3(width - 0.04, 0.1, 0.03), Vector3(inward * width * 0.5, y, -0.035), mats.oak)
	for y: float in [0.3, 1.0]:   # braces climb from the hinge side, as a real ledged door's do
		b.beam(Vector3(inward * 0.06, y + 0.05, -0.035), Vector3(inward * (width - 0.06), y + 0.57, -0.035), 0.07, mats.oak, 0.03)
	for y: float in [0.4, 1.5]:
		b.box(Vector3(0.42, 0.045, 0.012), Vector3(inward * 0.2, y, 0.027), mats.iron)
		b.cylinder(0.022, 0.022, 0.12, Vector3(0, y, 0.0), mats.iron)   # hinge knuckle on the pier side
		for n in 3:
			b.cylinder(0.009, 0.009, 0.01, Vector3(inward * (0.06 + n * 0.13), y, 0.035), mats.iron, Vector3(90, 0, 0), 6)
	var ring_at := Vector3(inward * (width - 0.07), 1.0, 0.04)
	b.cylinder(0.025, 0.025, 0.012, ring_at, mats.iron, Vector3(90, 0, 0), 10)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.034
	ring.outer_radius = 0.044
	ring.rings = 16
	ring.ring_segments = 5
	b.add(ring, Transform3D(Basis.from_euler(Vector3(PI * 0.5, 0, 0)), ring_at + Vector3(0, -0.04, 0.012)), mats.iron)
	b.commit(hinge, "Leaf")


const WALL_HEIGHT := 1.44
const WALL_HALF := 0.3   # face offset from the centreline at the foot


## A battered drystone wall from a to b: a dark rubble core, staggered
## courses of rounded face stones on both sides and upright coping slabs.
func _drystone(b: Pbr.Batch, a: Vector3, z: Vector3, r: RandomNumberGenerator, tints: Array[Material], moss: Material) -> void:
	var length := a.distance_to(z)
	var u := (z - a) / length
	var n := Vector3(-u.z, 0, u.x)
	var yaw := rad_to_deg(atan2(u.x, u.z)) + 90.0
	var mid := (a + z) * 0.5
	b.box(Vector3(length, WALL_HEIGHT + 0.12, WALL_HALF * 1.9), mid + Vector3(0, WALL_HEIGHT * 0.5 - 0.06, 0), tints[1], Vector3(0, yaw, 0))
	var frame := Basis(u, Vector3.UP, n)
	var courses := 6
	var rise := WALL_HEIGHT / courses
	for k in courses:
		var face := WALL_HALF - k * 0.014   # batter: the faces lean in as they rise
		for side: float in [-1.0, 1.0]:
			var s := -r.randf_range(0.0, 0.22) if k % 2 == 0 else -r.randf_range(0.18, 0.36)
			while s < length:
				var span := r.randf_range(0.26, 0.48)
				var c0 := clampf(s + span * 0.5, 0.06, length - 0.06)
				var p := a + u * c0
				var ground := minf(height_at(p.x + n.x * 0.46, p.z + n.z * 0.46), height_at(p.x - n.x * 0.46, p.z - n.z * 0.46))
				var lean := Basis(Vector3.UP, r.randf_range(-0.08, 0.08)) * Basis(u, r.randf_range(-0.06, 0.06))
				var radii := Vector3(minf(span * 0.53, minf(c0, length - c0) + 0.02), rise * r.randf_range(0.52, 0.62), r.randf_range(0.09, 0.12))
				var center := p + n * side * face + Vector3(0, ground + rise * (k + 0.5), 0)
				_stone(b, center, lean * frame, radii, tints[r.randi() % tints.size()])
				s += span
	# Coping: flat stones set on edge across the top, alternating tall and
	# short with an irregular lean, and the odd moss cushion between them.
	var s2 := 0.04
	var tall := r.randf() < 0.5
	while s2 < length - 0.04:
		var p := a + u * s2
		var ground := minf(height_at(p.x + n.x * 0.46, p.z + n.z * 0.46), height_at(p.x - n.x * 0.46, p.z - n.z * 0.46))
		var tilt := Basis(n, r.randf_range(-0.2, 0.2)) * Basis(Vector3.UP, r.randf_range(-0.12, 0.12)) * Basis(u, r.randf_range(-0.06, 0.06))
		var lift := r.randf_range(0.2, 0.27) if tall else r.randf_range(0.11, 0.16)
		var slab := Vector3(r.randf_range(0.045, 0.085), lift, WALL_HALF * r.randf_range(1.7, 1.95))
		var box := BoxMesh.new()
		box.size = slab
		b.add(box, Transform3D(tilt * frame, p + Vector3(0, ground + WALL_HEIGHT + lift * 0.42, 0)), tints[r.randi() % tints.size()])
		if r.randf() < 0.1:
			_stone(b, p + Vector3(0, ground + WALL_HEIGHT + 0.1, 0), frame, Vector3(0.14, 0.05, 0.2), moss)
		tall = not tall if r.randf() < 0.8 else tall
		s2 += slab.x + r.randf_range(0.004, 0.025)


var _stone_mesh: SphereMesh


func _stone(b: Pbr.Batch, center: Vector3, frame: Basis, radii: Vector3, mat: Material) -> void:
	if _stone_mesh == null:
		_stone_mesh = SphereMesh.new()
		_stone_mesh.radius = 1.0
		_stone_mesh.height = 2.0
		_stone_mesh.radial_segments = 10
		_stone_mesh.rings = 5
	b.add(_stone_mesh, Transform3D(frame.scaled_local(radii), center), mat)


## Opens or closes the Starwell gate leaves (from the server's gate state).
func set_gate_open(open: bool) -> void:
	_gate_open = open


## Current swing of the gate leaves, 0 closed .. 1 fully open.
func gate_swing() -> float:
	return _gate_angle


func _swing_gate(delta: float) -> void:
	_gate_angle = move_toward(_gate_angle, 1.0 if _gate_open else 0.0, delta * 0.8)
	var swing := smoothstep(0.0, 1.0, _gate_angle)
	for i in gate_leaves.size():
		gate_leaves[i].rotation.y = (1.0 if i == 0 else -1.0) * swing * PI * 0.5   # both swing north


# --- Lowmere: escarpment and south gate (DEV-029) -------------------------------

## The south gate's two leaves (open toward Lowmere when the server says so).
var south_gate_leaves: Array[Node3D] = []
## Low mist cards over the Lowmere marsh.
var marsh_mist: Array[MeshInstance3D] = []
var mist_material: ShaderMaterial
## Marsh mist density per server weather: thickest in mist, thin in rain.
const MIST_DENSITY := {"clear": 0.14, "cloudy": 0.17, "rain": 0.1, "mist": 0.3}
var _mist_now := -1.0
var _mist_target := 0.14
var _south_open := false
var _south_angle := 0.0


## Weathered crags along the escarpment row, every stone inside its own cell
## so the walkable rows either side (y 16 and y 18) stay clear; a gorge for the
## river at x = 15 and a timber gate in the gap at Grid.SOUTH_GATE.
func _build_escarpment() -> void:
	var b := Pbr.Batch.new()
	var mats := Buildings._m()
	var r := RandomNumberGenerator.new()
	r.seed = 2917
	var tints: Array[Material] = [Pbr.material("rock", Color(0.74, 0.69, 0.6)), Pbr.material("rock", Color(0.6, 0.57, 0.52)), Pbr.material("rock", Color(0.82, 0.76, 0.64))]
	var moss := Pbr.plain(Color(0.33, 0.42, 0.18), 0.95)
	var lichen := Pbr.plain(Color(0.66, 0.64, 0.42), 0.9)
	for t: Vector2i in Grid.permanent_solids():
		if not Grid.is_escarpment(t):
			continue
		obstacles.append(Vector3(t.x, t.y, 0.45))
		var top := height_at(t.x, t.y)
		# Stones may run on into a neighbouring crag, never over the gate or gorge.
		var open_w := not Grid.is_escarpment(t + Vector2i(-1, 0))
		var open_e := not Grid.is_escarpment(t + Vector2i(1, 0))
		var span := func(half: float) -> Vector2: return Vector2(t.x - (0.48 - half if open_w else 0.3), t.x + (0.48 - half if open_e else 0.3))
		for k in r.randi_range(3, 4):
			var radii := Vector3(r.randf_range(0.24, 0.4), r.randf_range(0.28, 0.5), r.randf_range(0.2, 0.3))
			var xs: Vector2 = span.call(radii.x + 0.16)   # yaw and tilt widen the footprint
			var c := Vector3(r.randf_range(xs.x, xs.y), 0, t.y + r.randf_range(-1.0, 1.0) * maxf(0.3 - radii.z, 0.0))
			c.y = top * r.randf_range(0.45, 0.85) + radii.y * 0.4
			var frame := Basis.from_euler(Vector3(r.randf_range(-0.2, 0.2), r.randf_range(-0.3, 0.3), r.randf_range(-0.2, 0.2)))   # long axis along the row
			_stone(b, c, frame, radii, tints[r.randi() % tints.size()])
			if r.randf() < 0.45:
				_stone(b, c + Vector3(0, radii.y * 0.82, 0), frame, Vector3(radii.x * 0.7, 0.05, radii.z * 0.8), moss if r.randf() < 0.6 else lichen)
		# a few fallen stones at the foot on both faces, still inside the cell
		for side: float in [-1.0, 1.0]:
			if r.randf() < 0.6:
				var s := r.randf_range(0.08, 0.14)
				var fs: Vector2 = span.call(s * 1.3)
				_stone(b, Vector3(r.randf_range(fs.x, fs.y), s * 0.5, t.y + side * (0.44 - s)), Basis(Vector3.UP, r.randf() * TAU), Vector3(s * 1.3, s * 0.7, s), tints[r.randi() % tints.size()])
	# Timber gate posts set into the bank either side of the gap.
	var g := Vector3(Grid.SOUTH_GATE.x, 0, Grid.SOUTH_GATE.y)
	var post := Pbr.material("timber", Color(0.62, 0.52, 0.42))
	for side in [-1.0, 1.0]:
		var p := g + Vector3(side * 0.75, 0, 0)
		b.cylinder(0.11, 0.13, 1.9, p + Vector3(0, 0.95, 0), post, Vector3(0, r.randf() * 90.0, 0), 9)
		b.cylinder(0.0, 0.15, 0.12, p + Vector3(0, 1.96, 0), post, Vector3.ZERO, 9)   # weathered cap
		obstacles.append(Vector3(p.x, p.z, 0.2))
	b.commit(self, "Escarpment")
	for side in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.name = "SouthGateLeafW" if side < 0 else "SouthGateLeafE"
		hinge.position = g + Vector3(side * 0.55, 0, 0)
		add_child(hinge)
		_gate_leaf(hinge, side, mats, r)
		south_gate_leaves.append(hinge)
	set_south_gate_open(false)


## The local villager stands past the hollow's mouth: the roof hides for the camera.
func _villager_in_hollow() -> bool:
	var v := occlusion.villager if occlusion != null else null
	if v == null or not is_instance_valid(v) or not v.is_inside_tree():
		return false
	var p := v.global_position
	return p.x > Hollow.INSIDE_X and p.x < HOLLOW_MAX.x + 0.5 and p.z > HOLLOW_MIN.y - 0.5 and p.z < HOLLOW_MAX.y + 0.5


## DEV-031: opens or closes the bellglass curtain at the hollow's mouth.
func set_hollow_gate_open(open: bool) -> void:
	if hollow != null:
		hollow.set_gate_open(open)


## Opens or closes the Lowmere gate (from state.map.south_gate, per character).
func set_south_gate_open(open: bool) -> void:
	_south_open = open


## Current swing of the south gate leaves, 0 closed .. 1 fully open.
func south_gate_swing() -> float:
	return _south_angle


func _swing_south_gate(delta: float) -> void:
	_south_angle = move_toward(_south_angle, 1.0 if _south_open else 0.0, delta * 0.8)
	var swing := smoothstep(0.0, 1.0, _south_angle)
	for i in south_gate_leaves.size():
		south_gate_leaves[i].rotation.y = (-1.0 if i == 0 else 1.0) * swing * PI * 0.5   # both swing south, into Lowmere


## Lowmere below the escarpment: reed clumps on the western marsh, flat
## stones set flush in the eastern turf and a low drifting mist. Visual only:
## no obstacles, never on a lane, and walkable tiles stay at ground level.
func _build_lowmere() -> void:
	var b := Pbr.Batch.new()
	var r := RandomNumberGenerator.new()
	r.seed = 2918
	var reeds := [Pbr.plain(Color("6f7f45"), 0.7), Pbr.plain(Color("8a8a4e"), 0.75), Pbr.plain(Color("5d6e3c"), 0.7)]
	var tints: Array[Material] = [Pbr.material("rock", Color(0.56, 0.54, 0.49)), Pbr.material("rock", Color(0.47, 0.46, 0.42))]
	var moss := Pbr.plain(Color(0.31, 0.4, 0.17), 0.95)
	for y in range(Grid.ESCARPMENT_Y + 1, Grid.HEIGHT):
		for x in Grid.VALLEY_WIDTH:
			# reeds stand at tile corners, clear of every tile centre a player walks to
			var corner := Vector2(x + 0.5, y + 0.5)
			var lane := lane_weight(corner.x, corner.y)
			if lane < 0.02 and _lowmere_ground(corner.x, corner.y, lane).x > 0.18 and r.randf() < 0.7 and _site_clear(corner, 0.9):
				for i in r.randi_range(6, 11):
					var p := corner + Vector2(r.randf_range(-0.2, 0.2), r.randf_range(-0.2, 0.2))
					var tall := r.randf_range(0.45, 1.05)
					var lean := Vector3(r.randf_range(-9, 9), r.randf() * 360.0, r.randf_range(-9, 9))
					b.cylinder(0.009, 0.003, tall, Vector3(p.x, height_at(p.x, p.y) + tall * 0.5 - 0.04, p.y), reeds[r.randi() % reeds.size()], lean, 4)
			# rounded stones bedded deep in the eastern turf, a few centimetres proud
			var spot := Vector2(x + r.randf_range(-0.4, 0.4), y + r.randf_range(-0.4, 0.4))
			var near := lane_weight(spot.x, spot.y)
			var s := r.randf_range(0.12, 0.24)
			for k in 8:   # the whole stone, not just its centre, stays off the lane
				var e := spot + Vector2.from_angle(k * TAU / 8.0) * s * 1.5
				near = maxf(near, lane_weight(e.x, e.y))
			if near < 0.02 and _lowmere_ground(spot.x, spot.y, near).z > 0.3 and r.randf() < 0.55 and _site_clear(spot, 0.9 + s * 1.5):
				var frame := Basis.from_euler(Vector3(r.randf_range(-0.15, 0.15), r.randf() * TAU, r.randf_range(-0.15, 0.15)))
				var c := Vector3(spot.x, height_at(spot.x, spot.y) - s * 0.3, spot.y)
				_stone(b, c, frame, Vector3(s * 1.25, s * 0.55, s), tints[r.randi() % tints.size()])
				if r.randf() < 0.4:
					_stone(b, c + frame.y * s * 0.5, frame, Vector3(s * 0.7, 0.03, s * 0.6), moss)
	# a waymark cairn on the knoll where the track gives out
	var base := Vector3(HILL_CAIRN.x, height_at(HILL_CAIRN.x, HILL_CAIRN.y) - 0.05, HILL_CAIRN.y)
	var lift := 0.0
	for k in 6:
		var s := lerpf(0.42, 0.14, k / 5.0) * r.randf_range(0.9, 1.1)
		var off := Vector3(r.randf_range(-0.05, 0.05), 0, r.randf_range(-0.05, 0.05))
		_stone(b, base + off + Vector3(0, lift + s * 0.38, 0), Basis(Vector3.UP, r.randf() * TAU), Vector3(s * 1.15, s * 0.42, s), tints[r.randi() % tints.size()])
		lift += s * 0.68
	_stone(b, base + Vector3(0.62, 0.5, 0.18), Basis.from_euler(Vector3(0.0, r.randf() * TAU, 0.08)), Vector3(0.16, 0.62, 0.11), tints[0])   # a standing stone beside it
	b.commit(self, "Lowmere")
	_build_marsh_mist()



## Whether a point keeps at least clearance from every proposed resource tile.
func _site_clear(p: Vector2, clearance: float) -> bool:
	for s: Vector2i in LOWMERE_SITES:
		if p.distance_to(Vector2(s)) < clearance:
			return false
	return true

## A few soft, low cards of mist over the marsh, lit like the ground so they
## darken at night. Cheap at every quality level: no volumetric fog needed.
## shaders/mist.gdshader fades them into the ground, at grazing angles and
## near the camera, so they never show as cards or strips.
func _build_marsh_mist() -> void:
	var holder := Node3D.new()
	holder.name = "MarshMist"
	add_child(holder)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/mist.gdshader")
	mist_material = mat
	set_mist_weather("clear")
	var r := RandomNumberGenerator.new()
	r.seed = 2919
	for i in 16:
		var card := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		var size := r.randf_range(5.0, 9.0)
		plane.size = Vector2(size, size * r.randf_range(0.55, 0.8))
		card.mesh = plane
		card.material_override = mat
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var p := Vector2(r.randf_range(-8.0, 13.0), r.randf_range(18.5, 34.0))
		card.position = Vector3(p.x, maxf(height_at(p.x, p.y), 0.0) + r.randf_range(0.25, 0.7), p.y)
		card.rotation.y = r.randf() * TAU
		holder.add_child(card)
		marsh_mist.append(card)


# --- Larkcross (DEV-035) --------------------------------------------------------

## The town's houses as [block, yaw, options]. Each stands on its whole
## Grid.TOWN_BLOCKS footprint: walls as wide as the block and 0.2 m shallower,
## so the collision manifest covers exactly its tiles. The north row faces the
## road (yaw 0); the south row faces it across the square (yaw 180).
const TOWN_HOUSES := [
	[Rect2i(35, 2, 4, 4), 0.0, {"name": "Chandlery", "storeys": 2, "plaster": Color("e6cf9f"), "roof": Color("c9a58f"), "shutter": Color("2f6a6c"), "lit": true}],
	[Rect2i(40, 2, 3, 4), 0.0, {"name": "Tallhouse", "storeys": 3, "pitch": 56.0, "plaster": Color("dcbcb2"), "roof": Color("8f9aa6"), "shutter": Color("2f4f6b")}],
	[Rect2i(46, 1, 5, 5), 0.0, {"name": "LarkInn", "storeys": 2, "pitch": 44.0, "cupola": true, "plaster": Color("f2ead8"), "roof": Color("b58f7a"), "shutter": Color("7a2f2a"), "lit": true}],
	[Rect2i(52, 2, 3, 4), 0.0, {"name": "Cooperage", "storeys": 2, "pitch": 40.0, "chimney": false, "plaster": Color("c9d1b8"), "roof": Color("b8b09a"), "shutter": Color("6b4a2f")}],
	[Rect2i(35, 11, 4, 4), 180.0, {"name": "Weavehouse", "storeys": 2, "plaster": Color("c5cfd8"), "roof": Color("9aa3ad"), "shutter": Color("8a5a2b"), "lit": true}],
	[Rect2i(46, 11, 4, 4), 180.0, {"name": "Counting", "shop": true, "storeys": 3, "pitch": 50.0, "plaster": Color("f4f1ea"), "roof": Color("8f9aa6"), "shutter": Color("2f5a3f")}],
	[Rect2i(51, 11, 4, 4), 180.0, {"name": "Smithy", "storeys": 1, "pitch": 52.0, "plaster": Color("b9a48a"), "roof": Color("6f7378"), "shutter": Color("3b3b3b"), "lit": true}],
]
## DEV-037: Tamsin Rill serves from the Counting house at (47, 11), facing the
## open service tile (47, 10). The house stands SHOP_DEPTH back inside its
## block, so a shop porch with a counter opens on the square.
const TOWN_SHOP := Vector2i(47, 11)
const SHOP_DEPTH := 0.7
## The Larkcross belfry and its bell (DEV-035).
var town_belfry: Node3D
var town_bell: Node3D


## The open town east of Bracken Rise: seven houses and a belfry on their
## exact footprints, with a lantern by every door, the inn's sign and a flush
## stone rose where the road meets the street. Only the footprints are solid:
## nothing stands on the road, the street, the square or the tower's service
## tile. The town wall and the outer fence are built with the ridge and border.
func _build_larkcross() -> void:
	var b := Pbr.Batch.new()
	var mats := Buildings._m()
	for h: Array in TOWN_HOUSES:
		var block: Rect2i = h[0]
		var yaw: float = h[1]
		var c := Vector2(block.position) + Vector2(block.size - Vector2i.ONE) * 0.5
		var o: Dictionary = (h[2] as Dictionary).duplicate()
		var shop: bool = o.get("shop", false)
		o.erase("shop")
		var front := 1.0 if yaw == 0.0 else -1.0
		o["w"] = float(block.size.x)
		o["d"] = block.size.y - 0.2 - (SHOP_DEPTH if shop else 0.0)
		o["clutter"] = false   # yard clutter would stand in the street
		var cz := c.y - (front * SHOP_DEPTH * 0.5 if shop else 0.0)
		_house(Vector3(c.x, 0.0, cz), yaw, o)
		if shop:
			footprints.append(Rect2(Vector2(block.position) - Vector2(0.4, 0.4), Vector2(block.size) - Vector2(0.2, 0.2)).grow(0.75))   # the porch is solid too
			_shop_porch(b, mats, block, cz + front * o.d * 0.5, front)
		else:
			_wall_lantern(b, mats, Vector3(c.x + front * 0.64, 2.25, cz + front * o.d * 0.5), Vector3(0, 0, front))
	# the inn's sign hangs over its doorstep, well above head height
	var inn := Vector3(48.0 - 1.55, 0.0, 3.0 + 2.4)
	b.box(Vector3(0.06, 0.06, 0.8), inn + Vector3(0, 2.95, 0.38), mats.iron)
	b.beam(inn + Vector3(0, 2.55, 0.0), inn + Vector3(0, 2.95, 0.5), 0.04, mats.iron)
	for s in [-1, 1]:
		b.box(Vector3(0.015, 0.16, 0.015), inn + Vector3(0, 2.86, 0.48 + s * 0.2), mats.iron)
	b.box(Vector3(0.05, 0.46, 0.56), inn + Vector3(0, 2.55, 0.48), Pbr.material("plaster", Color("2f4a3a"), 2.0))
	b.box(Vector3(0.07, 0.2, 0.3), inn + Vector3(0, 2.57, 0.48), mats.brass)   # a gilt lark
	# the belfry, its door toward the service tile on the square
	var tower := Grid.TOWN_TOWER
	var tc := Vector2(tower.position) + Vector2(tower.size - Vector2i.ONE) * 0.5
	town_belfry = Buildings.town_belfry(self, Vector3(tc.x, 0.0, tc.y), 180.0)
	town_bell = town_belfry.get_node("Bell")
	Buildings.set_clock(town_belfry, 480.0)
	var walls := Rect2(Vector2(tower.position) - Vector2(0.4, 0.4), Vector2(tower.size) - Vector2(0.2, 0.2))
	footprints.append(walls.grow(0.75))   # the manifest reads walls back with grow(-0.75)
	var outline := Rect2(tc - Vector2(1.5, 1.5), Vector2(3.0, 3.0))
	roofs.append({"rect": outline, "color": Color(0.33, 0.37, 0.43)})
	occlusion.add(town_belfry, outline, Buildings.BELFRY_TOP)
	var out := town_belfry.basis * Vector3.BACK
	_wall_lantern(b, mats, town_belfry.transform * Vector3(0.95, 2.3, Buildings.BELFRY_HALF), out)
	# a flush stone rose at the crossing: a ring with arms to the four roads
	var rose := Vector3(Grid.TOWN_STREET_X, 0.006, Grid.BRIDGE.y)
	var dark := Pbr.material("rock", Color(0.5, 0.5, 0.52))
	b.cylinder(0.9, 0.9, 0.012, rose, mats.masonry, Vector3.ZERO, 32)
	b.cylinder(0.62, 0.62, 0.014, rose, dark, Vector3.ZERO, 32)
	b.cylinder(0.5, 0.5, 0.016, rose, mats.masonry, Vector3.ZERO, 32)
	for i in 4:
		b.box(Vector3(0.1, 0.018, 0.86), rose + Vector3(sin(i * PI * 0.5), 0, cos(i * PI * 0.5)) * 0.43, dark, Vector3(0, i * 90.0, 0))
	b.commit(self, "Larkcross")


## DEV-037: the shop porch between a house wall (at z = wall) and the edge of
## its block: oak posts under a slate pentice, and a panelled counter along
## the front. It stays inside the block; the service tile in front is clear.
func _shop_porch(b: Pbr.Batch, mats: Dictionary, block: Rect2i, wall: float, front: float) -> void:
	var x0 := block.position.x - 0.5
	var x1 := block.end.x - 0.5
	var edge := (block.position.y - 0.5 + 0.12) if front < 0.0 else (block.end.y - 0.5 - 0.12)
	var out := Vector3(0, 0, front)
	var slate := Pbr.material("slate", Color(0.62, 0.64, 0.68))
	var posts := [x0 + 0.12, (x0 + x1) * 0.5 + 0.65, x1 - 0.12]
	for x: float in posts:
		b.box(Vector3(0.14, 2.56, 0.14), Vector3(x, 1.28, edge - front * 0.08), mats.oak)
	b.box(Vector3(x1 - x0 - 0.1, 0.16, 0.16), Vector3((x0 + x1) * 0.5, 2.56, edge - front * 0.08), mats.timber)   # plate on the posts
	var mid := (x0 + x1) * 0.5
	b.beam(Vector3(mid, 2.98, wall + front * 0.22), Vector3(mid, 2.5, edge + front * 0.02), x1 - x0 + 0.24, slate, 0.06, Vector3.RIGHT)   # pentice under the jetty
	# counter: a top board on a panelled front, the full width of the porch
	b.box(Vector3(x1 - x0 - 0.28, 0.05, 0.36), Vector3(mid, 0.95, edge - front * 0.2), mats.oak)
	b.box(Vector3(x1 - x0 - 0.28, 0.88, 0.04), Vector3(mid, 0.49, edge - front * 0.04), mats.timber)
	for k in 5:
		b.box(Vector3(0.06, 0.88, 0.05), Vector3(lerpf(x0 + 0.2, x1 - 0.2, k / 4.0), 0.49, edge - front * 0.02), mats.oak)
	_wall_lantern(b, mats, Vector3(posts[1], 2.2, edge - front * 0.01), out)


## An iron bracket lantern on a wall facing `out`, lit at dusk with the lamps.
func _wall_lantern(b: Pbr.Batch, mats: Dictionary, wall: Vector3, out: Vector3) -> void:
	var p := wall + out * 0.22
	b.beam(wall + Vector3(0, 0.22, 0), p + Vector3(0, 0.22, 0), 0.04, mats.iron)
	b.box(Vector3(0.08, 0.3, 0.08), wall + Vector3(0, 0.1, 0) + out * 0.02, mats.iron)   # wall plate
	b.box(Vector3(0.16, 0.24, 0.16), p, mats.lit_glass)
	b.cylinder(0.14, 0.0, 0.1, p + Vector3(0, 0.17, 0), mats.iron, Vector3(0, 45, 0), 4)
	b.box(Vector3(0.18, 0.03, 0.18), p - Vector3(0, 0.135, 0), mats.iron)
	lamps.append(p)


# --- Beyond the playable grid --------------------------------------------------

func _build_beyond() -> void:
	var tower := Buildings.bell_tower(self, Vector3(9.5, height_at(9.5, -4.0), -4.0))
	bell = tower.get_node("Bell")
	occlusion.add(tower, Rect2(8.05, -5.45, 2.9, 2.9), tower.position.y + 11.0)
	footprints.append(Rect2(7.9, -5.6, 3.2, 3.2))
	roofs.append({"rect": Rect2(8.05, -5.45, 2.9, 2.9), "color": Color(0.36, 0.38, 0.42)})
	var wheel := Buildings.watermill(self, Vector3(17.6, height_at(17.6, -3.2), -3.2), 90.0)
	footprints.append(Rect2(15.8, -5.6, 3.8, 4.8))
	roofs.append({"rect": Rect2(15.6, -5.6, 4.1, 4.9), "color": Color(0.36, 0.38, 0.42)})
	roofs.append({"rect": Rect2(WINDMILL - Vector2(1.9, 1.9), Vector2(3.8, 3.8)), "color": Color(0.36, 0.38, 0.42), "round": true})
	animated.append({"node": wheel, "axis": Vector3.BACK, "speed": -0.55})
	var mill: Node3D = wheel.get_parent()
	occlusion.add(mill, Rect2(15.6, -5.6, 4.1, 4.9), mill.position.y + 7.4)
	var sails := Buildings.windmill(self, Vector3(WINDMILL.x, height_at(WINDMILL.x, WINDMILL.y), WINDMILL.y), -70.0)
	animated.append({"node": sails, "axis": Vector3.BACK, "speed": 0.35})
	var windmill: Node3D = sails.get_parent()
	occlusion.add(windmill, Rect2(WINDMILL - Vector2(1.9, 1.9), Vector2(3.8, 3.8)), windmill.position.y + 11.5)
	_house(Vector3(2.6, height_at(2.6, -4.0), -4.0), 0.0, {"name": "SquareWest", "w": 4.0, "d": 3.2, "storeys": 2, "plaster": Color("f0e8d8"), "shutter": Color("3f5d7a"), "lit": true})
	_house(Vector3(12.8, height_at(12.8, -4.6), -4.6), 0.0, {"name": "SquareEast", "w": 3.4, "d": 3.0, "storeys": 2, "plaster": Color("e4cfa8"), "shutter": Color("5d7a4a")})
	_house(Vector3(EAST_FARM.x, height_at(EAST_FARM.x, EAST_FARM.y), EAST_FARM.y), -90.0, {"name": "EastFarm", "w": 4.4, "d": 3.6, "storeys": 2, "plaster": Color("ece0c8"), "shutter": Color("7a3f34"), "lit": true})
	_house(Vector3(-3.6, height_at(-3.6, 4.0), 4.0), 90.0, {"name": "WestCroft", "w": 3.6, "d": 3.0, "plaster": Color("e6dcc6"), "shutter": Color("4c6b66")})

	var b := Pbr.Batch.new()
	var mats := Buildings._m()
	Buildings.well(b, mats, Vector3(5.3, 0.0, -2.7))
	obstacles.append(Vector3(5.3, -2.7, 0.8))
	Buildings.market_stall(b, mats, Vector3(11.8, 0.0, -1.95), 180.0, Color("a8382f"))
	obstacles.append(Vector3(11.8, -1.95, 1.2))
	Buildings.market_stall(b, mats, Vector3(5.4, 0.0, -5.2), 90.0, Color("2f6a6c"))
	obstacles.append(Vector3(5.4, -5.2, 0.7))   # counter runs along the lane, 1 m deep
	for p in [Vector3(5.9, 0, -1.05), Vector3(8.1, 0, -1.05), Vector3(4.2, 0, -1.6), Vector3(14.2, 0, -2.4), Vector3(-1.25, 0, 9.4)]:   # DEV-035: the east road lamp moved into Larkcross
		Buildings.lamp_post(b, mats, p, 90.0)
		lamps.append(p + Vector3(0.0, 2.12, -0.45))
		obstacles.append(Vector3(p.x, p.z, 0.15))
	for i in 4:
		var bp := Vector3(13.5 + (i % 2) * 0.55, 0, -1.55 - (i / 2) * 0.55)
		Buildings.barrel(b, mats, bp)
		obstacles.append(Vector3(bp.x, bp.z, 0.3))
	Buildings.crate(b, mats, Vector3(4.3, 0, -3.0), 25.0)
	obstacles.append(Vector3(4.3, -3.0, 0.4))
	b.commit(self, "Square")
	_scatter_trees()

func _reserved(x: float, z: float, margin: float = 0.0) -> bool:
	if play_dist(x, z) < 0.9 + margin:   # the valley and Larkcross
		return true
	var g := ground_at(x, z)
	if g.r > 0.2 or g.g > 0.2 or absf(x - Grid.RIVER_X) < 1.8:
		return true
	if lane_weight(x, z) > 0.03:   # the painted splat wobbles; the lanes themselves are exact
		return true
	if Vector2(x, z).distance_to(POND) < 3.4 or _marsh_pool_dist(x, z) < 3.4:
		return true
	for f: Rect2 in footprints:
		if f.grow(1.6 + margin).has_point(Vector2(x, z)):
			return true
	if Vector2(x, z).distance_to(HILL_CAIRN) < 2.2:
		return true
	if _rect_dist(x, z, HOLLOW_MIN, HOLLOW_MAX) < 1.6 + margin:   # nothing grows through the hollow's roof
		return true
	if Vector2(x, z).distance_to(WINDMILL) < 3.6:
		return true
	return false


## Scenery forest beyond the play area: broadleaf groves on the lowland,
## conifers on higher ground, shrubs along the fence and scattered boulders.
func _scatter_trees() -> void:
	var holder := Node3D.new()
	holder.name = "Forest"
	add_child(holder)
	var broad: Array[ArrayMesh] = []
	var tall: Array[ArrayMesh] = []
	for i in 4:
		broad.append(Forest.broadleaf(310 + i))
	for i in 2:
		tall.append(Forest.conifer(420 + i))
	var broad_x: Array = [[], [], [], []]
	var tall_x: Array = [[], []]
	var r := RandomNumberGenerator.new()
	r.seed = 84
	var spots: Array[Vector2] = []
	var tries := 0
	while spots.size() < 150 and tries < 12000:
		tries += 1
		var x := r.randf_range(TERRAIN_MIN.x + 1, TERRAIN_MAX.x - 1)
		var z := r.randf_range(TERRAIN_MIN.y + 1, TERRAIN_MAX.y - 1)
		if _reserved(x, z, 0.8):
			continue
		var d := play_dist(x, z)
		var density := clampf(0.2 + d * 0.1, 0.0, 1.0) * (0.45 + (noise.get_noise_2d(x * 0.6, z * 0.6) + 1.0) * 0.5)
		if z > Grid.ESCARPMENT_Y + 0.6:   # Lowmere opens out: a bare marsh west, thinly wooded hills east
			density *= (0.01 if x < Grid.RIVER_X + 2.0 else 0.08) * smoothstep(4.0, 12.0, d)
		if r.randf() > density:
			continue
		var p := Vector2(x, z)
		var crowded := false
		for q in spots:
			if q.distance_squared_to(p) < 3.4 * 3.4:
				crowded = true
				break
		if crowded:
			continue
		spots.append(p)
		var y := height_at(x, z)
		var s := r.randf_range(0.85, 1.2)
		var xf := Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(s, s * r.randf_range(0.92, 1.1), s)), Vector3(x, y - 0.1, z))
		if y > 1.2 or r.randf() < 0.3:
			tall_x[r.randi() % 2].append(xf)
			tree_spots.append(Vector3(x, z, 2.0 * s))
		else:
			broad_x[r.randi() % 4].append(xf)
			tree_spots.append(Vector3(x, z, 2.8 * s))
	for i in 4:
		var list: Array[Transform3D] = []
		list.assign(broad_x[i])
		Forest.plant(holder, broad[i], list, "Broadleaf%d" % i)
	for i in 2:
		var list: Array[Transform3D] = []
		list.assign(tall_x[i])
		Forest.plant(holder, tall[i], list, "Conifer%d" % i)
	# shrubs just outside the fence line, never in a lane, road or river gap
	var shrubs: Array[Transform3D] = []
	for i in 98:
		var t := r.randf()
		var p := Vector3()
		match i % 7:
			0, 1: p = Vector3(lerpf(-1.4, LARK_MAX.x + 0.9, t), 0, -1.6)   # the valley and Larkcross share the north edge
			2: p = Vector3(lerpf(-1.4, GRID_MAX.x + 0.9, t), 0, GRID_MAX.y + 1.1)
			3: p = Vector3(-1.6, 0, lerpf(-1.4, GRID_MAX.y + 0.9, t))
			4: p = Vector3(GRID_MAX.x + 1.1, 0, lerpf(LARK_MAX.y + 0.9, GRID_MAX.y + 0.9, t))   # beside Lowmere, below the town
			5: p = Vector3(LARK_MAX.x + 1.1, 0, lerpf(-1.4, LARK_MAX.y + 0.9, t))
			6: p = Vector3(lerpf(GRID_MAX.x, LARK_MAX.x + 0.9, t), 0, LARK_MAX.y + 1.1)
		var g := ground_at(p.x, p.z)
		if g.r > 0.1 or g.g > 0.1 or absf(p.x - Grid.RIVER_X) < 1.6 or absf(p.z - 8.0) < 1.3 or absf(p.x - 7.0) < 1.2 or _rect_dist(p.x, p.z, HOLLOW_MIN, HOLLOW_MAX) < 1.4:
			continue
		var blocked := false
		for f: Rect2 in footprints:
			if f.grow(0.4).has_point(Vector2(p.x, p.z)):
				blocked = true
		if blocked:
			continue
		p.y = height_at(p.x, p.z)
		var s := r.randf_range(0.8, 1.3)
		shrubs.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * s), p))
	Forest.plant(holder, Forest.bush(530), shrubs, "Shrubs", false)
	# boulders, partly sunk
	var rocks: Array[Transform3D] = []
	for i in 40:
		var x := r.randf_range(TERRAIN_MIN.x + 1, TERRAIN_MAX.x - 1)
		var z := r.randf_range(TERRAIN_MIN.y + 1, TERRAIN_MAX.y - 1)
		if _reserved(x, z, 0.2):
			continue
		var s := r.randf_range(0.6, 1.8)
		rocks.append(Transform3D(Basis.from_euler(Vector3(r.randf_range(-0.2, 0.2), r.randf() * TAU, r.randf_range(-0.2, 0.2))).scaled(Vector3.ONE * s), Vector3(x, height_at(x, z) - 0.12 * s, z)))
	# outcrops on the hills east of Lowmere, in small clusters
	for i in 14:
		var c := Vector2(r.randf_range(Grid.RIVER_X + 4.0, TERRAIN_MAX.x - 2.0), r.randf_range(Grid.ESCARPMENT_Y + 1.0, TERRAIN_MAX.y - 2.0))
		for k in r.randi_range(2, 4):
			var p := c + Vector2(r.randf_range(-1.6, 1.6), r.randf_range(-1.6, 1.6))
			if _reserved(p.x, p.y, 0.3):
				continue
			var s := r.randf_range(0.5, 1.5)
			rocks.append(Transform3D(Basis.from_euler(Vector3(r.randf_range(-0.3, 0.3), r.randf() * TAU, r.randf_range(-0.3, 0.3))).scaled(Vector3(s, s * r.randf_range(0.6, 1.0), s)), Vector3(p.x, height_at(p.x, p.y) - 0.15 * s, p.y)))
	Forest.plant(holder, Forest.boulder(77), rocks, "Boulders")

# --- Grass and flowers -------------------------------------------------------

func _build_ground_detail() -> void:
	var holder := Node3D.new()
	holder.name = "Grass"
	add_child(holder)
	var mat := Meadow.grass_material(grass_maps.albedo, grass_maps.scale)
	var rect := Rect2(Vector2(-7.0, -6.0), Vector2(47.0, GRID_MAX.y + 13.5))   # village, Lowmere and a margin
	grass_clumps = Meadow.scatter(holder, rect, 15.0, _grass_amount, height_at, mat, 501)
	# DEV-035: Larkcross and its margin, east of the first pass
	var town := Rect2(Vector2(rect.end.x, -6.0), Vector2(LARK_MAX.x + 7.0 - rect.end.x, LARK_MAX.y + 7.5 + 6.0))
	grass_clumps += Meadow.scatter(holder, town, 15.0, _grass_amount, height_at, mat, 502)


## 0..1 grass amount at a point: none on paths, banks, buildings or water,
## thinning with distance outside the play grid and on steep ground.
func _grass_amount(x: float, z: float) -> float:
	var g := ground_at(x, z)
	var bare := maxf(maxf(g.r, g.g), maxf(g.b, g.a))
	if bare > 0.45 or height_at(x, z) < -0.05:
		return 0.0
	for c: Rect2 in footprints:
		if c.has_point(Vector2(x, z)):
			return 0.0
	if Vector2(x, z).distance_to(POND) < 3.0 or _marsh_pool_dist(x, z) < 3.0 or Vector2(x, z).distance_to(STARWELL_MOSAIC) < 1.05:
		return 0.0
	var outside := play_dist(x, z)
	var patch := (noise.get_noise_2d(x * 1.3, z * 1.3) + 1.0) * 0.5
	var trodden := 0.6 if _rect_dist(x, z, LARK_MIN, LARK_MAX) == 0.0 else 1.0   # town yards are kept shorter
	return (1.0 - bare * 1.6) * clampf(1.0 - outside / 7.0, 0.0, 1.0) * lerpf(0.55, 1.0, patch) * trodden

# --- Minimap terrain ------------------------------------------------------------

## Paints a hill-shaded top-down image of ground, water, roofs and tree
## crowns for the HUD minimap, using the same data as the 3D scene.
func _paint_map() -> void:
	var w := int((TERRAIN_MAX.x - TERRAIN_MIN.x) * MAP_PX_PER_M)
	var h := int((TERRAIN_MAX.y - TERRAIN_MIN.y) * MAP_PX_PER_M)
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var light := Vector3(-0.5, 0.75, -0.45).normalized()
	# one height per pixel; the hill shading reads neighbours two pixels (0.4 m) away
	var hs := PackedFloat32Array()
	hs.resize(w * h)
	for py in h:
		for px in w:
			hs[py * w + px] = height_at(TERRAIN_MIN.x + (px + 0.5) / MAP_PX_PER_M, TERRAIN_MIN.y + (py + 0.5) / MAP_PX_PER_M)
	var e := 2.0 / MAP_PX_PER_M
	for py in h:
		for px in w:
			var x := TERRAIN_MIN.x + (px + 0.5) / MAP_PX_PER_M
			var z := TERRAIN_MIN.y + (py + 0.5) / MAP_PX_PER_M
			var y := hs[py * w + px]
			var g := ground_at(x, z)
			var n := (noise.get_noise_2d(x * 2.0, z * 2.0) + 1.0) * 0.5
			var col := Color(0.33, 0.47, 0.22).lerp(Color(0.42, 0.52, 0.26), n)
			col = col.lerp(Color(0.52, 0.4, 0.28), g.r)
			col = col.lerp(Color(0.62, 0.6, 0.55), g.g)
			col = col.lerp(Color(0.48, 0.47, 0.44), g.b)
			if y < -0.1:
				col = Color(0.2, 0.42, 0.5).lerp(Color(0.12, 0.3, 0.38), clampf((-y - 0.1) * 2.0, 0.0, 1.0))
			else:
				var wx := hs[py * w + maxi(px - 2, 0)] - hs[py * w + mini(px + 2, w - 1)]
				var wz := hs[maxi(py - 2, 0) * w + px] - hs[mini(py + 2, h - 1) * w + px]
				var nrm := Vector3(wx, 2.0 * e, wz).normalized()
				col = col * (0.72 + 0.4 * maxf(nrm.dot(light), 0.0))
				col = col.lightened(clampf(y * 0.05, 0.0, 0.2))
			img.set_pixel(px, py, col)
	var to_px := func(p: Vector2) -> Vector2: return (p - TERRAIN_MIN) * MAP_PX_PER_M
	# bridge decks: the village crossing and Lowmere's
	for deck: Vector2i in [Grid.BRIDGE, Grid.SOUTH_BRIDGE]:
		var bp: Vector2 = to_px.call(Vector2(deck) - Vector2(1.45, 0.7))
		img.fill_rect(Rect2i(Vector2i(bp), Vector2i(Vector2(2.9, 1.4) * MAP_PX_PER_M)), Color(0.55, 0.42, 0.3))
	# tree crowns with a darker core
	for t: Vector3 in tree_spots:
		_disc(img, to_px.call(Vector2(t.x, t.y)), t.z * MAP_PX_PER_M, Color(0.16, 0.3, 0.14), Color(0.22, 0.38, 0.18))
	# roofs with drop shadow and ridge line
	for r: Dictionary in roofs:
		var rect: Rect2 = r.rect
		var a: Vector2 = to_px.call(rect.position)
		var s := rect.size * MAP_PX_PER_M
		if r.get("round", false):
			_disc(img, a + s * 0.5 + Vector2(2, 2), s.x * 0.5, Color(0.1, 0.12, 0.08), Color(0.1, 0.12, 0.08))
			_disc(img, a + s * 0.5, s.x * 0.5, r.color, (r.color as Color).lightened(0.2))
			continue
		img.fill_rect(Rect2i(Vector2i(a + Vector2(2, 3)), Vector2i(s)), Color(0.1, 0.12, 0.08))
		img.fill_rect(Rect2i(Vector2i(a), Vector2i(s)), r.color)
		var horizontal := s.x >= s.y
		if horizontal:
			img.fill_rect(Rect2i(Vector2i(a), Vector2i(int(s.x), int(s.y * 0.5))), (r.color as Color).lightened(0.18))
		else:
			img.fill_rect(Rect2i(Vector2i(a), Vector2i(int(s.x * 0.5), int(s.y))), (r.color as Color).lightened(0.18))
	img.generate_mipmaps()
	map_texture = ImageTexture.create_from_image(img)
	map_bounds = Rect2(TERRAIN_MIN, TERRAIN_MAX - TERRAIN_MIN)


func _disc(img: Image, c: Vector2, radius: float, edge: Color, core: Color) -> void:
	var r := int(ceil(radius))
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var d := Vector2(dx, dy).length()
			if d > radius:
				continue
			var px := int(c.x) + dx
			var py := int(c.y) + dy
			if px < 0 or py < 0 or px >= img.get_width() or py >= img.get_height():
				continue
			img.set_pixel(px, py, core.lerp(edge, d / maxf(radius, 0.001)))