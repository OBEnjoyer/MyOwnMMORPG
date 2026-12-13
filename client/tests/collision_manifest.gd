extends SceneTree
## Prints the client scenery collision manifest as JSON for the server's
## state.blocked: building footprints and solid props in world metres, and
## every grid tile (the valley x 0..32, y 0..28 and Bellglass Hollow) any of
## them overlaps. Run headless:
##   godot --headless --path client --script res://tests/collision_manifest.gd


func _init() -> void:
	var world := WorldBuilder.new()
	root.add_child(world)
	world.build()
	var buildings: Array = []
	var props: Array = []
	var tiles := {}
	for f: Rect2 in world.footprints:
		buildings.append({"x0": snappedf(f.position.x, 0.01), "z0": snappedf(f.position.y, 0.01), "x1": snappedf(f.end.x, 0.01), "z1": snappedf(f.end.y, 0.01)})
		var walls := f.grow(-0.75)   # door-step allowance is part of the footprint
		for y in Grid.HEIGHT:
			for x in Grid.WIDTH:
				if Rect2(Vector2(x - 0.5, y - 0.5), Vector2.ONE).intersection(walls).get_area() > 0.0001:
					tiles[Vector2i(x, y)] = true
	for ob: Vector3 in world.obstacles:
		props.append({"x": snappedf(ob.x, 0.01), "z": snappedf(ob.y, 0.01), "r": snappedf(ob.z, 0.01)})
		for y in Grid.HEIGHT:
			for x in Grid.WIDTH:
				var near := Vector2(clampf(ob.x, x - 0.5, x + 0.5), clampf(ob.y, y - 0.5, y + 0.5))
				if near.distance_to(Vector2(ob.x, ob.y)) < ob.z:
					tiles[Vector2i(x, y)] = true
	var blocked: Array = []
	for k: Vector2i in tiles:
		if not Grid.in_bounds(k):   # props east of the valley but outside the hollow are off the grid
			continue
		blocked.append({"x": k.x, "y": k.y, "walkable_in_grid": Grid.is_walkable(k, {})})
	blocked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.y * 100 + a.x < b.y * 100 + b.x)
	print(JSON.stringify({"buildings": buildings, "props": props, "grid_tiles": blocked}))
	world.free()
	quit()
