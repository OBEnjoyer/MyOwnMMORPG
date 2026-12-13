extends RefCounted
## Scenery placement: nothing solid may stand on a walkable tile, a road, a
## lane or the bridge, and the forest stays outside the play area.

var t


func _world() -> WorldBuilder:
	var world := WorldBuilder.new()
	t.root.add_child(world)
	world.build()
	return world


func _walkable_tile_hit(p: Vector2, radius: float) -> bool:
	for y in range(floori(p.y - radius - 0.5), ceili(p.y + radius + 0.5) + 1):
		for x in range(floori(p.x - radius - 0.5), ceili(p.x + radius + 0.5) + 1):
			var tile := Vector2i(x, y)
			if not Grid.in_bounds(tile) or not Grid.is_walkable(tile, {}):
				continue
			var nearest := Vector2(clampf(p.x, x - 0.5, x + 0.5), clampf(p.y, y - 0.5, y + 0.5))
			if nearest.distance_to(p) < radius:
				return true
	return false


func test_scenery_keeps_roads_and_tiles_clear() -> void:
	var started := Time.get_ticks_msec()
	var world := _world()
	var ms := Time.get_ticks_msec() - started
	t.check(ms < 20000, "world builds in %d ms" % ms)
	t.check(world.get_node_or_null("Forest") != null, "forest built")
	var trees := 0
	for mmi in world.get_node("Forest").get_children():
		var xforms: Array = mmi.get_meta("transforms", [])
		for i in xforms.size():
			var o: Vector3 = (xforms[i] as Transform3D).origin
			var p := Vector2(o.x, o.z)
			trees += 1
			t.check(not _walkable_tile_hit(p, 0.6), "%s instance %d clear of walkable tiles at %s" % [mmi.name, i, p])
			t.check(world.lane_weight(p.x, p.y) < 0.05, "%s instance %d off roads and lanes at %s" % [mmi.name, i, p])
	t.check(trees > 60, "forest has %d plants" % trees)
	for ob: Vector3 in world.obstacles:
		var p := Vector2(ob.x, ob.y)
		t.check(not _walkable_tile_hit(p, ob.z), "prop at %s clear of walkable tiles" % p)
		var worst := 0.0
		for k in 8:
			var e := p + Vector2(cos(k * TAU / 8.0), sin(k * TAU / 8.0)) * ob.z
			worst = maxf(worst, world.lane_weight(e.x, e.y, false))
		t.check(worst < 0.05, "prop at %s off roads and lanes" % p)
	for f: Rect2 in world.footprints:
		for y in range(floori(f.position.y), ceili(f.end.y) + 1):
			for x in range(floori(f.position.x), ceili(f.end.x) + 1):
				var tile := Vector2i(x, y)
				if Grid.in_bounds(tile) and Grid.is_walkable(tile, {}):
					var cell := Rect2(Vector2(x - 0.5, y - 0.5), Vector2.ONE)
					# door-step allowance is part of the footprint; walls must not reach walkable tiles
					t.check(cell.intersection(f.grow(-0.75)).get_area() < 0.0001, "building %s stays off walkable tile %s" % [f, tile])
	t.check(WorldBuilder.map_texture != null, "minimap painted")
	t.check(world.atmosphere != null and world.sun == world.atmosphere.sun, "world sky and sun come from Atmosphere")
	t.check(world.atmosphere.lamp_lights.size() == world.lamps.size() and world.lamps.size() >= 6, "every street lamp has a night light")
	_check_occlusion(world)
	_check_quality(world)
	_check_horizon(world)
	_check_sluice(world)
	_check_millrace(world)
	world.free()


func test_lowmere_escarpment_gate_and_routes() -> void:
	var solids := Grid.permanent_solids()
	var sorted := solids.duplicate()
	sorted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y * 100 + a.x < b.y * 100 + b.x)
	t.eq(solids, sorted, "the manifest is in row-major order")
	var rocks := solids.filter(func(p: Vector2i) -> bool: return Grid.is_escarpment(p))
	t.eq(rocks.size(), 31, "31 escarpment rocks along y = 17")
	t.check(not Grid.is_escarpment(Grid.SOUTH_GATE) and Grid.is_walkable(Grid.SOUTH_GATE), "the south gate tile is a gap the server alone may block")
	t.check(not Grid.is_walkable(Vector2i(15, 17)) and Grid.is_river(Vector2i(15, 17)), "the river runs through the escarpment at x = 15")
	t.check(Grid.is_walkable(Grid.SOUTH_BRIDGE) and Grid.surface_height(Grid.SOUTH_BRIDGE) == Grid.BRIDGE_HEIGHT, "Lowmere's bridge carries walkers over the river at y = 23")
	t.eq([Grid.region_of(Vector2i(10, 16)), Grid.region_of(Grid.SOUTH_GATE), Grid.region_of(Vector2i(10, 18)), Grid.region_of(Vector2i(30, 28))], ["bellwater", "bellwater", "lowmere", "lowmere"], "Lowmere begins at y = 18")
	var down := Grid.find_path(Grid.SPAWN, Vector2i(10, 23))
	t.check(not down.is_empty() and down.has(Grid.SOUTH_GATE), "an open gate leads down x = 10 to the crossing")
	t.check(Grid.find_path(Grid.SPAWN, Vector2i(10, 23), {Grid.SOUTH_GATE: "south_gate"}).is_empty(), "a closed gate seals Lowmere: no way round the escarpment")
	var across := Grid.find_path(Vector2i(2, 23), Vector2i(30, 23), {Grid.SOUTH_GATE: "south_gate"})
	t.check(not across.is_empty() and across.has(Grid.SOUTH_BRIDGE), "inside Lowmere y = 23 crosses the river by the bridge")
	var world := _world()
	for tile: Vector2i in [Vector2i(10, 20), Vector2i(10, 16), Vector2i(4, 23), Vector2i(15, 23), Vector2i(28, 23)]:
		t.check(world.is_path(tile.x, tile.y) and world.lane_weight(tile.x, tile.y) > 0.5, "the route is a lane at %s" % tile)
	var bumps := 0
	for y in range(18, Grid.HEIGHT):
		for x in Grid.WIDTH:
			if Grid.is_walkable(Vector2i(x, y)) and absf(world.height_at(x, y) - (0.0 if x != 15 else 0.0)) > 0.01 and not Grid.is_bridge(Vector2i(x, y)):
				bumps += 1
	t.eq(bumps, 0, "every walkable Lowmere tile centre is level ground")
	t.check(world.height_at(5, 17) > 0.9 and absf(world.height_at(5, 16)) < 0.01 and absf(world.height_at(5, 18)) < 0.01, "the bank rises on its own row only")
	var outside := 0
	for mi: MeshInstance3D in world.find_children("Escarpment*", "MeshInstance3D", false, false):
		var verts: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for v: Vector3 in verts:
			var p := mi.global_transform * v
			var in_gap := absf(p.x - Grid.SOUTH_GATE.x) < 0.5 or absf(p.x - Grid.RIVER_X) < 0.5
			if absf(p.z - Grid.ESCARPMENT_Y) > 0.5 or in_gap or p.x < -0.5 or p.x > Grid.WIDTH - 0.5:
				outside += 1
	t.eq(outside, 0, "every crag and post stays on the escarpment cells, clear of the gate and the gorge")
	t.eq(world.south_gate_leaves.size(), 2, "two leaves hang in the gap")
	world.set_south_gate_open(true)
	for k in 20:
		world._process(0.1)
	t.check(world.south_gate_swing() > 0.99 and absf(world.south_gate_leaves[0].rotation.y) > 1.5, "an opened gate swings into Lowmere")
	var south_deck := world.find_children("SouthBridge*", "MeshInstance3D", false, false).filter(func(m: MeshInstance3D) -> bool: return absf(m.get_aabb().get_center().z - Grid.SOUTH_BRIDGE.y) < 0.5)
	t.check(not south_deck.is_empty(), "a second bridge spans the river at y = 23")
	world.free()


func test_lowmere_marsh_rocks_and_mist() -> void:
	var world := _world()
	for tile: Vector2i in [Vector2i(10, 20), Vector2i(10, 22), Vector2i(4, 23), Vector2i(20, 23), Vector2i(28, 23)]:
		var g := world.ground_at(tile.x, tile.y)
		t.check(g.r > 0.5 and g.a < 0.35 and g.b < 0.35, "the lane at %s stays trodden earth, not marsh or rock: %s" % [tile, g])
	var marsh := 0
	var rocky := 0
	for y in range(18, Grid.HEIGHT):
		for x in Grid.WIDTH:
			var g := world.ground_at(x, y)
			if x < 13 and g.a > 0.3:
				marsh += 1
			if x > 17 and g.b > 0.3:
				rocky += 1
	t.check(marsh > 20, "wet marsh ground across western Lowmere (%d tiles)" % marsh)
	t.check(rocky > 20, "stony ground across eastern Lowmere (%d tiles)" % rocky)
	var pool := world.get_node_or_null("MarshPool") as MeshInstance3D
	t.check(pool != null and pool.position.x + 3.0 < -0.5, "the marsh pool lies west of the grid")
	t.check(world.height_at(WorldBuilder.MARSH_POOL.x, WorldBuilder.MARSH_POOL.y) < -0.2, "the pool sits in a hollow under its water")
	var on_lane := 0
	var on_site := 0
	var at_centre := 0
	var blades := 0
	for mi: MeshInstance3D in world.find_children("Lowmere*", "MeshInstance3D", false, false):
		var verts: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for v: Vector3 in verts:
			var p := mi.global_transform * v
			if world.lane_weight(p.x, p.z, false) > 0.05:
				on_lane += 1
			for site: Vector2i in WorldBuilder.LOWMERE_SITES:
				if Vector2(p.x, p.z).distance_to(Vector2(site)) < 0.85:
					on_site += 1
			var tile := Vector2i(roundi(p.x), roundi(p.z))
			if p.y > 0.1 and Grid.in_bounds(tile) and Grid.is_walkable(tile):
				blades += 1
				if Vector2(p.x, p.z).distance_to(Vector2(tile)) < 0.25:
					at_centre += 1
	t.check(blades > 500, "reed clumps stand in the marsh (%d blade vertices)" % blades)
	t.eq(on_lane, 0, "no reed or stone lies on a Lowmere lane")
	t.eq(on_site, 0, "proposed resource tiles stay clear of reeds and stones")
	t.eq(at_centre, 0, "reeds keep to tile corners, clear of every tile centre")
	for ob: Vector3 in world.obstacles:
		t.check(ob.y < Grid.ESCARPMENT_Y + 0.6 or Grid.is_hollow_rock(Vector2i(roundi(ob.x), roundi(ob.y))), "Lowmere adds no obstacles but the hollow's rock (%s)" % ob)
	t.eq(world.marsh_mist.size(), 16, "sixteen low mist cards")
	for card: MeshInstance3D in world.marsh_mist:
		var p := card.position
		t.check(p.z > Grid.ESCARPMENT_Y and p.x < 14.0 and p.y - maxf(world.height_at(p.x, p.z), 0.0) < 0.8, "mist hangs low over the marsh at %s" % p)
		t.eq(card.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "mist casts no shadow")
		t.check(card.material_override == world.mist_material, "every card uses the mist shader")
	var uniforms := world.mist_material.shader.get_shader_uniform_list().map(func(u: Dictionary) -> String: return u.name)
	t.check(uniforms.has("density") and uniforms.has("soft_depth"), "the mist shader compiles: %s" % [uniforms])
	var terrain_uniforms := (world.get_node("Terrain").material_override as ShaderMaterial).shader.get_shader_uniform_list().map(func(u: Dictionary) -> String: return u.name)
	t.check(terrain_uniforms.has("rock_tint") and terrain_uniforms.has("rock_moss"), "the terrain shader compiles with its rock weathering")
	t.eq(world.mist_material.get_shader_parameter("density"), WorldBuilder.MIST_DENSITY.clear, "clear weather starts with a thin mist")
	world.set_mist_weather("mist")
	world._process(1.0)
	var easing: float = world.mist_material.get_shader_parameter("density")
	t.check(easing > WorldBuilder.MIST_DENSITY.clear and easing < WorldBuilder.MIST_DENSITY.mist, "mist eases in rather than snapping")
	for k in 40:
		world._process(0.5)
	t.check(is_equal_approx(world.mist_material.get_shader_parameter("density"), WorldBuilder.MIST_DENSITY.mist), "and settles at the misty-weather density")
	world.free()


func test_lowmere_vistas_stay_open() -> void:
	var world := _world()
	var marsh_trees := 0
	var hill_trees := 0
	for s: Vector3 in world.tree_spots:
		var edge := Vector2(clampf(s.x, -0.5, Grid.VALLEY_WIDTH - 0.5), clampf(s.y, -0.5, Grid.HEIGHT - 0.5))
		if s.y > Grid.ESCARPMENT_Y + 0.6 and edge.distance_to(Vector2(s.x, s.y)) < 10.0:   # the near view from Lowmere
			if s.x < Grid.RIVER_X + 2.0:
				marsh_trees += 1
			else:
				hill_trees += 1
	t.check(marsh_trees <= 3, "the near marsh beyond the fences is open water and reed, not woodland (%d trees)" % marsh_trees)
	t.check(hill_trees <= 6, "the near eastern hills are only thinly wooded (%d trees)" % hill_trees)
	var pools := world.find_children("MarshPool*", "MeshInstance3D", false, false)
	t.eq(pools.size(), WorldBuilder.MARSH_POOLS.size(), "every marsh pool has water")
	for c: Vector2 in WorldBuilder.MARSH_POOLS:
		var near := Vector2(clampf(c.x, -0.5, Grid.VALLEY_WIDTH - 0.5), clampf(c.y, -0.5, Grid.HEIGHT - 0.5))
		t.check(near.distance_to(c) > 3.2, "pool at %s lies clear of the grid" % c)
	t.check(world.lane_weight(1.0, 23.0) < 0.05, "the Lowmere track gives out before the west fence")
	t.check(world.lane_weight(33.0, 23.0) > 0.3 and world.lane_weight(35.0, 23.0) < 0.05, "and in the east leads just into the mouth of Bellglass Hollow")
	t.check(world.lane_weight(29.5, 23.0) > 0.3 and world.lane_weight(2.0, 23.0) > 0.3, "and narrows as it goes")
	var cairn := 0
	for mi: MeshInstance3D in world.find_children("Lowmere*", "MeshInstance3D", false, false):
		for v: Vector3 in (mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			if Vector2(v.x, v.z).distance_to(WorldBuilder.HILL_CAIRN) < 1.0 and v.y > world.height_at(v.x, v.z) + 0.6:
				cairn += 1
	t.check(cairn > 0, "a cairn on the hill shoulder marks the mouth of Bellglass Hollow")
	t.check(world.height_at(WorldBuilder.HILL_CAIRN.x, WorldBuilder.HILL_CAIRN.y) > world.height_at(-3.0, 26.0) + 0.8, "the eastern hills rise above the western marsh")
	world.free()


func test_bracken_rise_and_the_starwell_gate() -> void:
	t.eq([Grid.VALLEY_WIDTH, Grid.WIDTH, Grid.HEIGHT], [33, 56, 29], "the valley reaches x = 32, Larkcross x = 55 and, with Lowmere, y = 28")
	var solids := Grid.permanent_solids()
	var ridge: Array[Vector2i] = []
	for y in 7:
		ridge.append(Vector2i(27, y))
	for x: int in [28, 30, 31, 32]:
		ridge.append(Vector2i(x, 6))
	var houses := solids.filter(func(p: Vector2i) -> bool: return Grid.is_house(p))
	t.eq(solids.size(), 207, "207 permanent solid tiles: 29 in the village, 31 escarpment rocks, 18 in the hollow and 129 in Larkcross")
	t.eq(solids.filter(func(p: Vector2i) -> bool: return Grid.is_hollow_rock(p)).size(), 18, "8 wall rocks beside the mouth and 10 pillars")
	t.eq(houses.size(), 18, "18 of them are the two cottages")
	for p: Vector2i in ridge:
		t.check(solids.has(p) and Grid.is_ridge(p), "ridge stone at %s" % p)
	t.check(not Grid.is_ridge(Grid.GATE) and not solids.has(Grid.GATE) and Grid.is_walkable(Grid.GATE), "the gate is not a permanent solid")
	for x in Grid.VALLEY_WIDTH:
		t.check(Grid.is_walkable(Vector2i(x, 8)), "east road tile (%d, 8) open" % x)
	t.check(Grid.region_of(Vector2i(Grid.VALLEY_WIDTH, 8)) == "larkcross" and Grid.is_walkable(Vector2i(55, 8)) and not Grid.in_bounds(Vector2i(56, 8)), "the road runs on into Larkcross and leaves the grid at x = 56")
	for y in range(6, 9):
		t.check(Grid.is_walkable(Vector2i(29, y)), "north spur (29, %d) open" % y)
	t.eq([Grid.region_of(Vector2i(10, 8)), Grid.region_of(Vector2i(21, 8)), Grid.region_of(Vector2i(30, 3))], ["bellwater", "bracken", "starwell"], "regions")
	t.check(not Grid.find_path(Vector2i(10, 8), Vector2i(30, 3)).is_empty(), "the Starwell is reachable through an open gate")
	t.check(Grid.find_path(Vector2i(10, 8), Vector2i(30, 3), {Grid.GATE: "gate"}).is_empty(), "and sealed while the gate is locked")
	var world := _world()
	# Flat walkable ground everywhere on the grid, the new east included.
	var bumps := 0
	for y in Grid.HEIGHT:
		for x in Grid.WIDTH:
			var tile := Vector2i(x, y)
			if not Grid.is_walkable(tile) or tile == Grid.BRIDGE or tile == Grid.EAST_POND:
				continue
			for o: Vector2 in [Vector2.ZERO, Vector2(0.45, 0.45), Vector2(-0.45, 0.45), Vector2(0.45, -0.45), Vector2(-0.45, -0.45)]:
				if absf(x + o.x - Grid.RIVER_X) > 0.8 and absf(world.height_at(x + o.x, y + o.y)) > 0.001:   # river banks slope by design
					bumps += 1
	t.eq(bumps, 0, "every walkable tile is flat ground (river banks aside)")
	t.check(world.height_at(27, 3) > 0.5 and world.height_at(Grid.EAST_POND.x, Grid.EAST_POND.y) < -0.2, "rock rises under the ridge; the dace pool dips")
	t.check(world.height_at(27, 2.5) > 0.5 and world.height_at(30.5, 6) > 0.5, "the ridge rock runs on unbroken between ridge cells")
	# The drystone wall is continuous, yet every stone stays inside the ridge
	# cells (or beyond the fence); the gate cell and its neighbours stay clear.
	var stray := 0
	var covered := {}
	t.check(world.ridge_meshes.size() >= 3, "ridge meshes committed")
	for mi: MeshInstance3D in world.ridge_meshes:
		var faces: PackedVector3Array = mi.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var box := AABB(faces[i], Vector3.ZERO).expand(faces[i + 1]).expand(faces[i + 2])
			if box.position.y < 0.7 and box.end.y > 0.7:
				# Project onto each run's axis: the x = 27 run and the y = 6 run.
				if box.position.x >= Grid.RIDGE_X - 0.5 and box.end.x <= Grid.RIDGE_X + 0.5:
					for qz in range(ceili(box.position.z * 4.0), floori(box.end.z * 4.0) + 1):
						covered[Vector2i(Grid.RIDGE_X * 4, qz)] = true
				if box.position.z >= Grid.RIDGE_Y - 0.5 and box.end.z <= Grid.RIDGE_Y + 0.5:
					for qx in range(ceili(box.position.x * 4.0), floori(box.end.x * 4.0) + 1):
						covered[Vector2i(qx, Grid.RIDGE_Y * 4)] = true
			for v: Vector3 in [faces[i], faces[i + 1], faces[i + 2]]:
				if v.y < 0.05 or v.y > 2.2:
					continue   # the flush mosaic and the overhead lintel
				var cell := Vector2i(roundi(v.x), roundi(v.z))
				if Grid.in_bounds(cell) and not WorldBuilder._banked(cell):   # the ridge or the town wall
					stray += 1
	t.eq(stray, 0, "no ridge stone reaches a walkable cell")
	var gaps := 0
	for tile: Vector2i in ridge:
		var vertical := tile.x == Grid.RIDGE_X
		for q in range(-2, 3):   # quarter-cell steps out to both cell edges
			var dir := Vector2i(0, signi(q)) if vertical else Vector2i(signi(q), 0)
			if absi(q) == 2 and Grid.in_bounds(tile + dir) and not Grid.is_ridge(tile + dir):
				continue   # the wall ends at the gate and at walkable ground
			var key := Vector2i(tile.x * 4, tile.y * 4 + q) if vertical else Vector2i(tile.x * 4 + q, tile.y * 4)
			if not covered.has(key):
				gaps += 1
	t.eq(gaps, 0, "the wall has no gaps between its stones")
	# The road, the spur and the gate stay clear of every prop and building.
	for ob: Vector3 in world.obstacles:
		var near := Vector2(clampf(ob.x, Grid.GATE.x - 0.5, Grid.GATE.x + 0.5), clampf(ob.y, Grid.GATE.y - 0.5, Grid.GATE.y + 0.5))
		t.check(near.distance_to(Vector2(ob.x, ob.y)) >= ob.z, "prop at (%.2f, %.2f) clear of the gate" % [ob.x, ob.y])
	for f: Rect2 in world.footprints:
		t.check(f.position.x > Grid.VALLEY_WIDTH - 0.5 or f.end.x < 20.5 or f.end.y < -0.5 or f.position.y > 16.5, "no building inside Bracken Rise (%s)" % f)
	t.check(world.lane_weight(32, 8) > 0.5 and world.lane_weight(40, 8) > 0.5, "the cobbled road runs east past the fence")
	t.check(world.lane_weight(29, 7) > 0.5 and world.lane_weight(29, 4) > 0.5, "the spur climbs to and through the gate")
	# Lanterns light the gate at dusk; the leaves swing with the server state.
	t.eq(world.gate_lanterns.size(), 2, "two gate lanterns")
	for l: Vector3 in world.gate_lanterns:
		t.check(world.lamps.has(l), "gate lantern lit with the street lamps")
	t.eq(world.atmosphere.lamp_lights.size(), world.lamps.size(), "every lamp has a night light")
	t.eq(world.gate_swing(), 0.0, "gate starts closed")
	for leaf: Node3D in world.gate_leaves:
		var parts := leaf.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D)
		t.check(parts.size() >= 2, "%s is planked oak with ironwork (%d meshes)" % [leaf.name, parts.size()])
		for mi: MeshInstance3D in parts:
			var box := mi.global_transform * mi.get_aabb()
			t.check(box.position.x >= Grid.GATE.x - 0.58 and box.end.x <= Grid.GATE.x + 0.58 and absf(box.get_center().z - Grid.GATE.y) < 0.1 and box.end.y < 2.5, "%s closes inside the gateway (%s)" % [leaf.name, box])
	world.set_gate_open(true)
	for i in 30:
		world._process(0.1)
	t.check(is_equal_approx(world.gate_swing(), 1.0) and absf(absf(world.gate_leaves[0].rotation.y) - PI * 0.5) < 0.01, "an open gate swings both leaves back")
	var tip := world.gate_leaves[0].to_global(Vector3(0.54, 0, 0))
	t.check(tip.z < Grid.GATE.y, "leaves open into the Starwell, off the road side")
	world.set_gate_open(false)
	for i in 30:
		world._process(0.1)
	t.eq(world.gate_swing(), 0.0, "and closes again")
	t.check(WorldBuilder.map_bounds.end.x >= Grid.VALLEY_WIDTH + 8, "the minimap terrain covers Bracken Rise")
	world.free()


## DEV-040: the millrace trail stands on tile corners and the bank, never on a
## tile centre, and shows only the stage the local journal gives it.
func _check_millrace(world: WorldBuilder) -> void:
	var trail := world.millrace
	t.check(trail != null and trail.get_parent() == world, "the millrace trail is built")
	for c: Vector2 in MillraceTrail.CLUMPS + [MillraceTrail.BASKET]:
		var tile := Vector2i(roundi(c.x), roundi(c.y))
		t.check(c.distance_to(Vector2(tile)) > 0.45, "reeds and basket keep off tile centre %s (%.2f)" % [tile, c.distance_to(Vector2(tile))])
		t.check(world.height_at(c.x, c.y) > -0.13, "%s stands above the water" % c)
	t.check(not trail.threads.visible and not trail.basket.visible and not trail.eyes.visible and trail.reeds.visible, "with no story only the reeds show")
	trail.apply("open")
	trail.set_minute(1300.0)
	trail._time = 1.0
	trail._update_eyes()
	t.check(trail.threads.visible and trail.eyes.visible and not trail.basket.visible, "open at night: threads and the eyes under the sluice")
	trail._time = 5.0
	trail._update_eyes()
	t.check(not trail.eyes.visible, "the eyes vanish under the paddles for a while")
	trail._time = 1.0
	trail.set_minute(720.0)
	t.check(not trail.eyes.visible, "no eyes by day")
	trail.set_minute(1300.0)
	trail.apply("found")
	t.check(trail.threads.visible and not trail.eyes.visible, "once the den is found the eyes are gone, the threads stay")
	trail.apply("done")
	t.check(trail.basket.visible and not trail.threads.visible, "complete: the basket of offcuts, no loose thread")
	var world_state := {"minute": 30, "weather": "clear"}
	trail.apply("open")
	world.set_world(world_state)
	t.check(is_equal_approx(trail.minute, 30.0) and trail.eyes.visible, "server time reaches the trail through set_world")
	trail.apply("")


## DEV-040: the sluice the Racehob lies on stands wholly in river tile (15, 1),
## with its beam above the water, so both challenge banks stay clear.
func _check_sluice(world: WorldBuilder) -> void:
	var parts := world.find_children("Sluice*", "MeshInstance3D", false, false)
	t.check(not parts.is_empty(), "the sluice is built")
	for mi: MeshInstance3D in parts:
		var box: AABB = mi.transform * mi.get_aabb()
		t.check(box.position.x > WorldBuilder.SLUICE.x - 0.5 and box.end.x < WorldBuilder.SLUICE.x + 0.5, "sluice stays within the river tile across (%.2f..%.2f)" % [box.position.x, box.end.x])
		t.check(box.position.z > WorldBuilder.SLUICE.y - 0.5 and box.end.z < WorldBuilder.SLUICE.y + 0.5, "sluice stays within the river tile along (%.2f..%.2f)" % [box.position.z, box.end.z])
		t.check(is_equal_approx(box.end.y, WorldBuilder.SLUICE_TOP), "the beam top is where the Racehob lies (%.3f)" % box.end.y)
		t.check(not _walkable_tile_hit(Vector2(box.get_center().x, box.get_center().z), 0.0) and Grid.is_river(Vector2i(WorldBuilder.SLUICE)), "the sluice stands in the river")
	for bank: Vector2i in [Vector2i(14, 1), Vector2i(16, 1)]:
		t.check(Grid.is_walkable(bank, {}), "challenge bank %s stays walkable" % bank)


func _check_horizon(world: WorldBuilder) -> void:
	var h := world.horizon
	t.check(h != null and h.get_node_or_null("FarLand") != null, "far land built")
	var arrays := ((h.get_node("FarLand") as MeshInstance3D).mesh as ArrayMesh).surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var seam_ok := true
	var inside := true
	var up := 0
	for i in verts.size():
		var v := verts[i]
		if Vector2(v.x, v.z).distance_to(Horizon.CENTRE) > Horizon.FAR_RADIUS + 0.5:
			inside = false
		if normals[i].y > 0.0:
			up += 1
		var on_edge := is_equal_approx(v.x, WorldBuilder.TERRAIN_MIN.x) or is_equal_approx(v.x, WorldBuilder.TERRAIN_MAX.x) or is_equal_approx(v.z, WorldBuilder.TERRAIN_MIN.y) or is_equal_approx(v.z, WorldBuilder.TERRAIN_MAX.y)
		if on_edge and absf(v.y - world.height_at(v.x, v.z)) > 0.001:
			seam_ok = false
	t.check(seam_ok, "far land meets the terrain edge exactly")
	t.check(inside, "far land stays inside the camera's far plane radius")
	t.check(up == verts.size(), "far land faces up (%d of %d)" % [up, verts.size()])
	var peak := 0.0
	for v in verts:
		peak = maxf(peak, v.y)
	t.check(peak > 40.0, "mountains rise on the horizon (peak %.0f m)" % peak)
	t.check(h.tree_count > 300, "distant tree belts (%d)" % h.tree_count)
	for nm in ["FarConifers", "FarBroadleaves"]:
		for xf: Transform3D in (h.get_node(nm).get_meta("transforms") as Array):
			var o := xf.origin
			if absf(o.x - Horizon.RIVER_X) < 6.0 or absf(o.z - Horizon.ROAD_Z) < 4.0:
				t.check(false, "%s tree at %s blocks the far river or road" % [nm, o])
	t.check(world.horizon.far_height(Horizon.RIVER_X, 120.0) < Horizon.WATER_Y, "far river channel stays below the water")
	var edge := Horizon.RIVER_HALF + 0.5   # the far river plane's half width
	for z: float in [-150.0, -60.0, -20.0, 50.0, 80.0, 120.0, 170.0]:
		for side: float in [-1.0, 1.0]:
			t.check(world.horizon.far_height(Horizon.RIVER_X + side * edge, z) > Horizon.WATER_Y + 0.1, "land covers the far river's edge at z %s" % z)
		t.check(world.horizon.far_height(Horizon.RIVER_X, z) < Horizon.WATER_Y, "and the channel stays wet at z %s" % z)


func _check_quality(world: WorldBuilder) -> void:
	var grass: MultiMeshInstance3D = world.get_node("Grass").get_child(0)
	var full := grass.multimesh.instance_count
	var range_high := grass.visibility_range_end
	var low := Quality.apply("low", world, null)
	t.eq(low.level, "low", "low preset applied")
	t.check(grass.multimesh.visible_instance_count > 0 and grass.multimesh.visible_instance_count < full, "low thins the grass (%d of %d)" % [grass.multimesh.visible_instance_count, full])
	t.check(grass.visibility_range_end < range_high, "low shortens grass reach")
	t.check(not world.atmosphere.env.ssil_enabled and not world.atmosphere.env.volumetric_fog_enabled, "low drops SSIL and volumetric fog")
	t.check(not world.atmosphere.lamps_enabled and is_equal_approx(world.atmosphere.rain_scale, 0.35), "low trims lamps and rain")
	var tree: GeometryInstance3D = world.get_node("Forest").get_child(0)
	t.eq(tree.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "low turns off forest shadows")
	t.eq(world.atmosphere.sun.directional_shadow_mode, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "low uses two shadow splits")
	Quality.apply("high", world, null)
	t.eq(grass.multimesh.visible_instance_count, -1, "high shows all grass")
	t.check(is_equal_approx(grass.visibility_range_end, range_high), "high restores grass reach")
	t.check(world.atmosphere.env.ssil_enabled and world.atmosphere.lamps_enabled, "high restores SSIL and lamps")
	t.check(tree.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "high restores forest shadows")
	t.eq(Quality.apply("bogus", world, null).level, "high", "unknown level falls back to high")
	var path := "user://test_graphics.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	t.eq(Quality.load_level(path), "high", "default without a settings file")
	t.check(Quality.save_level("medium", path) and Quality.load_level(path) == "medium", "saved level reloads")
	t.check(not Quality.save_level("max", path) and Quality.load_level(path) == "medium", "invalid level not saved")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	t.eq(Quality.chosen(PackedStringArray(["--quality=ultra"])), "ultra", "--quality overrides for a run")
	t.eq(Quality.next("ultra"), "low", "levels cycle")


func _check_occlusion(world: WorldBuilder) -> void:
	var occ := world.occlusion
	t.check(occ.entries.size() >= 9, "houses and bell tower register for occlusion (%d)" % occ.entries.size())
	for e in occ.entries:
		t.check(not (e.meshes as Array).is_empty(), "%s has meshes to fade" % (e.node as Node).name)
	# player south of the west contract house (tile 4,7)
	occ.update(Vector3(4, 6, -2), Vector3(4, 1, 7))
	var names: Array[String] = []
	for n in occ.faded():
		names.append(String(n.name))
	t.check(names.size() == 1, "camera behind the west house fades one building (%s)" % [names])
	occ.update(Vector3(4, 6, 13), Vector3(4, 1, 7))
	t.check(occ.faded().is_empty(), "open view fades nothing")
	occ.update(Vector3(4, 40, -2), Vector3(4, 1, 7))
	t.check(occ.faded().is_empty(), "a high camera looks over the roof")
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.look_at_from_position(Vector3(4, 6, 13), Vector3(4, 1, 7))
	var f: Variant = Occlusion.focus_of(cam)
	t.check(f != null and (f as Vector3).distance_to(Vector3(4, 1, 7)) < 0.01, "focus is where the camera ray meets player height")
	cam.look_at_from_position(Vector3(4, 6, 13), Vector3(4, 9, 7))
	t.check(Occlusion.focus_of(cam) == null, "upward camera has no focus")
	# Fern at Iven's window (12,4), camera east of her at pitch 20 looking at
	# her chest: the ray reaches player height inside CottageEast, behind her.
	var fern := Node3D.new()
	world.add_child(fern)
	fern.global_position = Grid.tile_to_world(Vector2i(12, 4))
	var chest := fern.global_position + Vector3(0, 1.3, 0)
	var eye := chest + Vector3(cos(deg_to_rad(20.0)), sin(deg_to_rad(20.0)), 0) * 4.2
	cam.look_at_from_position(eye, chest)
	occ.update(eye, Occlusion.focus_of(cam))
	t.check(_faded_names(occ).has("CottageEast"), "the old ray end lands in the cottage behind the villager")
	occ.update(eye, Occlusion.line_end(cam, fern))
	t.check(not _faded_names(occ).has("CottageEast"), "ending the line at the villager keeps the cottage behind them solid (%s)" % [_faded_names(occ)])
	t.check((Occlusion.line_end(cam, null) as Vector3).is_equal_approx(Occlusion.focus_of(cam)), "without a villager the camera ray is used")
	occ.update(Vector3(4, 6, -2), Occlusion.line_end(cam, _at(world, Vector2i(4, 7))))
	t.eq(_faded_names(occ).size(), 1, "a cottage between the camera and the villager still fades")
	# Name tags: hidden whole behind CottageEast's walls, shown beside them.
	var behind := Vector3(7.6, 2.1, 4.0)
	var beside := Grid.tile_to_world(Vector2i(12, 3)) + Vector3(-0.3, 2.1, -0.64)
	t.check(occ.walled(eye, behind), "a name behind the cottage is walled off")
	t.check(not occ.walled(eye, beside), "a name by the wall, under the eaves, is not")
	var nella := CharacterView.new()
	world.add_child(nella)
	nella.setup("Nella Vey", false, Vector2i(7, 4))
	nella.global_position = Vector3(behind.x, 0, behind.z)
	var tag: Label3D = nella.find_children("*", "Label3D", false, false)[0]
	occ.hide_tags(eye)
	t.check(not tag.visible, "her tag is hidden whole, never cut at the wall edge")
	occ.update(Vector3(4, 6, 13), Vector3(4, 1, 7))
	occ.hide_tags(Vector3(10, 30, 14))
	t.check(tag.visible, "and shown again from a camera that sees over the roof")
	for e in occ.entries:
		if String((e.node as Node).name) == "CottageEast":
			e.target = Occlusion.FADED
	occ.hide_tags(eye)
	t.check(tag.visible, "a faded cottage lets the name through")
	nella.free()
	fern.free()
	occ.update(Vector3(4, 6, 13), Vector3(4, 1, 7))


func _at(world: WorldBuilder, tile: Vector2i) -> Node3D:
	var n := Node3D.new()
	world.add_child(n)
	n.global_position = Grid.tile_to_world(tile)
	return n


func _faded_names(occ: Occlusion) -> Array[String]:
	var names: Array[String] = []
	for n in occ.faded():
		names.append(String(n.name))
	return names


func test_camera_looks_up_at_near_zoom() -> void:
	var rig := CameraRig.new()
	t.root.add_child(rig)
	rig.focus = Vector3(10, 1.3, 8)
	rig._dist_goal = CameraRig.MIN_DIST
	rig._pitch_goal = -90.0
	for i in 60:
		rig._apply(0.5)
	var fwd := -rig.camera.global_basis.z
	t.check(absf(rig.pitch - CameraRig.LOOK_UP_PITCH) < 0.5, "closest zoom tilts to the look-up limit (%.1f)" % rig.pitch)
	t.check(fwd.y > 0.4, "closest zoom looks up into the sky (%s)" % fwd)
	t.check(rig.camera.global_position.y >= rig.focus.y + 0.2, "the camera stays above the focus while looking up")
	rig._dist_goal = 12.0
	for i in 60:
		rig._apply(0.5)
	fwd = -rig.camera.global_basis.z
	t.check(rig.pitch >= 21.0 and fwd.y < -0.3, "zooming out returns to an elevated view (%.1f)" % rig.pitch)
	t.eq(rig.min_pitch_for(CameraRig.MIN_DIST + 4.0), lerpf(CameraRig.MIN_PITCH, 22.0, 0.5), "mid zoom keeps its old tilt limit")
	rig.free()


func test_other_name_tags_respect_walls() -> void:
	var me := CharacterView.new()
	var nella := CharacterView.new()
	t.root.add_child(me)
	t.root.add_child(nella)
	me.setup("Fern", true, Vector2i(12, 4))
	nella.setup("Nella Vey", false, Vector2i(9, 5))
	var mine := me.find_children("*", "Label3D", false, false)
	var hers := nella.find_children("*", "Label3D", false, false)
	t.check(mine.size() == 1 and (mine[0] as Label3D).no_depth_test and not mine[0].is_in_group(Occlusion.TAGS), "your own name stays on top and is never hidden by walls")
	t.check(hers.size() == 1 and (hers[0] as Label3D).no_depth_test and hers[0].is_in_group(Occlusion.TAGS), "another name draws whole and is checked against walls")
	me.free()
	nella.free()


func test_worn_gear_shows_on_the_villager() -> void:
	var view := CharacterView.new()
	t.root.add_child(view)
	view.setup("Fern", true, Vector2i(10, 8))
	var gear := GearView.new()
	gear.attach(view)
	var coat_before: Color = gear.part_color("Coat")
	gear.apply({"hand": "tidebrand", "trinket": "", "body": "reed_coat", "amulet": "toll_amulet", "boots": "fen_boots", "gloves": "kiln_gloves", "cape": "wake_cape"})
	var shown := gear.pieces()
	shown.sort()
	t.eq(shown, ["kiln_gloves", "tidebrand", "toll_amulet"], "rigid pieces mounted on bones")
	t.eq(gear.part_color("Coat"), Color("7c8a4a"), "reed coat recolours the coat")
	t.eq(gear.part_color("Cape"), Color("2a5873"), "wake cape recolours the mantle")
	t.eq(gear.part_color("Hide"), Color("5a5236"), "fen boots recolour the leather")
	var blade: Node3D = gear._pieces["tidebrand"]
	t.eq((blade as BoneAttachment3D).bone_name, "WristR", "blade carried in the right hand")
	t.check(view.find_children("GloveR", "BoneAttachment3D", true, false).size() == 1 and view.find_children("GloveL", "BoneAttachment3D", true, false).size() == 1, "a glove on each wrist")
	view.set_server_state(Vector2i(10, 8), "gather")
	gear._process(0.1)
	t.check(not blade.visible, "the blade is put away while gathering")
	view.set_server_state(Vector2i(10, 8), "idle")
	gear._process(0.1)
	t.check(blade.visible, "and carried again when idle")
	gear.apply({"hand": "reed_staff", "trinket": "", "body": ""})
	await t.process_frame
	t.eq(gear.pieces(), ["reed_staff"], "removed pieces are taken off")
	t.eq(gear.part_color("Coat"), coat_before, "removing the coat restores the villager's own colour")
	t.check(view.find_children("GloveR", "BoneAttachment3D", true, false).is_empty(), "gloves removed from both wrists")
	view.free()


func test_dye_and_worn_gear_share_the_coat() -> void:
	var view := CharacterView.new()
	t.root.add_child(view)
	view.setup("Fern", true, Vector2i(10, 8))
	var gear := GearView.new()
	gear.attach(view)
	var home_coat: Color = gear.part_color("Coat")
	var home_cape: Color = gear.part_color("Cape")
	var madder := Color(CharacterView.DYES["madder"])
	var blue := Color(CharacterView.DYES["kingfisher"])
	view.set_dye("madder")
	t.eq(gear.part_color("Coat"), madder, "a dye recolours the coat")
	gear.apply({"trinket": "badge"})
	t.eq(gear.part_color("Coat"), madder, "equipping a badge keeps the dyed coat")
	gear.apply({})
	t.eq(gear.part_color("Coat"), madder, "and so does taking the badge off")
	gear.apply({"body": "reed_coat", "gloves": "kiln_gloves"})
	t.eq(gear.part_color("Coat"), Color("7c8a4a"), "a reed coat worn over a dye shows the reed coat")
	t.eq(gear.part_color("Cape"), madder.darkened(0.36), "the uncovered cape keeps the dye")
	view.set_dye("kingfisher")
	t.eq(gear.part_color("Coat"), Color("7c8a4a"), "changing dye keeps the worn reed coat")
	t.eq(gear.part_color("Cape"), blue.darkened(0.36), "and recolours the uncovered cape")
	t.eq(gear.pieces(), ["kiln_gloves"], "changing dye keeps the gloves on")
	gear.apply({"gloves": "kiln_gloves"})
	t.eq(gear.part_color("Coat"), blue, "taking the coat off shows the current dye, not an older one")
	gear.apply({"cape": "wake_cape", "trinket": "badge"})
	view.set_dye("home")
	t.eq(gear.part_color("Cape"), Color("2a5873"), "the wake cape stays over a change back to home")
	t.eq(gear.part_color("Coat"), home_coat, "home restores the villager's own coat")
	gear.apply({})
	t.eq(gear.part_color("Cape"), home_cape, "and the villager's own mantle once the cape is off")
	view.free()


func _bone_xf(view: CharacterView, bone: String) -> Transform3D:
	return view._rig.global_transform * view._rig.get_bone_global_pose(view._rig.find_bone(bone))


func _bone_at(view: CharacterView, bone: String) -> Vector3:
	return _bone_xf(view, bone).origin


## Sample a held item over an idle second and a walked stride.
func _carry_samples(view: CharacterView, gear: GearView, probe: Callable) -> Array:
	var out := []
	for walking in [false, true]:
		for i in 40:
			var target := Grid.tile_to_world(view.tile)
			if walking and Vector2(target.x - view.position.x, target.z - view.position.z).length() < 1.5:
				view.set_server_state(view.tile + Vector2i(1, 0), "idle")   # keep walking
			gear._process(0.025)
			view._process(0.025)
			if i >= 10:
				out.append(probe.call())
	return out


func _segment_distance(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var k := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return p.distance_to(a + ab * k)


func test_gear_has_its_own_carry_motion() -> void:
	var view := CharacterView.new()
	t.root.add_child(view)
	view.setup("Fern", true, Vector2i(10, 8))
	var gear := GearView.new()
	gear.attach(view)
	gear.apply({"hand": "reed_staff"})
	gear._process(0.0)
	t.eq(view.carry, "reed_staff", "the villager knows it holds the staff")
	var holder: Node3D = gear._pieces["reed_staff"].get_child(0)
	var shaft: MeshInstance3D = holder.get_child(0)
	var worst_tilt := 1.0
	var lowest := 9.0
	var highest := -9.0
	for s: Array in _carry_samples(view, gear, func() -> Array:
			var xf := _bone_xf(view, "WristR") * holder.transform * shaft.transform
			var axis := xf.basis.y.normalized()
			var foot := xf.origin - axis * 0.85 * signf(axis.y)
			return [absf(axis.y), foot.y - view.global_position.y]):
		worst_tilt = minf(worst_tilt, s[0])
		lowest = minf(lowest, s[1])
		highest = maxf(highest, s[1])
	t.check(worst_tilt > 0.9, "the staff stays upright, idle and walking (worst cos %.2f)" % worst_tilt)
	t.check(lowest > -0.08 and highest < 0.4, "its foot stays near the ground, never through it (%.2f..%.2f m)" % [lowest, highest])
	var orb: Node3D = holder.get_child(1)
	var orb_at := (_bone_xf(view, "WristR") * holder.transform * orb.transform).origin
	t.check(orb_at.y > _bone_at(view, "Head").y - 0.35, "the glass head rides near head height (%.2f vs head %.2f)" % [orb_at.y, _bone_at(view, "Head").y])

	view.position = Grid.tile_to_world(view.tile)
	gear.apply({"hand": "tidebrand"})
	gear._process(0.0)
	t.eq(view.carry, "tidebrand", "and switches to the blade pose")
	var blade_holder: Node3D = gear._pieces["tidebrand"].get_child(0)
	var nearest := 9.0
	var tip_low := 9.0
	var ahead := 0
	var samples := _carry_samples(view, gear, func() -> Array:
			var hold := _bone_xf(view, "WristR") * blade_holder.transform
			var tip := hold * Vector3(0, -0.66, 0)
			var hand := hold.origin
			var thigh := _segment_distance(tip, _bone_at(view, "HipR"), _bone_at(view, "KneeR"))
			var shin := _segment_distance(tip, _bone_at(view, "KneeR"), _bone_at(view, "AnkleR"))
			return [minf(thigh, shin), tip.y - view.global_position.y, view.to_local(tip).z > view.to_local(hand).z])
	for s: Array in samples:
		nearest = minf(nearest, s[0])
		tip_low = minf(tip_low, s[1])
		ahead += 1 if s[2] else 0
	t.check(nearest > 0.06, "the blade point stays clear of the right leg (closest %.3f m)" % nearest)
	t.check(tip_low > 0.05, "and never touches the ground (lowest %.2f m)" % tip_low)
	t.check(ahead == samples.size(), "carried point forward (%d of %d)" % [ahead, samples.size()])
	view.position = Grid.tile_to_world(view.tile)
	view.set_server_state(view.tile, "gather")
	for i in 20:
		view._process(0.05)
	gear._process(0.1)
	t.check(not gear._pieces["tidebrand"].visible and view.carry == "tidebrand", "put away while gathering")
	gear.apply({})
	gear._process(0.0)
	t.eq(view.carry, "", "an empty hand walks normally")
	view.free()


func test_sound_effects_are_synthesised_cleanly() -> void:
	var seen := {}
	for id: String in Sfx.SOUNDS:
		var wav := Sfx.make(id)
		t.check(wav != null and wav.format == AudioStreamWAV.FORMAT_16_BITS and wav.mix_rate == Sfx.RATE and not wav.stereo, "%s is 16-bit mono" % id)
		var count: int = wav.data.size() / 2
		t.check(count > int(0.15 * Sfx.RATE) and count < int(1.5 * Sfx.RATE), "%s lasts %.2f s" % [id, float(count) / Sfx.RATE])
		var peak := 0
		for i in count:
			peak = maxi(peak, absi(wav.data.decode_s16(i * 2)))
		t.check(peak > 20000 and peak < 32000, "%s is loud enough without clipping (peak %d)" % [id, peak])
		t.check(absi(wav.data.decode_s16(0)) < 200 and absi(wav.data.decode_s16((count - 1) * 2)) < 200, "%s starts and ends without a click" % id)
		t.eq(Sfx.make(id).data, wav.data, "%s is the same every run" % id)
		seen[wav.data.slice(0, 2000).hex_encode()] = id
	t.eq(seen.size(), Sfx.SOUNDS.size(), "every effect sounds different")
	t.eq(Sfx.make("nothing"), null, "unknown effects are not made")
	var sfx := Sfx.new()
	t.root.add_child(sfx)
	sfx.set_enabled(true, false)
	sfx.play("chop", Vector3(10, 0, 8))
	sfx.play("coin")
	sfx.play("roar")
	t.eq(Array(sfx.played), ["chop", "coin"], "known effects play, unknown ones are ignored")
	t.check(sfx.streams.has("chop") and not sfx.streams.has("level"), "effects are synthesised on first use")
	sfx.set_enabled(false, false)
	sfx.play("mine")
	t.eq(sfx.played.size(), 2, "nothing plays while sound is off")
	sfx.free()


func test_wildlife_stays_in_its_places() -> void:
	var land := WorldBuilder.new()
	var w := Wildlife.new()
	t.root.add_child(w)
	w.build(land.height_at, 77)
	var boat_ok := true
	var birds_high := true
	for i in 2400:   # two simulated minutes
		w._process(0.05)
		if absf(w.boat.position.x - Grid.RIVER_X) > 0.3 or w.boat.position.z < Wildlife.BOAT_Z.x - 0.01 or w.boat.position.z > Wildlife.BOAT_Z.y + 0.01:
			boat_ok = false
		for b in w.birds:
			if b.visible and b.position.y < 12.0:
				birds_high = false
	t.check(w.breaches.size() >= 4, "fish breached %d times in two minutes" % w.breaches.size())
	for p in w.breaches:
		t.check(land.height_at(p.x, p.z) < Wildlife.WATER_Y - 0.15 and absf(p.z - Grid.BRIDGE.y) > 1.9, "breach at %s is in open water" % p)
	t.check(boat_ok, "punt stays on the southern river")
	t.check(w.flocks_seen >= 1 and birds_high, "a flock crossed high over the village (%d)" % w.flocks_seen)
	var seen := w.flocks_seen
	w.set_conditions(1.0, "clear")
	w._flock_t = -1.0
	w._next_flock = 0.0
	w._process(0.05)
	t.check(w.flocks_seen == seen, "no birds at night")
	w.set_conditions(0.0, "rain")
	w._next_flock = 0.0
	w._process(0.05)
	t.check(w.flocks_seen == seen, "no birds in rain")
	w.free()
	land.free()


func test_atmosphere_follows_server_time_and_weather() -> void:
	var a := Atmosphere.new()
	t.root.add_child(a)
	a.build([Vector3(5, 2, -1)] as Array[Vector3])
	t.check(not a.has_server_time and is_equal_approx(a.minute, Atmosphere.DEFAULT_MINUTE), "holds the default hour without server time")
	a.set_world({"minute": 720.0, "day_seconds": 1440.0, "weather": "clear"})
	a._apply(0.0, true)
	t.check(a.sun.visible and a.sun.light_energy > 2.0 and a.night < 0.01, "noon: bright sun, no night")
	t.check(not a.moon.visible and not a.lamp_lights[0].visible, "noon: moon and lamps off")
	t.check(is_equal_approx(a.rate, 1.0), "day_seconds sets the clock rate")
	t.check(a.clock_text() == "12:00", "clock text %s" % a.clock_text())
	a.set_world({"minute": 60.0, "day_seconds": 1440.0, "weather": "clear"})
	a._apply(0.0, true)
	t.check(is_equal_approx(a.minute, 60.0), "a jump of hours snaps to the server")
	t.check(a.night > 0.95 and not a.sun.visible, "01:00 is night with the sun down")
	t.check(a.moon.visible and a.moon.shadow_enabled, "moon lights the night and casts the shadows")
	t.check(a.lamp_lights[0].visible and a.lamp_lights[0].light_energy > 1.0, "lamps glow at night")
	t.check(float(a.sky_mat.get_shader_parameter("night")) > 0.95, "sky shows stars at night")
	a.set_world({"minute": 64.0, "day_seconds": 1440.0, "weather": "clear"})
	t.check(a.minute > 60.0 and a.minute < 64.0, "small drift eases toward the server minute")
	a.set_world({"minute": 1438.0, "day_seconds": 1440.0})
	a.set_world({"minute": 2.0, "day_seconds": 1440.0})
	t.check(a.minute < 3.0 or a.minute > 1437.0, "midnight wrap eases the short way (%.1f)" % a.minute)
	var dawn := Atmosphere.sun_direction(Atmosphere.SUNRISE)
	var dusk_dir := Atmosphere.sun_direction(Atmosphere.SUNSET)
	t.check(dawn.x > 0.9 and absf(dawn.y) < 0.05 and dusk_dir.x < -0.9, "sun rises east and sets west")
	t.check(Atmosphere.sun_direction(720.0).z > 0.3, "noon sun stands in the southern sky")
	a.set_world({"minute": 1075.0, "day_seconds": 1440.0, "weather": "clear"})
	a._apply(0.0, true)
	t.check(a.dusk > 0.5, "sunset paints the horizon (dusk %.2f)" % a.dusk)
	a.set_world({"minute": 243.0, "day_seconds": 1440.0, "weather": "cloudy"})
	a._apply(0.0, true)
	var fill := a.env.ambient_light_energy * (1.0 - a.env.ambient_light_sky_contribution)
	t.check(fill >= 0.3 and a.moon.light_energy >= 0.2 and a.env.tonemap_exposure > 1.4, "cloudy 04:03 keeps a readable night fill (%.2f, moon %.2f)" % [fill, a.moon.light_energy])
	a.set_world({"minute": 720.0, "weather": "rain"})
	a._apply(0.0, true)
	t.check(a.weather == "rain" and a.rain.emitting and a.rain.amount_ratio > 0.9, "rain falls in rain weather")
	t.check(float(a.sky_mat.get_shader_parameter("cover")) > 0.9 and a.sun.light_energy < 0.6, "rain clouds over and dims the sun")
	a.set_world({"minute": 720.0, "weather": "mist"})
	a._apply(0.0, true)
	t.check(not a.rain.emitting and a.env.fog_density > 0.02, "mist thickens the fog and stops the rain")
	a.set_world({"minute": 720.0, "weather": "hail"})
	t.check(a.weather == "mist", "unknown weather keeps the current weather")
	a.set_world({"minute": 720.0, "day_seconds": 0})
	t.check(a.rate == 0.0, "missing day length freezes the clock")
	a.free()

func test_rowan_and_sunstone_have_their_own_models() -> void:
	var Nature := preload("res://assets/nature/harvest.gd")
	var holder := Node3D.new()
	t.root.add_child(holder)
	var alder: ArrayMesh = Nature.place(holder, "tree", 3, false).mesh
	var rowan: ArrayMesh = Nature.place(holder, "rowan", 3, false).mesh
	t.check(rowan != alder and rowan.get_surface_count() == 3, "a rowan has bark, leaves and berries (%d surfaces)" % rowan.get_surface_count())
	var berry := rowan.surface_get_material(2) as StandardMaterial3D
	t.check(berry != null and berry.albedo_color.r > 0.6 and berry.albedo_color.g < 0.3, "the berries are red")
	var box := rowan.get_aabb()
	var alder_box := alder.get_aabb()
	t.check(box.size.x < alder_box.size.x and box.size.z < alder_box.size.z, "a narrower crown than the alder (%s vs %s)" % [box.size, alder_box.size])
	t.check(box.end.y > 3.0 and box.end.y < 4.6, "a full-height tree that stays pickable (%.2f m)" % box.end.y)
	t.eq(Nature.place(holder, "rowan", 3, true).mesh.get_surface_count(), 2, "a felled rowan leaves a stump without berries")
	var copper: ArrayMesh = Nature.place(holder, "rock", 1, false).mesh
	var sun: ArrayMesh = Nature.place(holder, "sunstone", 1, false).mesh
	t.eq(copper.get_surface_count(), 1, "copper outcrop is rock only")
	t.eq(sun.get_surface_count(), 2, "sunstone adds amber crystals")
	var rock := sun.surface_get_material(0) as ShaderMaterial
	t.check(rock != null and rock.get_shader_parameter("sun") == true, "golden seams in the sunstone rock")
	var amber := sun.surface_get_material(1) as StandardMaterial3D
	t.check(amber.emission_enabled and amber.albedo_color.r > amber.albedo_color.b * 2.0, "crystals glow amber")
	var faces := sun.surface_get_arrays(1)[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var reach := 0.0
	for v: Vector3 in faces:
		reach = maxf(reach, Vector2(v.x, v.z).length())
	t.check(reach < 0.5, "crystals stay on the node's own tile (%.2f m)" % reach)
	var clear := 0
	for v: Vector3 in faces:
		if v.distance_to(Vector3(0, 0.35, 0)) > 0.45:
			clear += 1
	t.check(clear * 2 > faces.size(), "most of each crystal stands clear of the boulder (%d of %d)" % [clear, faces.size()])
	t.eq(Nature.place(holder, "sunstone", 1, true).mesh.get_surface_count(), 2, "a worked-out seam keeps a few shards")
	var view := ResourceNodeView.new()
	holder.add_child(view)
	view.setup("t5", "tree", Vector2i(24, 4), true, "rowan")
	t.check((view.get_child(0).get_child(0) as MeshInstance3D).mesh == rowan or (view.get_child(0).get_child(0) as MeshInstance3D).mesh.get_surface_count() == 3, "the rowan node uses the rowan model")
	holder.free()


func test_picks_never_reach_through_the_ground() -> void:
	var world := _world()
	var alder := ResourceNodeView.new()
	world.add_child(alder)
	alder.setup("t1", "tree", Vector2i(7, 7), true)
	# A low view from Lowmere toward the village alder passes into the escarpment bank.
	var origin := Vector3(7, 0.9, 22)
	var dir := (Vector3(7, 0.5, 7) - origin).normalized()
	t.check(alder.ray_distance(origin, dir) < 0.45, "without the ground the far alder would be picked")
	var ground := world.ray_ground(origin, dir)
	var hit := origin + dir * ground
	t.check(absf(hit.z - Grid.ESCARPMENT_Y) < 0.7 and hit.y > 0.3, "the ray meets the bank first (%s)" % hit)
	t.check(alder.ray_distance(origin, dir, Callable(), ground + 0.6) >= 0.45, "so the alder behind it is out of reach")
	var pool := ActivityView.new()
	world.add_child(pool)
	pool.setup({"id": "herbs1", "name": "Meadow herbs", "skill": "foraging", "x": 13, "y": 5, "ready": true})
	var from := Vector3(13, 0.9, 22)
	var to_pool := (pool.global_position + Vector3(0, 0.15, 0) - from).normalized()
	var blocked := world.ray_ground(from, to_pool)
	t.check(pool.ray_distance(from, to_pool) < 0.45 and pool.ray_distance(from, to_pool, blocked + 0.6) == INF, "nor a village herb patch behind the bank")
	var gorge := (Vector3(15, 0.0, 5) - Vector3(15, 0.9, 22)).normalized()
	t.check(world.ray_ground(Vector3(15, 0.9, 22), gorge) > 15.0, "while the river gorge leaves a clear view north")
	# An ordinary view from above the village still reaches the tree and its base.
	var eye := Vector3(10, 9, 14)
	for aim: Vector3 in [Vector3(7, 0.1, 7), Vector3(7, 1.5, 7), Vector3(7, 3.0, 7)]:
		var d := (aim - eye).normalized()
		var reach := world.ray_ground(eye, d) + 0.6
		t.check(alder.ray_distance(eye, d, Callable(), reach) < 0.45, "an open view still picks the alder at height %.1f" % aim.y)
	t.check(is_inf(world.ray_ground(Vector3(10, 5, 8), Vector3.UP)), "a ray into the sky never meets the ground")
	var highest := -INF
	for z in range(int(WorldBuilder.TERRAIN_MIN.y), int(WorldBuilder.TERRAIN_MAX.y) + 1):
		for x in range(int(WorldBuilder.TERRAIN_MIN.x), int(WorldBuilder.TERRAIN_MAX.x) + 1):
			highest = maxf(highest, world.height_at(x, z))
	t.check(highest < WorldBuilder.RAY_TOP, "no terrain rises above the ray ceiling (%.2f m)" % highest)
	t.check(Grid.world_to_tile(hit) == Vector2i(7, 17) and not Grid.is_walkable(Grid.world_to_tile(hit)), "a click on the bank lands on the solid bank tile, not beyond it")
	world.free()


func test_sight_stops_at_walls_and_unfaded_buildings() -> void:
	var world := _world()
	# Waist high across the Starwell wall at (31, 6): the ground is clear but
	# the drystone wall is in the way.
	var o := Vector3(31, 1.4, 9)
	var dir := (Vector3(31, 1.2, 3) - o).normalized()
	t.check(is_inf(world.ray_ground(o, dir, 6.5)), "terrain alone would let the ray into the Starwell")
	var wall := world.ray_sight(o, dir)
	t.check(absf(o.z + dir.z * wall - 6.0) <= WorldBuilder.WALL_HALF + 0.05, "sight stops at the wall face (z %.2f)" % (o.z + dir.z * wall))
	# Over the wall top it is clear again, and through the open gate too.
	var over := (Vector3(31, 1.2, 3) - Vector3(31, 4.5, 9)).normalized()
	t.check(is_inf(world.ray_sight(Vector3(31, 4.5, 9), over, 6.5)), "a view over the wall top sees into the Starwell")
	var gate := Vector3(Grid.GATE.x, 1.2, 9)
	t.check(is_inf(world.ray_sight(gate, Vector3(0, 0, -1), 5.5)), "the open gateway does not block sight")
	# A cottage blocks until it fades for the camera, and only below its roof.
	var cottage: Dictionary = world.occlusion.entries.filter(func(e: Dictionary) -> bool: return e.node.name == "CottageEast")[0]
	var mid: Vector2 = (cottage.rect as Rect2).get_center()
	var across := Vector3(mid.x - 4.0, 1.5, mid.y)
	t.check(absf(world.ray_sight(across, Vector3.RIGHT, 8.0) - 4.0 + (cottage.rect as Rect2).size.x * 0.5 - 0.38) < 0.1, "sight stops at the cottage wall, not the eaves")
	cottage.target = Occlusion.FADED
	t.check(is_inf(world.ray_sight(across, Vector3.RIGHT, 8.0)), "a faded cottage no longer hides what is behind it")
	cottage.target = 0.0
	var eaves := Vector3(mid.x, cottage.top * 0.62, mid.y - 4.0)
	t.check(world.ray_sight(eaves, Vector3.BACK, 8.0) < 2.5, "under the ridge the roof blocks")
	var skim := Vector3(mid.x - 4.0, cottage.top * 0.65, (cottage.rect as Rect2).position.y + 0.15)
	t.check(is_inf(world.ray_sight(skim, Vector3.RIGHT, 8.0)), "just above the eaves along the roof edge is clear")
	var under := Vector3(mid.x - 4.0, 1.5, (cottage.rect as Rect2).position.y + 0.2)
	t.check(is_inf(world.ray_sight(under, Vector3.RIGHT, 8.0)), "under the eaves beside the wall is open")
	var tallest := 0.0
	for e: Dictionary in world.occlusion.entries:
		tallest = maxf(tallest, e.top)
	t.check(tallest < WorldBuilder.SIGHT_TOP, "no building rises above the sight ceiling (%.2f m)" % tallest)
	world.free()


func test_lowmere_resources_have_their_own_looks() -> void:
	var Nature := preload("res://assets/nature/harvest.gd")
	var holder := Node3D.new()
	t.root.add_child(holder)
	var alder: ArrayMesh = Nature.place(holder, "tree", 2, false).mesh
	var yew: ArrayMesh = Nature.place(holder, "yew", 2, false).mesh
	t.check(yew != alder and yew.get_surface_count() == 3, "a bog yew has bark, needles and arils (%d surfaces)" % yew.get_surface_count())
	t.eq(yew.surface_get_material(1), Nature.canopy_material(), "yew needles share the see-through canopy")
	var aril := yew.surface_get_material(2) as StandardMaterial3D
	t.check(aril != null and aril.albedo_color.r > 0.6 and aril.albedo_color.g < 0.35, "the arils are red")
	var box := yew.get_aabb()
	var alder_box := alder.get_aabb()
	t.check(box.end.y > 2.2 and box.end.y < 3.0, "a low tree (%.2f m)" % box.end.y)
	t.check(box.size.x > alder_box.size.x * 0.9 and box.size.z > alder_box.size.z * 0.9, "with a broad crown (%s vs alder %s)" % [box.size, alder_box.size])
	t.check(yew.surface_get_material(0) != alder.surface_get_material(0), "its own red-brown bark")
	var stump: ArrayMesh = Nature.place(holder, "yew", 2, true).mesh
	t.check(stump.get_surface_count() == 2 and stump.get_aabb().end.y < 0.5, "a felled yew leaves a low stump")
	var shale: ArrayMesh = Nature.place(holder, "shale", 1, false).mesh
	t.eq(shale.get_surface_count(), 1, "shale is stone only")
	var slate := shale.surface_get_material(0) as StandardMaterial3D
	t.check(slate != null and slate.albedo_color.b > slate.albedo_color.r, "blue-grey shale (%s)" % slate.albedo_color)
	var sbox := shale.get_aabb()
	t.check(sbox.end.y > 0.5 and sbox.end.y < 1.1, "a knee-high stack of plates (%.2f m)" % sbox.end.y)
	t.check(maxf(absf(sbox.position.x), sbox.end.x) < 0.8 and maxf(absf(sbox.position.z), sbox.end.z) < 0.8, "flakes stay close to the tile (%s)" % sbox)
	t.check(Nature.place(holder, "shale", 1, true).mesh.get_aabb().end.y < 0.35, "a worked-out seam is a low scatter")
	var tree := ResourceNodeView.new()
	holder.add_child(tree)
	tree.setup("t6", "tree", Vector2i(5, 20), true, "yew")
	t.eq(tree.model, "yew", "the t6 node takes the yew model from its item")
	var down := Vector3(0, -1, 0)
	t.check(tree.ray_distance(tree.global_position + Vector3(0.6, 6.0, 0), down) < 0.5, "the wide crown is pickable away from the trunk")
	var rock := ResourceNodeView.new()
	holder.add_child(rock)
	rock.setup("r6", "rock", Vector2i(26, 20), true, "shale")
	t.eq(rock.model, "shale", "the r6 node takes the shale model")
	var eel := ActivityView.new()
	holder.add_child(eel)
	eel.setup({"id": "pool4", "name": "Lantern eel", "skill": "fishing", "item": "eel", "x": 15, "y": 26, "ready": true})
	t.check(not eel.has_own_pond() and eel.find_children("Eel*", "MeshInstance3D", true, false).size() >= 2, "the eel pool is river water with an eel")
	var glows := eel._content.get_children().filter(func(c: Node) -> bool: return c.name.begins_with("Glow"))
	t.eq(glows.size(), 3, "three faint lights under the water")
	var lamps := 0
	for mi: MeshInstance3D in eel.find_children("Eel*", "MeshInstance3D", true, false):
		var m := (mi.material_override if mi.material_override != null else mi.mesh.surface_get_material(0)) as StandardMaterial3D
		if m != null and m.emission_enabled:
			lamps += 1
	t.eq(lamps, 1, "the eel's flank spots glow")
	var blue := 0
	for mi: MeshInstance3D in eel.find_children("Eel*", "MeshInstance3D", true, false):
		var m := mi.material_override as StandardMaterial3D
		if m != null and not m.emission_enabled and m.albedo_color.b > m.albedo_color.r * 1.6:
			blue += 1
	t.eq(blue, 1, "a distinctly blue eel")
	var herb := ActivityView.new()
	holder.add_child(herb)
	herb.setup({"id": "herbs4", "name": "Bog myrtle", "skill": "foraging", "item": "myrtle", "x": 6, "y": 26, "ready": true})
	var shrub := herb.find_children("Myrtle*", "MeshInstance3D", true, false)
	t.check(shrub.size() >= 3, "a myrtle shrub of stems, leaves and catkins (%d materials)" % shrub.size())
	var blades := shrub.filter(func(mi: MeshInstance3D) -> bool: return (mi.material_override as StandardMaterial3D).cull_mode == BaseMaterial3D.CULL_DISABLED)
	t.eq(blades.size(), 2, "two tones of two-sided broad leaves")
	t.check(ActivityView._leaf_blade().get_aabb().size.z > 0.99 and blades[0].mesh.get_faces().size() == 45 * 16 * 3, "broad blades, forty-five to a tone (%d faces)" % (blades[0].mesh.get_faces().size() / 3))
	var hbox: AABB = shrub[0].get_aabb()
	for mi: MeshInstance3D in shrub:
		hbox = hbox.merge(mi.get_aabb())
	t.check(hbox.end.y > 0.3 and hbox.end.y < 0.65 and maxf(absf(hbox.position.x), hbox.end.x) < 0.5, "knee-high and on its tile (%s)" % hbox)
	herb.set_ready_state(false)
	t.check(shrub.all(func(mi: MeshInstance3D) -> bool: return mi.transparency > 0.5), "a picked shrub fades until it regrows")
	for id: String in ["yew", "shale", "eel", "myrtle"]:
		t.check(Hud.ITEM_NAMES.has(id) and Hud.ITEM_GLYPHS.has(id) and Hud.TIER_TINTS.has(id), "%s has a name, icon and tint" % id)
	t.eq([Hud.ITEM_NAMES.yew, Hud.ITEM_NAMES.shale, Hud.ITEM_NAMES.eel, Hud.ITEM_NAMES.myrtle], ["Bog yew", "Blue shale", "Lantern eel", "Bog myrtle"], "item names match the server's")
	var main_script := load("res://scripts/main.gd")
	t.check(main_script.GAIN_SOUNDS.get("eel") == "splash" and main_script.GAIN_SOUNDS.get("myrtle") == "rustle", "eel and myrtle sound like their skills")
	for id: String in ["moon_pendant", "briar_boots", "pearl_gloves", "star_cape"]:
		t.eq(main_script.GAIN_SOUNDS.get(id), "craft", "finishing %s rings the bench (DEV-038)" % id)
	holder.free()


func test_ridge_gear_on_the_villager() -> void:
	var view := CharacterView.new()
	t.root.add_child(view)
	view.setup("Fern", true, Vector2i(10, 8))
	view.position = Grid.tile_to_world(view.tile)
	var gear := GearView.new()
	gear.attach(view)
	gear.apply({"head": "dusk_circlet", "shield": "bracken_guard", "hand": "tidebrand"})
	gear._process(0.0)
	t.check(gear.pieces().has("dusk_circlet") and gear.pieces().has("bracken_guard") and gear.pieces().has("tidebrand"), "circlet, guard and blade are all worn (%s)" % [gear.pieces()])
	t.check(view.shield and view.carry == "tidebrand", "the villager knows it carries a guard and a blade")
	var circlet: Node3D = gear._pieces["dusk_circlet"].get_child(0)
	var band := _bone_xf(view, "Head") * circlet.transform
	var head := _bone_at(view, "Head")
	t.check(band.origin.y - head.y > 0.12 and band.origin.y - head.y < 0.26, "the circlet sits at the brow (%.2f m above the neck)" % (band.origin.y - head.y))
	t.check(Vector2(band.origin.x - head.x, band.origin.z - head.z).length() < 0.06, "centred on the head")
	var guard: Node3D = gear._pieces["bracken_guard"].get_child(0)
	var torso := 9.0
	var legs := 9.0
	for s: Array in _carry_samples(view, gear, func() -> Array:
			var c := (_bone_xf(view, "ElbowL") * guard.transform).origin
			var body := _segment_distance(c, _bone_at(view, "Pelvis"), _bone_at(view, "Chest"))
			var leg := minf(_segment_distance(c, _bone_at(view, "HipL"), _bone_at(view, "KneeL")), _segment_distance(c, _bone_at(view, "KneeL"), _bone_at(view, "AnkleL")))
			return [body, leg]):
		torso = minf(torso, s[0])
		legs = minf(legs, s[1])
	t.check(torso > 0.16, "the guard clears the body, idle and walking (%.2f m)" % torso)
	t.check(legs > 0.12, "and the left leg (%.2f m)" % legs)
	view.set_server_state(view.tile, "gather")
	for i in 20:
		view._process(0.05)
	gear._process(0.0)
	t.check(not gear._pieces["bracken_guard"].visible and not view.shield, "the guard is slung away while gathering")
	gear.apply({})
	gear._process(0.0)
	t.check(gear.pieces().is_empty() and not view.shield, "and the guard pose")
	view.free()


func test_ridge_gear_cues_and_names() -> void:
	var Encounter := load("res://scripts/ui/encounter.gd")
	t.eq(Encounter.gear_cue({"charged": true, "guard_ready": true}), "Spark charged   Guard ready", "both held bonuses are shown")
	t.eq(Encounter.gear_cue({"charged": false}), "", "nothing held, nothing shown")
	t.eq(Encounter.gear_cue({}), "", "older servers omit the keys")
	for item: String in ["dusk_circlet", "bracken_guard", "plate", "rivets"]:
		t.check(Hud.ITEM_NAMES.has(item), "%s is named" % item)
	t.eq([Hud.EQUIPPABLE.dusk_circlet, Hud.EQUIPPABLE.bracken_guard], ["head", "shield"], "worn in the head and shield slots")
	t.check(Glyph.KINDS.has(Hud.ITEM_GLYPHS.dusk_circlet) and Glyph.KINDS.has(Hud.ITEM_GLYPHS.bracken_guard), "both have their own icons")


func test_foliage_clears_the_camera_line() -> void:
	var world := _world()
	var leaves := Forest.leaf_material()
	var canopy: ShaderMaterial = ResourceNodeView.Nature.canopy_material()
	t.check(world.occlusion.foliage.has(leaves), "scenery leaves are wired to the occlusion pass")
	t.check(world.occlusion.foliage.has(canopy), "and so is the canopy of harvestable trees")
	var tree := MeshInstance3D.new()
	world.add_child(tree)
	var alder: MeshInstance3D = ResourceNodeView.Nature.place(tree, "tree", 3, false)
	var shared := false
	for s in alder.mesh.get_surface_count():
		shared = shared or alder.mesh.surface_get_material(s) == canopy
	t.check(shared, "a standing alder's leaves use that shared canopy")
	# Trunks and branches clear along the same line (DEV-011 t3 review).
	var bark: Variant = null
	for s in alder.mesh.get_surface_count():
		var m := alder.mesh.surface_get_material(s)
		if m is ShaderMaterial and (m as ShaderMaterial).shader == Pbr.BARK_SHADER:
			bark = m
	t.check(bark != null, "a standing alder's trunk uses see-through bark")
	var forest_bark := 0
	for mi: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh is ArrayMesh and mi.mesh.get_surface_count() > 0 and mi.mesh.surface_get_material(0) is ShaderMaterial and (mi.mesh.surface_get_material(0) as ShaderMaterial).shader == Pbr.BARK_SHADER:
			forest_bark += 1
	t.check(forest_bark > 0, "scenery trees use it too (%d meshes)" % forest_bark)
	t.check(Pbr.BARK_SHADER.get_shader_uniform_list().map(func(u: Dictionary) -> String: return u.name).has("albedo_tex"), "the bark shader compiles")
	var rowan: MeshInstance3D = ResourceNodeView.Nature.place(tree, "rowan", 4, false)
	var banded := false
	for s in rowan.mesh.get_surface_count():
		var m := rowan.mesh.surface_get_material(s)
		banded = banded or (m is ShaderMaterial and m.get_shader_parameter("uv_scale") == Vector3(1.0, 0.35, 1.0))
	t.check(banded, "rowan keeps its finely banded bark")
	t.check(world.occlusion.see_through().has(bark), "the occlusion pass feeds bark")
	world.occlusion.update(Vector3(10, 9, 18), Vector3(10, 1, 8))
	for m: ShaderMaterial in [leaves, canopy, bark]:
		t.eq(m.get_shader_parameter("eye"), Vector3(10, 9, 18), "the camera position reaches %s" % m.shader.resource_path.get_file())
		t.eq(m.get_shader_parameter("focus"), Vector3(10, 1, 8), "and the player focus")
		t.check(float(m.get_shader_parameter("clear_radius")) > 1.0, "a see-through channel wide enough for a villager")
		var code := m.shader.code
		t.check(code.contains('#include "res://shaders/see_through.gdshaderinc"') and code.contains("seen_through(world_pos, CAMERA_POSITION_WORLD") and code.contains("discard"), "%s dithers on that line" % m.shader.resource_path.get_file())
	# Picking: a ray past the cleared crown at the villager never chops the
	# tree; the trunk's foot, outside the channel, still can.
	var node := ResourceNodeView.new()
	world.add_child(node)
	node.setup("t9", "tree", Vector2i(10, 8), true)
	var at := node.global_position
	var eye := at + Vector3(0, 3.0, 3.5)
	var villager := at + Vector3(0, 1.0, -3.0)
	world.occlusion.update(eye, villager)
	var at_villager := (villager + Vector3(0.25, 0.2, 0) - eye).normalized()
	t.check(node.ray_distance(eye, at_villager) < 0.45, "without the channel the crown would catch a ray at the villager")
	t.check(node.ray_distance(eye, at_villager, world.occlusion.cleared) >= 0.45, "through the cleared crown the ray reaches the villager, not the tree")
	var at_foot := (at + Vector3(0, 0.4, 0) - eye).normalized()
	t.check(node.ray_distance(eye, at_foot, world.occlusion.cleared) < 0.45, "the visible trunk foot can still be picked")
	var rock := ResourceNodeView.new()
	world.add_child(rock)
	rock.setup("r9", "rock", Vector2i(10, 8), true)
	t.eq(rock.ray_distance(eye, at_villager, world.occlusion.cleared), rock.ray_distance(eye, at_villager), "rocks never dither, so the channel never hides them")
	var inc := FileAccess.get_file_as_string("res://shaders/see_through.gdshaderinc")
	t.check(inc.contains("uniform float clear_radius") and inc.contains("LENS_CLEAR") and inc.contains("distance(camera, eye) > EYE_SLACK"), "the channel also clears the lens and spares shadow passes")
	world.free()


## The village bell tower's roof points up, and the bell square is paved
## right across (both were inverted or patchy before).
func test_bell_tower_spire_and_square_paving() -> void:
	var world := _world()
	var tower: Node3D = world.find_child("BellTower", true, false)
	var top := 0.0
	var foot := 0.0
	for mi: MeshInstance3D in tower.find_children("*", "MeshInstance3D", true, false):
		for v: Vector3 in mi.mesh.get_faces():
			if v.y > 12.4 and v.y < 12.9:
				top = maxf(top, Vector2(v.x, v.z).length())
			if v.y > 9.15 and v.y < 9.21:   # the roof's base ring (the cap below reaches 2.05 m)
				foot = maxf(foot, Vector2(v.x, v.z).length())
	t.check(top < 0.6 and foot > 2.1, "the spire narrows to its tip (%.2f m wide near the top, %.2f m at the foot)" % [top, foot])
	var patchy := 0
	for x in range(5, 14):
		for z in range(-5, -2):
			if world.ground_at(x, z).g < 0.85 or world.lane_weight(x, z) < 0.95:
				patchy += 1
	t.eq(patchy, 0, "cobbles cover the bell square inside its edges")
	world.free()


## DEV-035 Larkcross: the open town east of Bracken Rise, against the server
## prototype's map (lark-01 regions.go and larkcross_test.go).
func test_larkcross_town() -> void:
	# The grid: 129 solid town cells (the wall, seven houses and the tower),
	# 262 open ones, and the road and street clear end to end.
	var solids := Grid.permanent_solids()
	var town := solids.filter(func(p: Vector2i) -> bool: return Grid.is_town_block(p))
	t.eq([solids.size(), town.size()], [207, 129], "207 permanent solids, 129 of them in Larkcross")
	var open := 0
	for y in Grid.LARKCROSS.size.y:
		for x in range(Grid.LARKCROSS.position.x, Grid.LARKCROSS.end.x):
			var p := Vector2i(x, y)
			t.check(Grid.in_bounds(p) and Grid.region_of(p) == "larkcross", "%s is Larkcross" % p)
			if Grid.is_walkable(p):
				open += 1
			elif y == 8 or x == Grid.TOWN_STREET_X or p == Grid.TOWN_SERVICE:
				t.check(false, "the road, street or service tile is blocked at %s" % p)
	t.eq(open, 262, "262 open town tiles")
	for y in 7:
		t.check(not Grid.is_walkable(Vector2i(33, y)), "the town wall closes (33, %d) off from the Starwell" % y)
	for x in range(Grid.VALLEY_WIDTH, Grid.WIDTH):
		for y: int in [17, 18, 28]:
			t.check(not Grid.in_bounds(Vector2i(x, y)) or Grid.HOLLOW.has_point(Vector2i(x, y)), "(%d, %d) is off the grid or in the hollow" % [x, y])
	var road := Grid.find_path(Grid.SPAWN, Vector2i(55, 8))
	t.check(road.size() == 45 and road.has(Vector2i(33, 8)) and road.has(Grid.BRIDGE), "the road runs 45 steps from the spawn to the east edge (%d)" % road.size())
	var gates := {Grid.GATE: "gate", Grid.SOUTH_GATE: "south_gate", Grid.HOLLOW_GATE: "hollow_gate"}
	for p: Vector2i in [Vector2i(33, 3), Vector2i(29, 4), Grid.TOWN_TOWER.position + Vector2i(1, 0), Vector2i(44, 17), Vector2i(41, 23)]:
		t.check(Grid.find_path(Vector2i(44, 8), p, gates).is_empty(), "no way from the crossing to %s" % p)
	t.check(not Grid.find_path(Vector2i(44, 8), Grid.TOWN_SERVICE).is_empty(), "the tower's service tile is reachable")
	t.eq([Protocol.REGIONS.has("larkcross"), Hud.REGION_NAMES.get("larkcross")], [true, "Larkcross"], "the region is named")
	var world := _world()
	# Flat ground on every open tile; the wall stands on a bank like the ridge.
	var bumps := 0
	for y in Grid.LARKCROSS.size.y:
		for x in range(Grid.LARKCROSS.position.x, Grid.LARKCROSS.end.x):
			if not Grid.is_walkable(Vector2i(x, y)):
				continue
			for o: Vector2 in [Vector2.ZERO, Vector2(0.45, 0.45), Vector2(-0.45, 0.45), Vector2(0.45, -0.45), Vector2(-0.45, -0.45)]:
				if absf(world.height_at(x + o.x, y + o.y)) > 0.001:
					bumps += 1
	t.eq(bumps, 0, "every open town tile is flat ground")
	t.check(world.height_at(33, 3) > 0.5 and world.height_at(32.6, 6) > 0.5, "the wall's bank runs on from the ridge")
	# The client's collision manifest is the grid's: footprints read back with
	# grow(-0.75) and prop circles cover exactly the solid tiles.
	var tiles := {}
	for f: Rect2 in world.footprints:
		var walls := f.grow(-0.75)
		for y in Grid.HEIGHT:
			for x in Grid.WIDTH:
				if Grid.in_bounds(Vector2i(x, y)) and Rect2(Vector2(x - 0.5, y - 0.5), Vector2.ONE).intersection(walls).get_area() > 0.0001:
					tiles[Vector2i(x, y)] = true
	for ob: Vector3 in world.obstacles:
		for y in range(floori(ob.y - ob.z) - 1, ceili(ob.y + ob.z) + 2):
			for x in range(floori(ob.x - ob.z) - 1, ceili(ob.x + ob.z) + 2):
				var near := Vector2(clampf(ob.x, x - 0.5, x + 0.5), clampf(ob.y, y - 0.5, y + 0.5))
				if Grid.in_bounds(Vector2i(x, y)) and near.distance_to(Vector2(ob.x, ob.y)) < ob.z:
					tiles[Vector2i(x, y)] = true
	var manifest: Array[Vector2i] = []
	manifest.assign(tiles.keys())
	manifest.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y * 100 + a.x < b.y * 100 + b.x)
	t.eq(manifest, solids, "the scene's footprints and props block exactly the 207 solid tiles")
	# Seven distinct houses and a belfry, every one taller than a villager and
	# fading for the camera; nothing grows in the town.
	var names: Array[String] = []
	var plasters := {}
	var storeys := {}
	for h: Array in WorldBuilder.TOWN_HOUSES:
		names.append(str(h[2].name))
		plasters[h[2].plaster] = true
		storeys[h[2].storeys] = true
	t.check(names.size() == 7 and plasters.size() == 7 and storeys.size() == 3, "seven houses in their own colours, of one, two and three storeys")
	var entries := {}
	for e: Dictionary in world.occlusion.entries:
		entries[String((e.node as Node).name)] = e
	for n: String in names + ["TownBelfry"]:
		t.check(entries.has(n) and float(entries[n].top) > 4.0 and not (entries[n].meshes as Array).is_empty(), "%s registers for fading and stands over 4 m" % n)
	t.check(float(entries.TownBelfry.top) > 12.0 and float(entries.TownBelfry.top) < WorldBuilder.SIGHT_TOP, "the belfry rises over the town, under the sight ceiling")
	world.occlusion.update(Vector3(47.5, 7.0, 18.0), Vector3(47.5, 1.0, 9.0))
	t.check(world.occlusion.faded().map(func(n: Node) -> String: return String(n.name)).has("Counting"), "the counting house fades for a camera behind it")
	world.occlusion.update(Vector3(41.0, 7.0, 18.0), Vector3(41.0, 1.0, 11.0))
	t.check(world.occlusion.faded().map(func(n: Node) -> String: return String(n.name)).has("TownBelfry"), "the belfry fades for a camera behind it")
	world.occlusion.update(Vector3(44.0, 7.0, 2.0), Vector3(44.0, 1.0, 9.0))
	t.check(world.occlusion.faded().is_empty(), "looking down the street fades nothing")
	var grown := Rect2(WorldBuilder.LARK_MIN, WorldBuilder.LARK_MAX - WorldBuilder.LARK_MIN).grow(0.9)
	t.check(world.tree_spots.all(func(s: Vector3) -> bool: return not grown.has_point(Vector2(s.x, s.y))), "no tree stands in the town")
	t.check(WorldBuilder.WINDMILL.x - 3.0 > WorldBuilder.LARK_MAX.x and WorldBuilder.EAST_FARM.x - 3.0 > WorldBuilder.LARK_MAX.x, "the windmill and farm stand east of the town")
	for p: Vector2i in [Vector2i(33, 8), Vector2i(44, 8), Vector2i(55, 8), Vector2i(44, 0), Vector2i(44, 16), Vector2i(41, 11), Vector2i(40, 7), Vector2i(48, 10)]:
		t.check(world.lane_weight(p.x, p.y) > 0.5 and world.ground_at(p.x, p.y).g > 0.5, "cobbles at %s" % p)
	# The town wall is one continuous drystone run from the fence to (33, 6).
	var covered := {}
	for mi: MeshInstance3D in world.ridge_meshes:
		var faces: PackedVector3Array = mi.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var box := AABB(faces[i], Vector3.ZERO).expand(faces[i + 1]).expand(faces[i + 2])
			if box.position.y < 0.7 and box.end.y > 0.7 and box.position.x >= 32.5 and box.end.x <= 33.5:
				for qz in range(ceili(box.position.z * 4.0), floori(box.end.z * 4.0) + 1):
					covered[qz] = true
	var gaps := range(-2, 26).filter(func(q: int) -> bool: return not covered.has(q))
	t.eq(gaps, [], "the town wall has no gaps from the fence to its end in (33, 6)")
	# Fences keep to the outer edge: no rail or post on an open tile.
	var on_tiles := 0
	for mi: MeshInstance3D in world.find_children("Fence*", "MeshInstance3D", false, false):
		for v: Vector3 in mi.mesh.get_faces():
			var cell := Vector2i(roundi(v.x), roundi(v.z))
			if v.y > 0.05 and Grid.LARKCROSS.has_point(cell) and Grid.is_walkable(cell):
				on_tiles += 1
	t.eq(on_tiles, 0, "the town fence stands outside every open tile")
	# Lanterns by every door, lit with the lamps; clocks keep server time.
	var lit := world.lamps.filter(func(p: Vector3) -> bool: return Grid.LARKCROSS.has_point(Vector2i(roundi(p.x), roundi(p.z))) or grown.has_point(Vector2(p.x, p.z)))
	t.check(lit.size() >= 8, "a lantern beside each door and the belfry (%d)" % lit.size())
	t.check(lit.all(func(p: Vector3) -> bool: return p.y > 2.0), "town lanterns hang above head height")
	t.eq(world.atmosphere.lamp_lights.size(), world.lamps.size(), "every lantern has a night light")
	world.set_world({"day": 1, "minute": 615.0, "weather": "clear"})
	var hand: Node3D = world.town_belfry.get_node("Clock0/Hour")
	var minute: Node3D = world.town_belfry.get_node("Clock0/Minute")
	t.check(is_equal_approx(hand.rotation.z, -TAU * 615.0 / 720.0) and is_equal_approx(minute.rotation.z, -TAU * 15.0 / 60.0), "the belfry clock reads 10:15 at minute 615")
	# The minimap paints the town; the camera has a clear view on the square.
	t.check(WorldBuilder.map_bounds.end.x >= WorldBuilder.LARK_MAX.x + 8.0, "the minimap terrain covers Larkcross and its margin")
	t.check(world.roofs.any(func(r: Dictionary) -> bool: return (r.rect as Rect2).has_point(Vector2(41, 13))), "the belfry shows on the minimap")
	var focus := Vector3(44, 1.5, 8)
	t.check(world.camera_reach(focus, focus + Vector3(-5, 4, 6)) == INF, "the camera arm stays out over the open square")
	world.free()


func test_bellglass_hollow() -> void:
	# DEV-031 bounds: the valley plus x 33..42 for y 19..27 only.
	for p: Vector2i in [Vector2i(33, 19), Vector2i(42, 27), Vector2i(37, 23)]:
		t.check(Grid.in_bounds(p), "%s lies in the hollow" % p)
	for p: Vector2i in [Vector2i(33, 18), Vector2i(34, 17), Vector2i(42, 28), Vector2i(43, 23), Vector2i(56, 0)]:   # (34, 8) and (36, 0) are Larkcross now
		t.check(not Grid.in_bounds(p), "%s is off the grid" % p)
	t.eq([Grid.region_of(Grid.HOLLOW_GATE), Grid.region_of(Vector2i(34, 23)), Grid.region_of(Vector2i(32, 23))], ["lowmere", "hollow", "lowmere"], "the mouth is Lowmere; past it, the hollow")
	var route := Grid.find_path(Vector2i(32, 23), Vector2i(40, 23))
	t.eq(route.size(), 8, "eight steps straight in along y = 23")
	t.check(route.has(Grid.HOLLOW_GATE), "through the mouth")
	t.check(Grid.find_path(Vector2i(32, 23), Vector2i(40, 23), {Grid.HOLLOW_GATE: "hollow_gate"}).is_empty(), "a closed mouth seals the hollow")
	for y in range(Grid.HOLLOW.position.y, Grid.HOLLOW.end.y):
		var t2 := Vector2i(33, y)
		t.check(Grid.is_walkable(t2) == (t2 == Grid.HOLLOW_GATE), "the wall down x = 33 is solid but for the mouth (y %d)" % y)
	for p: Vector2i in Grid.HOLLOW_PILLARS:
		t.check(not Grid.is_walkable(p), "pillar at %s" % p)
	var world := _world()
	# The manifest: obstacles cover exactly the hollow's rock tiles.
	var covered := {}
	for ob: Vector3 in world.obstacles:
		for y in range(Grid.HOLLOW.position.y, Grid.HOLLOW.end.y):
			for x in range(Grid.HOLLOW.position.x, Grid.HOLLOW.end.x):
				var near := Vector2(clampf(ob.x, x - 0.5, x + 0.5), clampf(ob.y, y - 0.5, y + 0.5))
				if near.distance_to(Vector2(ob.x, ob.y)) < ob.z:
					covered[Vector2i(x, y)] = true
	var rock: Array = Grid.permanent_solids().filter(func(p: Vector2i) -> bool: return Grid.is_hollow_rock(p))
	t.eq(covered.size(), rock.size(), "obstacles cover the 18 rock tiles and nothing else in the hollow")
	for p: Vector2i in rock:
		t.check(covered.has(p), "rock tile %s in the manifest" % p)
	# The ground: a flat stone floor, a tall wall, a hill around it.
	t.check(world.height_at(33.0, 21.0) > WorldBuilder.HOLLOW_CLIFF * 0.8 and absf(world.height_at(33.0, 23.0)) < 0.001, "the wall stands tall either side of a level mouth")
	t.check(world.height_at(43.4, 23.0) > 4.5 and world.height_at(37.0, 28.3) > 4.5 and world.height_at(37.0, 17.6) > 4.5, "sheer hillside beyond the floor on three sides")
	var floor_rock := world.ground_at(37.0, 23.0)
	t.check(floor_rock.b > 0.9 and floor_rock.r < 0.1, "bare stone underfoot (%s)" % floor_rock)
	t.check(world.lane_weight(33.0, 23.0) > 0.3, "the Lowmere track runs into the mouth")
	for s: Vector3 in world.tree_spots:
		t.check(world._rect_dist(s.x, s.y, WorldBuilder.HOLLOW_MIN, WorldBuilder.HOLLOW_MAX) > 1.6, "no tree grows through the roof (%s)" % s)
	t.eq(world._grass_amount(37.0, 21.5), 0.0, "no grass on the cave floor")
	# Nothing below head height near the centre of a walkable hollow tile.
	var intrusions := 0
	for mi: MeshInstance3D in world.hollow.find_children("Hollow*", "MeshInstance3D", false, false):
		for v: Vector3 in (mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			var p := mi.global_transform * v
			var tile := Grid.world_to_tile(p)
			if Grid.in_bounds(tile) and tile.x >= Grid.HOLLOW.position.x and Grid.is_walkable(tile) and p.y > 0.05 and p.y < 2.0 and Vector2(p.x, p.z).distance_to(Vector2(tile)) < 0.35:
				intrusions += 1
	t.eq(intrusions, 0, "rock, arch and glass leave every walkable hollow tile centre clear")
	# Pillars: one worn column each, in its own node so it can fade for the camera.
	t.eq(world.hollow.pillars.size(), Grid.HOLLOW_PILLARS.size(), "a node per pillar")
	var columns: Array = world.occlusion.entries.filter(func(e: Dictionary) -> bool: return e.get("column", false))
	t.eq(columns.size(), Grid.HOLLOW_PILLARS.size(), "every pillar fades between the camera and the villager")
	t.check(Hollow.column_radius(0.45) < 0.31 and Hollow.column_radius(0.0) > 0.45 and Hollow.column_radius(1.0) > 0.5, "a slender waist between a flared foot and capital")
	for k in Grid.HOLLOW_PILLARS.size():
		var at := Vector2(Grid.HOLLOW_PILLARS[k])
		var widest := 0.0
		var top := 0.0
		for mi: MeshInstance3D in world.hollow.pillars[k].find_children("*", "MeshInstance3D", true, false):
			for v: Vector3 in (mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				var p := mi.global_transform * v
				top = maxf(top, p.y)
				if p.y < 2.0:
					widest = maxf(widest, Vector2(p.x, p.z).distance_to(at))
		t.check(widest < 0.64 and top > WorldBuilder.HOLLOW_ROOF, "pillar %s keeps to its tile below head height (%.2f m) and meets the roof" % [Grid.HOLLOW_PILLARS[k], widest])
	# The roof hides only while the villager is inside; its shadow twin stays.
	var who := Node3D.new()
	world.add_child(who)
	world.occlusion.villager = who
	who.global_position = Vector3(32, 0, 23)
	world._process(0.1)
	t.check(world.hollow.roof_shown() and world.hollow.roof_shadow.visible, "outside, the roof closes the cave")
	t.eq(world.hollow.roof_shadow.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "a shadow-only twin keeps the floor shaded")
	var eye := Vector3(28.0, 9.0, 23.0)
	var inside := Vector3(39.0, 0.9, 23.0)
	var look := (inside - eye).normalized()
	t.check(world.ray_sight(eye, look) < eye.distance_to(inside) - 1.0, "from outside, sight into the cave stops at the roof")
	who.global_position = Vector3(36, 0, 23)
	world._process(0.1)
	world.hollow._process(0.1)
	var mid_fade: float = world.hollow.roof.transparency
	t.check(world.hollow.roof.visible and mid_fade > 0.1 and mid_fade < 0.6, "the roof fades rather than pops (%.2f after 0.1 s)" % mid_fade)
	for k in 5:
		world.hollow._process(0.1)
	t.check(not world.hollow.roof_shown() and not world.hollow.roof.visible and world.hollow.roof_shadow.visible, "inside, the roof is cut away for the camera")
	t.check(world.ray_sight(eye, look) > eye.distance_to(inside) - 0.6, "and the floor can be pointed at")
	# The camera arm stops in front of the wall, the cliffs and the pillars' rock.
	var focus := Vector3(37.0, 1.4, 23.0)
	var reach: float = world.camera_reach(focus, focus + Vector3(-5.0, 2.4, 0.0))
	t.check(reach > 2.5 and reach < 3.9, "looking back west, the camera comes in front of the wall (%.2f m)" % reach)
	t.eq(world.camera_reach(focus, focus + Vector3(3.0, 2.0, 0.5)), INF, "an open view across the floor is left alone")
	reach = world.camera_reach(Vector3(37.0, 1.4, 19.2), Vector3(37.0, 3.4, 15.0))
	t.check(reach < 1.2, "nor does it sink into the cliff behind (%.2f m)" % reach)
	reach = world.camera_reach(Vector3(31.0, 1.4, 23.0), Vector3(36.0, 2.6, 23.0))
	t.eq(reach, INF, "the open arch lets a view through the mouth")
	who.global_position = Vector3(31, 0, 23)
	world._process(0.1)
	for k in 6:
		world.hollow._process(0.1)
	t.check(world.hollow.roof_shown() and world.hollow.roof.transparency == 0.0, "back outside, it returns fully opaque")
	# The bellglass curtain draws up when the server opens the mouth.
	t.eq(world.hollow.strands.size(), 9, "nine strands hang in the mouth")
	t.check(world.hollow.strands[0].scale.y > 0.99, "closed by default")
	world.set_hollow_gate_open(true)
	for k in 40:
		world.hollow._process(0.1)
	t.check(world.hollow.gate_swing() > 0.99 and world.hollow.strands[0].scale.y < 0.15, "opened, the strands draw up into the arch")
	world.atmosphere.lamps_enabled = false
	world._process(0.1)
	t.check(world.hollow.lights.size() == 4 and not world.hollow.lights[0].visible, "presets without lamps keep the glow but drop the lights")
	world.free()


## DEV-033: the chime mantle, a cape slot alternative to the wake cape.
func test_chime_mantle() -> void:
	t.eq([Hud.ITEM_NAMES.chime_mantle, Hud.EQUIPPABLE.chime_mantle], ["Chime mantle", "cape"], "named and worn in the cape slot")
	t.check(Hud.ITEM_GLYPHS.chime_mantle == "mantle" and Glyph.KINDS.has("mantle"), "its own icon, not the wake cape's")
	var Encounter := load("res://scripts/ui/encounter.gd")
	var late := {"pulse_in": 2, "guard_steps": 3, "guarding": false}
	t.eq(Encounter.mantle_cue(late, "chime_mantle"), "Late ward mends 2", "the late window is shown while the mantle is worn")
	t.eq(Encounter.mantle_cue({"pulse_in": 3, "guard_steps": 3, "guarding": false}, "chime_mantle"), "", "not three steps out")
	t.eq(Encounter.mantle_cue({"pulse_in": 1, "guard_steps": 3, "guarding": true}, "chime_mantle"), "", "nor once the Ward is up")
	t.eq(Encounter.mantle_cue(late, "wake_cape"), "", "nor under another cape")
	var view := CharacterView.new()
	t.root.add_child(view)
	view.setup("Fern", true, Vector2i(10, 8))
	var gear := GearView.new()
	gear.attach(view)
	var own_cape: Color = gear.part_color("Cape")
	gear.apply({"cape": "chime_mantle"})
	t.eq(gear.part_color("Cape"), Color("2c2b66"), "deep indigo cloth over the villager's mantle")
	t.eq(gear.pieces(), ["chime_mantle"], "with a hem piece")
	var hem: Node3D = gear._pieces.chime_mantle
	var scallops: MeshInstance3D = hem.get_node("Scallops")
	var stitching: MeshInstance3D = hem.get_node("Stitching")
	for mi: MeshInstance3D in [scallops, stitching]:
		t.check(mi.skin == gear._body.skin and mi.get_node(mi.skeleton) == gear._rig, "%s is skinned to the villager's own bones" % mi.name)
	var box := scallops.mesh.get_aabb()
	t.check(box.position.y > 1.2 and box.end.y < 1.45 and box.size.x > 0.6, "bellglass scallops run round the shoulder hem (%s)" % box)
	t.check(stitching.mesh.get_aabb().position.y > box.position.y, "silver stitching just above them")
	t.check(scallops.mesh.surface_get_array_len(0) >= 40 * 18, "a scallop on every hem edge (%d vertices)" % scallops.mesh.surface_get_array_len(0))
	var bones: PackedInt32Array = scallops.mesh.surface_get_arrays(0)[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = scallops.mesh.surface_get_arrays(0)[Mesh.ARRAY_WEIGHTS]
	t.check(bones.size() == weights.size() and bones.size() == scallops.mesh.surface_get_array_len(0) * 4, "every hem vertex carries the cape's bone weights")
	t.check(Array(bones).max() < gear._rig.get_bone_count() and weights[0] > 0.0, "on real bones")
	gear.apply({"cape": "wake_cape"})
	await t.process_frame
	t.check(gear.pieces().is_empty() and gear.part_color("Cape") == Color("2a5873"), "swapping to the wake cape takes the hem off")
	gear.apply({})
	t.eq(gear.part_color("Cape"), own_cape, "and bare shoulders show the villager's own mantle again")
	view.free()


## Idle villagers and traders now and then look round, shift their weight,
## stretch, rub their hands or scratch their head, each on their own clock.
func test_idle_gestures() -> void:
	var views: Array[CharacterView] = []
	for who: String in ["Fern", "Nella", "Iven"]:
		var v := CharacterView.new()
		t.root.add_child(v)
		v.setup(who, false, Vector2i(10, 8))
		views.append(v)
	var seen := {}
	var first := {}
	for step in 600:   # a minute in tenths
		for v: CharacterView in views:
			v._process(0.1)
			if v.idle_gesture != "":
				seen[v.idle_gesture] = true
				if not first.has(v.player_name):
					first[v.player_name] = step
	t.check(seen.size() >= 3, "a minute of standing shows several gestures (%s)" % [seen.keys()])
	t.eq(first.size(), 3, "every idle villager gestures within a minute")
	t.check(first.values().min() != first.values().max(), "not in step (%s)" % [first])
	var v: CharacterView = views[0]
	var arm := v._joints["ArmR"] as int
	v.play_gesture("")
	for k in 20:
		v._process(0.05)
	var rest_arm := v._rig.get_bone_pose_rotation(arm)
	v.play_gesture("stretch")
	for k in 30:
		v._process(0.05)
	t.check(v.idle_gesture == "stretch" and v.gesture_weight() > 0.9, "a stretch blends fully in")
	t.check(v._rig.get_bone_pose_rotation(arm).angle_to(rest_arm) > 1.6, "and raises the arm overhead (%.2f rad)" % v._rig.get_bone_pose_rotation(arm).angle_to(rest_arm))
	v.set_server_state(Vector2i(12, 8), "idle")
	for k in 4:
		v._process(0.05)
	t.eq(v.idle_gesture, "", "walking off ends the gesture at once")
	v.set_server_state(Vector2i(12, 8), "gather")
	v.position = Grid.tile_to_world(Vector2i(12, 8))
	v.play_gesture("look")
	v._process(0.05)
	t.eq(v.idle_gesture, "", "work never plays an idle gesture")
	v.set_server_state(v.tile, "idle")
	v.position = Grid.tile_to_world(v.tile)
	for k in 10:
		v._process(0.05)
	v.play_gesture("stretch")
	v._process(0.5)
	v.carry = "reed_staff"
	v._process(0.05)
	t.eq(v.idle_gesture, "", "taking up a staff mid-stretch ends the stretch")
	v.carry = ""
	for k in 10:
		v._process(0.05)
	v.play_gesture("rub")
	v._process(0.5)
	v.shield = true
	v._process(0.05)
	t.eq(v.idle_gesture, "", "and a guard on the forearm ends a hand rub")
	v.play_gesture("look")
	v._process(0.5)
	t.eq(v.idle_gesture, "look", "looking round goes on with a guard")
	v.shield = false
	var armed: CharacterView = views[1]
	armed.carry = "tidebrand"
	var picked := {}
	for k in 400:
		armed._update_gesture(0.5, true)
		if armed.idle_gesture != "":
			picked[armed.idle_gesture] = true
	t.check(picked.keys().all(func(id: String) -> bool: return CharacterView.CARRY_GESTURES.has(id)) and not picked.is_empty(), "a held blade keeps to looking round and shifting weight (%s)" % [picked.keys()])
	for x: CharacterView in views:
		x.free()


## DEV-034: the Rainchord staff, Nella's second staff.
func test_rain_staff() -> void:
	t.eq([Hud.ITEM_NAMES.rain_staff, Hud.EQUIPPABLE.rain_staff], ["Rainchord staff", "weapon"], "named and held in the hand")
	t.check(Hud.ITEM_GLYPHS.rain_staff == "rainstaff" and Glyph.KINDS.has("rainstaff"), "its own icon, not the reed staff's")
	t.check(str(Hud.SHOP_EFFECTS.rain_staff).contains("+1, +1, +6"), "its effect is described for the satchel and the counter")
	var Encounter := load("res://scripts/ui/encounter.gd")
	t.eq([Encounter.rain_cue({}, "rain_staff"), Encounter.rain_cue({"rain_notes": 1}, "rain_staff"), Encounter.rain_cue({"rain_notes": 2}, "rain_staff")],
		["Rain notes 0/2", "Rain notes 1/2", "Next Spark +6"], "the notes count up to the third Spark")
	t.eq(Encounter.rain_cue({"rain_notes": 2}, "reed_staff"), "", "no notes without the staff")
	var view := CharacterView.new()
	t.root.add_child(view)
	view.setup("Fern", true, Vector2i(10, 8))
	var gear := GearView.new()
	gear.attach(view)
	gear.apply({"hand": "rain_staff"})
	gear._process(0.0)
	t.eq(view.carry, "rain_staff", "the villager knows it holds the Rainchord staff")
	var holder: Node3D = gear._pieces["rain_staff"].get_node("Holder")
	var worst := {"head": 9.0, "shoulder": 0.0, "tilt": 0.0, "behind": 9.0, "plumb": 1.0}
	for s: Array in _carry_samples(view, gear, func() -> Array:
			var hold := _bone_xf(view, "WristR") * holder.transform
			var crown := hold * Vector3(0, 0, GearView.RAIN_LENGTH - GearView.RAIN_GRIP)
			var foot := hold * Vector3(0, 0, -GearView.RAIN_GRIP)
			var head := _segment_distance(_bone_at(view, "Head") + Vector3(0, 0.08, 0), crown, foot)
			var shoulder := _segment_distance(_bone_at(view, "ArmR"), crown, foot)
			var axis := (crown - foot).normalized()
			var rod: Node3D = holder.get_node("Crown/Chime0")
			return [head, shoulder, axis.y, view.to_local(crown).z - view.to_local(_bone_at(view, "Head")).z, rod.global_basis.z.y, view.to_local(crown).y]):
		worst.head = minf(worst.head, s[0])
		worst.shoulder = maxf(worst.shoulder, s[1])
		worst.tilt = maxf(worst.tilt, s[2])
		worst.behind = minf(worst.behind, -s[3])
		worst.plumb = minf(worst.plumb, s[4])
		t.check(s[5] > 1.75, "the crown rides above head height (%.2f m)" % s[5])
	t.check(worst.head > 0.15, "the shaft stays clear of the head, idle and walking (closest %.2f m)" % worst.head)
	t.check(worst.shoulder < 0.2, "and rests by the right shoulder (farthest %.2f m)" % worst.shoulder)
	t.check(worst.tilt < 0.8, "leaning back, unlike the upright reed staff (steepest cos %.2f)" % worst.tilt)
	t.check(worst.behind > 0.2, "its crown behind the head (at least %.2f m)" % worst.behind)
	t.check(worst.plumb > 0.95, "the chimes hang plumb (worst cos %.2f)" % worst.plumb)
	view.position = Grid.tile_to_world(view.tile)
	view.set_server_state(view.tile, "gather")
	for i in 20:
		view._process(0.05)
	gear._process(0.1)
	t.check(not gear._pieces["rain_staff"].visible, "put away while gathering")
	view.free()


## DEV-038: each rare drop makes a piece with its own look, worn in the same
## slot as its common twin and replacing it.
func test_rare_gear_from_drops() -> void:
	var view := CharacterView.new()
	t.root.add_child(view)
	view.setup("Fern", true, Vector2i(10, 8))
	var gear := GearView.new()
	gear.attach(view)
	var hide_home: Color = gear.part_color("Hide")
	gear.apply({"amulet": "moon_pendant", "gloves": "pearl_gloves", "boots": "briar_boots", "cape": "star_cape"})
	var shown := gear.pieces()
	shown.sort()
	t.eq(shown, ["briar_boots", "moon_pendant", "pearl_gloves", "star_cape"], "all four rare pieces are built")
	t.eq(gear.part_color("Cape"), Color("1b2246"), "the starfall cape darkens the mantle to night blue")
	t.eq(gear.part_color("Hide"), Color("4a2c22"), "briar boots darken the leather like bog oak")
	t.check(gear.part_color("Hide") != Color("5a5236") and gear.part_color("Cape") != Color("2a5873"), "neither matches its common twin")
	for side in ["R", "L"]:
		t.eq(view.find_children("Pearl" + side, "BoneAttachment3D", true, false).size(), 1, "a pearl glove on wrist %s" % side)
		var band: Array = view.find_children("Briar" + side, "BoneAttachment3D", true, false)
		t.check(band.size() == 1 and (band[0] as BoneAttachment3D).bone_name == "Knee" + side, "a briar band rides knee %s" % side)
	t.check(view.find_children("GloveR", "BoneAttachment3D", true, false).is_empty(), "no kiln glove under the pearl one")
	# The bands clear the leg they wrap: the boot cuff and the shin below it.
	var body: MeshInstance3D = view._body
	var rig: Skeleton3D = view._rig
	var knee := rig.get_bone_global_rest(rig.find_bone("KneeL"))
	for spec: Array in GearView.BRIAR_BANDS:
		var centre: Vector3 = knee * Vector3(0, -float(spec[0]), -0.012)
		var widest := 0.0
		for i in body.mesh.get_surface_count():
			for p: Vector3 in body.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				if absf(p.y - centre.y) < 0.008 and p.x > 0.0 and Vector2(p.x - centre.x, p.z - centre.z).length() < 0.16:
					widest = maxf(widest, Vector2(p.x - centre.x, p.z - centre.z).length())
		t.check(widest > 0.04 and widest < float(spec[1]) - 0.006 and widest > float(spec[1]) - 0.02, "the band at %.2f m hugs the leg without cutting it (leg %.3f, band %.3f)" % [centre.y, widest, spec[1]])
	# The crescent hangs in front of the coat, horns up.
	var chest := rig.get_bone_global_rest(rig.find_bone("Chest"))
	var at: Vector3 = chest * GearView.PENDANT_AT
	var front := -INF
	for i in body.mesh.get_surface_count():
		for p: Vector3 in body.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			if absf(p.x - at.x) < 0.04 and absf(p.y - at.y) < 0.04:
				front = maxf(front, p.z)
	t.check(at.z - 0.004 > front, "the moon pendant sits proud of the coat (%.3f over %.3f)" % [at.z, front])
	var moon := GearView.crescent_mesh(0.034, 0.006)
	var faces := moon.get_faces()
	var top := Vector3(0, -INF, 0)
	var box := AABB(faces[0], Vector3.ZERO)
	var wound := true
	for k in range(0, faces.size(), 3):
		var n := (faces[k + 1] - faces[k]).cross(faces[k + 2] - faces[k])
		var facing := signf(faces[k].z)
		wound = wound and n.z * facing < 0.0   # Godot draws clockwise faces: each side faces out
		for j in 3:
			box = box.expand(faces[k + j])
			if faces[k + j].y > top.y:
				top = faces[k + j]
	t.check(wound, "both faces of the crescent face outward")
	t.check(absf(top.x) > 0.015 and box.position.y < -0.03 and box.end.y < 0.03, "a crescent with its horns up, not a disc (%s, tip %s)" % [box, top])
	t.check(not _covers(faces, Vector2(0, 0.012)) and _covers(faces, Vector2(0, -0.028)), "open between the horns, solid at the bottom")
	# Star opal specks are skinned to the cape so they move with it.
	var field: Node3D = gear._pieces["star_cape"]
	var stars: MeshInstance3D = field.get_node("Stars")
	t.check(stars.skin != null and stars.get_node(stars.skeleton) == rig, "the stars are skinned to the villager")
	var specks := stars.mesh.get_faces().size() / 12
	t.check(specks >= GearView.STAR_COUNT * 0.8 and specks <= GearView.STAR_COUNT * 1.3, "about %d specks (%d)" % [GearView.STAR_COUNT, specks])
	var cape_box := AABB()
	for i in body.mesh.get_surface_count():
		if body.mesh.surface_get_material(i).resource_name == "Cape":
			cape_box = body.mesh.get_aabb()
			var verts: PackedVector3Array = body.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			cape_box = AABB(verts[0], Vector3.ZERO)
			for p in verts:
				cape_box = cape_box.expand(p)
	t.check(cape_box.grow(0.03).encloses(stars.mesh.get_aabb()), "every speck lies on the cape (%s in %s)" % [stars.mesh.get_aabb(), cape_box])
	t.check((stars.material_override as StandardMaterial3D).emission_enabled, "star opal glints at night")
	# Back to the common pieces: the rare ones come off cleanly.
	gear.apply({"gloves": "kiln_gloves", "boots": "fen_boots"})
	await t.process_frame
	t.eq(gear.pieces(), ["kiln_gloves"], "rare pieces removed")
	t.check(view.find_children("Pearl*", "BoneAttachment3D", true, false).is_empty() and view.find_children("Briar*", "BoneAttachment3D", true, false).is_empty(), "no bands or pearls left on the bones")
	t.eq(gear.part_color("Hide"), Color("5a5236"), "fen boots back to their own leather")
	gear.apply({})
	t.eq(gear.part_color("Hide"), hide_home, "and the villager's own once removed")
	view.free()


## True when point p (XY) lies in any front-facing (+z) triangle of faces.
func _covers(faces: PackedVector3Array, p: Vector2) -> bool:
	for k in range(0, faces.size(), 3):
		if faces[k].z <= 0.0:
			continue
		if Geometry2D.point_is_inside_triangle(p, Vector2(faces[k].x, faces[k].y), Vector2(faces[k + 1].x, faces[k + 1].y), Vector2(faces[k + 2].x, faces[k + 2].y)):
			return true
	return false


## World speech: a bubble sits on a plate sized to its words, draws over the
## scene but hides with name tags behind walls, and stacks above a
## neighbour's bubble instead of overlapping it.
func test_speech_bubbles_read_and_stack() -> void:
	var a := CharacterView.new()
	var b := CharacterView.new()
	var far := CharacterView.new()
	for pair: Array in [[a, "Fern", Vector2i(10, 8)], [b, "Wren", Vector2i(11, 8)], [far, "Oak", Vector2i(16, 8)]]:
		t.root.add_child(pair[0])
		(pair[0] as CharacterView).setup(pair[1], false, pair[2])
	var short := SpeechBubble.say(a, "Hello there")
	t.check(short.plate != null and short.plate.mesh is QuadMesh, "the words sit on a plate")
	t.check(short.no_depth_test and short.is_in_group(Occlusion.TAGS), "drawn over the scene, hidden whole behind walls like name tags")
	var tag: Label3D = null
	for c in a.get_children():
		if c is Label3D and not c is SpeechBubble:
			tag = c
	t.check(short.render_priority > (short.plate.material_override as ShaderMaterial).render_priority and (short.plate.material_override as ShaderMaterial).render_priority > tag.render_priority, "words over plate over name tag")
	var words := short.text_size()
	t.check(short.panel_size.x > words.x and short.panel_size.y > words.y and words.x > 0.2, "the plate pads the words (%s around %s)" % [short.panel_size, words])
	var long := SpeechBubble.say(far, "y".repeat(10) + " the ferry bell rang twice at dusk and nobody knew why it did")
	t.check(long.panel_size.y > short.panel_size.y * 1.5, "a long line wraps onto more rows (%.2f vs %.2f m)" % [long.panel_size.y, short.panel_size.y])
	t.check(long.panel_size.x <= SpeechBubble.WIDTH_PX * SpeechBubble.PIXEL + SpeechBubble.PAD.x * 2.0 + 0.001, "and never grows wider than its wrap width (%.2f m)" % long.panel_size.x)
	t.check(is_equal_approx(long.position.y, SpeechBubble.HEIGHT), "a speaker standing apart is not lifted (%.3f)" % long.position.y)
	var side := SpeechBubble.say(b, "Hi!")
	var top := short.position.y + short.panel_size.y - SpeechBubble.PAD.y
	var bottom := side.position.y - SpeechBubble.PAD.y - SpeechBubble.TAIL
	t.check(bottom >= top + SpeechBubble.GAP - 0.001, "a neighbour's bubble rises above the first (bottom %.2f, first top %.2f)" % [bottom, top])
	SpeechBubble.say(a, "Again")
	await t.process_frame
	t.eq(a.get_children().filter(func(n: Node) -> bool: return n is SpeechBubble).size(), 1, "a new line replaces the speaker's old bubble")
	side.transparency = 0.4
	side._process(0.0)
	t.check(is_equal_approx(float((side.plate.material_override as ShaderMaterial).get_shader_parameter("fade")), 0.4), "the plate fades with the words")
	t.eq(Shader.MODE_SPATIAL, (side.plate.material_override as ShaderMaterial).shader.get_mode(), "the plate shader compiles as a spatial shader")
	for v in [a, b, far]:
		v.free()


## Trader lines are short enough for one bubble, plain ASCII and turn over in order.
func test_trader_lines() -> void:
	for table: Dictionary in [NpcLines.GREET, NpcLines.THANKS]:
		for id: String in table:
			var seen := {}
			for s: String in table[id]:
				t.check(s.length() > 8 and s.length() <= SpeechBubble.MAX_SHOWN and s == ChatPanel.clean(s), "%s line fits a bubble: %s" % [id, s])
				t.check(not seen.has(s), "%s does not repeat a line" % id)
				seen[s] = true
				var ascii := true
				for ch in s:
					ascii = ascii and ch.unicode_at(0) < 128
				t.check(ascii, "ASCII only: %s" % s)
	t.eq(NpcLines.line("greet", "tamsin", 0), NpcLines.GREET.tamsin[0], "the first greeting first")
	t.eq(NpcLines.line("greet", "tamsin", NpcLines.GREET.tamsin.size()), NpcLines.GREET.tamsin[0], "and round again after the last")
	t.eq(NpcLines.line("thanks", "iven", 0), "", "Iven has no trade thanks: the window sells colours, not goods")
	t.eq(NpcLines.line("greet", "nobody", 3), "", "unknown traders say nothing")


## QA QUALITY-02 #2: backed against the Hollow's walls (QA's worst view was
## (42, 27), yaw 90, pitch 22, distance 26), the spring arm used to stop at
## its 0.8 m minimum inside the hillside. The eye must stay at least 0.3 m
## above the ground at every bearing, with the focus still centred.
func test_camera_never_buried_against_walls() -> void:
	var world := _world()
	var rig := CameraRig.new()
	t.root.add_child(rig)
	rig.obstruction = world.camera_reach
	var tiles: Array[Vector2i] = [Vector2i(4, 12), Grid.BRIDGE, Grid.SOUTH_BRIDGE, Vector2i(41, 11), Vector2i(47, 10),
		Vector2i(0, 0), Vector2i(0, 28), Vector2i(55, 0), Vector2i(55, 16)]
	for y in range(Grid.HOLLOW.position.y, Grid.HOLLOW.end.y):
		for x in range(Grid.HOLLOW.position.x, Grid.HOLLOW.end.x):
			var tile := Vector2i(x, y)
			if not Grid.is_walkable(tile):
				continue
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if not Grid.is_walkable(tile + d):
					tiles.append(tile)   # against a wall or pillar
					break
	t.check(tiles.has(Vector2i(42, 27)), "QA's corner is among the wall tiles")
	var worst := INF
	var where := ""
	var buried := 0
	var drift := 0
	var samples := 0
	for tile: Vector2i in tiles:
		if not Grid.is_walkable(tile):
			continue
		world.hollow.set_inside(Grid.HOLLOW.has_point(tile))
		for yaw in range(0, 360, 45):
			for orbit: Vector2 in [Vector2(6, 2.2), Vector2(42, 11), Vector2(22, 26)]:
				rig._yaw_goal = yaw
				rig._pitch_goal = orbit.x
				rig._dist_goal = orbit.y
				rig._apply(1.0)
				rig.focus = Grid.tile_to_world(tile) + Vector3.UP * rig.focus_height()
				rig._apply(1.0)
				var eye := rig.camera.global_position
				var clear := eye.y - world.height_at(eye.x, eye.z)
				samples += 1
				if clear < worst:
					worst = clear
					where = "%s yaw %d pitch %d dist %.1f eye %s" % [tile, yaw, orbit.x, orbit.y, eye]
				if clear < 0.3:
					buried += 1
				if rig.camera.unproject_position(rig.focus).distance_to(rig.camera.get_viewport().get_visible_rect().get_center()) > 1.0:
					drift += 1
	t.eq(buried, 0, "no eye within 0.3 m of the ground over %d views (worst %.3f m at %s)" % [samples, worst, where])
	t.eq(drift, 0, "the focus stays centred while the arm swings up")
	rig.free()
	world.free()


const RACE_STATE := '{"type":"state","v":1,"tick":%d,"you":"Fern","players":[{"name":"Fern","x":14,"y":1,"action":"idle"}],"nodes":[],"inventory":{},"xp":{},"monsters":[%s]}'
const RACEHOB := '{"id":"racehob","name":"Racehob","x":15,"y":1,"phase":"%s","hp":28,"max_hp":28,"player_hp":12,"player_max_hp":12,"pulse_in":%d,"pulse_steps":%d,"guard_steps":4,"rest_ms":0,"xp":20,"damage":4,"recovery":0,"common":"perch","rare":"heartwood","rare_one_in":%d,"locked":false,"rhythm":"%s","opponent":"Fern"}'


func _racehob_row(phase: String, pulse_in: int, steps: int, rhythm: String, odds := 10000) -> Dictionary:
	var parsed := Protocol.parse(RACE_STATE % [pulse_in + 1, RACEHOB % [phase, pulse_in, steps, odds, rhythm]])
	var monsters: Array = parsed.get("state", {}).get("monsters", [])
	return monsters[0] if monsters.size() == 1 else {}


## DEV-040: the Racehob on its sluice. The client accepts its id and its knock
## rhythms, as the server sends them; its tail knocks follow the server's pulse
## countdown, one every three ticks, so the pulse lands on the missing knock.
func test_racehob_counts_its_knocks_on_the_sluice() -> void:
	var row := _racehob_row("duel", 12, 12, "knock3")
	t.check(not row.is_empty() and row.id == "racehob" and row.rhythm == "knock3", "the Racehob and its knock rhythm parse")
	t.check(row.common == "perch" and row.rare == "heartwood" and row.rare_one_in == 10000, "its perch and the server's 1 in 10000 heartwood parse")
	t.check(_racehob_row("duel", 12, 12, "knock3", 0).is_empty(), "rare odds of 0 are refused, as for every creature")
	t.check(not _racehob_row("duel", 12, 12, "knock4").has("rhythm"), "an unknown knock count is dropped")
	var View := load("res://scripts/world/monster_view.gd")
	for phrase: Array in [["knock3", 12, [0, 0, 0, 1, 1, 1, 2, 2, 2, 3, 3, 3]], ["knock2", 9, [0, 0, 0, 1, 1, 1, 2, 2, 2]], ["knock1", 6, [0, 0, 0, 1, 1, 1]]]:
		var heard := []
		for left in range(phrase[1], 0, -1):
			heard.append(View.knocks_struck({"phase": "duel", "rhythm": phrase[0], "pulse_in": left}))
		t.eq(heard, phrase[2], "%s knocks at 9/6/3 below its %d-step beat" % [phrase[0], phrase[1]])
	t.eq(View.knocks_struck({"phase": "ready", "rhythm": "knock3", "pulse_in": 3}), 0, "no knocks outside a duel")
	var v: Node3D = View.new()
	t.root.add_child(v)
	v.setup("racehob")
	v.refresh(_racehob_row("ready", 0, 12, "knock3"), Vector3(14, 0, 1), "")
	for i in 30:
		v._process(0.05)
	t.check(absf(angle_difference(v._body.rotation.y, PI * 0.5)) < 0.05, "at rest it lies along the beam")
	var belly: float = v.global_position.y + v._body.position.y - 0.09
	t.check(absf(belly - WorldBuilder.SLUICE_TOP) < 0.03, "it lies on the beam, not in the water (%.3f)" % belly)
	t.check(absf(v.aim_point().y - v.global_position.y - 0.3) < 0.01, "spells aim at its low body")
	t.check(not v._splash.visible and v.knocks == 0, "quiet before a duel")
	v.refresh(_racehob_row("duel", 12, 12, "knock3"), Vector3(14, 0, 1), "")
	for i in 12:
		v._process(0.05)
	t.check(v._tail.rotation.x > 0.8, "the tail lifts high before a knock (%.2f)" % v._tail.rotation.x)
	var splashes := 0
	for left in [11, 10, 9]:
		v.refresh(_racehob_row("duel", left, 12, "knock3"), Vector3(14, 0, 1), "")
		splashes += 1 if v._splash.visible else 0
	t.check(splashes == 1 and v.knocks == 1, "the first knock lands at 9 with one splash ring")
	var lowest := 9.0
	for i in 6:
		v._process(0.02)
		lowest = minf(lowest, v._tail.rotation.x)
	t.check(lowest < 0.2, "the paddle comes down on the knock (%.2f)" % lowest)
	var ring: Vector3 = v._splash.global_position
	t.check(absf(ring.y - (v.WATER_Y + 0.012)) < 0.001, "the splash rings the water surface")
	t.check(ring.x > WorldBuilder.SLUICE.x + 0.2 and absf(ring.x - WorldBuilder.SLUICE.x) < 0.8, "behind it, away from Fern, still over the river (%.2f)" % ring.x)
	for left in [8, 7, 6, 5, 4, 3]:
		v.refresh(_racehob_row("duel", left, 12, "knock3"), Vector3(14, 0, 1), "")
	t.check(v.knocks == 3 and v._warning, "after the third knock the Ward window is open")
	for i in 20:
		v._process(0.05)
	t.check(v._tail.rotation.x < 0.5, "no fourth knock is coming: the tail stays low (%.2f)" % v._tail.rotation.x)
	for i in 20:
		v._process(0.05)
	t.check(not v._splash.visible, "the ring fades")
	v.refresh(_racehob_row("duel", 9, 9, "knock2"), Vector3(14, 0, 1), "")
	t.check(v.knocks == 0 and v.knocks_due() == 2, "a new beat starts counting again")
	v.free()


## DEV-040: the millrace stage comes only from the local journal entry, and
## Iven's window shows the stray thread, then the mended sill.
func test_millrace_stage_from_the_journal() -> void:
	var objectives := func(thread: int, den: int, hob: int) -> Array:
		return [{"label": "a", "current": thread, "required": 1}, {"label": "b", "current": den, "required": 1}, {"label": "c", "current": hob, "required": 1}]
	t.eq(MillraceTrail.stage_of({}), "", "no story on this server: no change")
	for status: String in ["locked", "available"]:
		t.eq(MillraceTrail.stage_of({"status": status, "objectives": objectives.call(0, 0, 0)}), "open", "%s: the clue is there for everyone" % status)
	t.eq(MillraceTrail.stage_of({"status": "active", "objectives": objectives.call(1, 0, 0)}), "open", "thread followed, den not found")
	t.eq(MillraceTrail.stage_of({"status": "active", "objectives": objectives.call(1, 1, 0)}), "found", "den found")
	t.eq(MillraceTrail.stage_of({"status": "active", "objectives": objectives.call(1, 1, 1)}), "found", "beaten, not yet claimed")
	t.eq(MillraceTrail.stage_of({"status": "complete", "objectives": objectives.call(1, 1, 1)}), "done", "claimed")
	t.eq(MillraceTrail.stage_of({"status": "active", "objectives": [{"label": "b", "current": 0, "required": 0}, {"label": "b", "current": 0, "required": 0}]}), "open", "a zero requirement never counts as found")
	t.eq([MillraceTrail.is_night(1259), MillraceTrail.is_night(1260), MillraceTrail.is_night(0), MillraceTrail.is_night(299), MillraceTrail.is_night(300)], [false, true, true, true, false], "night runs from 21:00 to 05:00")
	var window := ClothierView.new()
	t.root.add_child(window)
	window.setup({"x": 12, "y": 4, "name": "Iven Pell"})
	window.set_millrace("open")
	t.check(window._stray.visible and not window._mended.visible, "open: one blue thread unravels from the drying length")
	window.set_millrace("done")
	t.check(not window._stray.visible and window._mended.visible, "done: a fringe on the sill and blue left on the arm")
	window.set_millrace("")
	t.check(not window._stray.visible and not window._mended.visible, "no story: the window is unchanged")
	window.free()


## DEV-040: Iven speaks to the local character's millrace stage, in Story's
## words, and a long line is said in bubble-sized parts, never cut off.
func test_iven_millrace_lines() -> void:
	var entry := func(status: String, counts: Array) -> Dictionary:
		var objectives := []
		for c: int in counts:
			objectives.append({"label": "x", "current": c, "required": 1})
		return {"status": status, "objectives": objectives}
	t.eq(NpcLines.millrace_key({}, false), "", "no story: everyday greetings")
	t.eq(NpcLines.millrace_key(entry.call("locked", [0, 0, 0]), false), "", "not offered yet: everyday greetings")
	t.eq(NpcLines.millrace_key(entry.call("available", [0, 0, 0]), false), "available", "offered: she complains about the blue")
	var stages := []
	for counts: Array in [[0, 0, 0], [1, 0, 0], [1, 1, 0], [1, 1, 1]]:
		stages.append(NpcLines.millrace_key(entry.call("active", counts), false))
	t.eq(stages, ["available", "thread", "den", "racehob"], "active stages follow the ordered objectives")
	t.eq(NpcLines.millrace_key(entry.call("active", [0, 1, 1]), false), "available", "counts out of order never skip ahead")
	t.eq([NpcLines.millrace_key(entry.call("complete", [1, 1, 1]), false), NpcLines.millrace_key(entry.call("complete", [1, 1, 1]), true)], ["complete", "complete_night"], "after the claim, a night line by night")
	for key: String in NpcLines.MILLRACE:
		for line: String in NpcLines.MILLRACE[key]:
			var parts := NpcLines.parts(line)
			t.eq(" ".join(parts), line, "%s: the parts say the whole line" % key)
			for p: String in parts:
				t.check(p.length() <= SpeechBubble.MAX_SHOWN and p == ChatPanel.clean(p), "%s part fits a bubble: %s" % [key, p])
			var ascii := true
			for ch in line:
				ascii = ascii and ch.unicode_at(0) < 128
			t.check(ascii, "ASCII only: %s" % line)
	t.eq(NpcLines.parts(NpcLines.MILLRACE.thread[0]).size(), 2, "the long upriver line is said in two parts")
	t.eq(NpcLines.millrace_line("den", 3), NpcLines.MILLRACE.den[1], "stage lines turn over in order")
	t.eq(NpcLines.millrace_line("nothing", 0), "", "unknown stage: nothing")
	var speaker := Node3D.new()
	t.root.add_child(speaker)
	var first := SpeechBubble.say_all(speaker, NpcLines.parts(NpcLines.MILLRACE.racehob[0]))
	t.check(first.text.begins_with("You saw it?") and first._next.size() == 1, "the first part shows, one to follow")
	first._continue()
	var second: SpeechBubble = speaker.get_node_or_null("SpeechBubble")
	t.check(second != null and second != first and second.text.ends_with("cross or flattered.") and second._next.is_empty(), "the next part takes its place")
	t.check(not first.visible, "the said part steps aside")
	t.check(SpeechBubble.say_all(speaker, [] as Array[String]) == null, "nothing to say: no bubble")
	speaker.free()


## Traders notice a villager who comes close: they turn toward the nearest
## one, never further than NpcAttention.ARC from their counter, and settle
## back when nobody is near. A walking figure keeps its own facing.
func test_traders_turn_toward_a_nearby_villager() -> void:
	var at := Vector3(8, 0, 4)
	var home := 0.0   # facing +z
	t.check(is_equal_approx(NpcAttention.goal_yaw(home, at, [] as Array[Vector3]), home), "nobody near: the counter")
	t.check(is_equal_approx(NpcAttention.goal_yaw(home, at, [Vector3(8, 0, 9)] as Array[Vector3]), home), "beyond reach: the counter")
	var right := NpcAttention.goal_yaw(home, at, [Vector3(9.5, 0, 5.5)] as Array[Vector3])
	t.check(absf(right - PI * 0.25) < 0.001, "a villager off to one side is faced (%.2f)" % right)
	var behind := NpcAttention.goal_yaw(home, at, [Vector3(8.5, 0, 2.0)] as Array[Vector3])
	t.check(absf(behind - NpcAttention.ARC) < 0.001, "never turns its back on the counter (%.2f)" % behind)
	var nearest := NpcAttention.goal_yaw(home, at, [Vector3(10.5, 0, 4), Vector3(7, 0, 5)] as Array[Vector3])
	t.check(absf(nearest - atan2(-1.0, 1.0)) < 0.001, "the nearest villager wins (%.2f)" % nearest)
	t.check(is_equal_approx(NpcAttention.goal_yaw(home, at, [Vector3(8.1, 0, 4.1)] as Array[Vector3]), home), "someone on its own spot is ignored")
	var figure := CharacterView.new()
	t.root.add_child(figure)
	figure.setup("Nella Vey", false, Vector2i(8, 4))
	figure.rotation.y = home
	var villager: Array[Vector3] = [figure.global_position + Vector3(1.5, 0, 1.5)]
	for i in 60:
		NpcAttention.attend(figure, villager, 1.0 / 30.0)
	t.check(absf(angle_difference(figure.rotation.y, PI * 0.25)) < 0.05, "she turns to the villager (%.2f)" % figure.rotation.y)
	for i in 150:
		NpcAttention.attend(figure, [] as Array[Vector3], 1.0 / 30.0)
	t.check(absf(angle_difference(figure.rotation.y, home)) < 0.05, "and settles back to the counter (%.2f)" % figure.rotation.y)
	figure.action = "walk"
	figure.rotation.y = 1.0
	NpcAttention.attend(figure, villager, 0.5)
	t.check(is_equal_approx(figure.rotation.y, 1.0), "a walking figure keeps its own facing")
	figure.free()
