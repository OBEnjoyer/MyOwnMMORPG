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
	world.free()