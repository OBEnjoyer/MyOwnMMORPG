extends SceneTree
## One rendered client sharing a fresh village with seven connected peers.
## Hold the camera and daylight fixed while measuring all four presets.


func _stats(data: Array[float]) -> Dictionary:
	data.sort()
	return {"p50": snappedf(data[data.size() / 2], 0.01),
		"p95": snappedf(data[int(data.size() * 0.95)], 0.01),
		"max": snappedf(data.back(), 0.01)}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var site := "square"
	for arg in args:
		if arg.begins_with("--probe="):
			site = arg.trim_prefix("--probe=")
			args.erase(arg)
			break
	if site not in ["square", "shore", "cave", "town"]:
		printerr("Unknown location")
		quit(1)
		return
	var config := ClientConfig.from_args(args)
	if not config.url.begins_with("ws://127.0.0.1:") or config.url == ClientConfig.DEFAULT_URL:
		printerr("Use a fresh isolated world")
		quit(1)
		return
	var path := config.screenshot_path.get_basename() + "-" + site + ".png"
	config.screenshot_path = ""
	config.show_title = false
	var scene = load("res://scenes/main.tscn").instantiate()
	scene.config = config
	root.add_child(scene)
	current_scene = scene
	var until := Time.get_ticks_msec() + 24000
	while not scene.state.has_state or scene.characters.size() != 8:
		if Time.get_ticks_msec() > until:
			printerr("Expected eight connected players, got %d player records and %d models at tick %d" % [scene.state.players.size(), scene.characters.size(), scene.state.tick])
			quit(1)
			return
		await process_frame
	until = Time.get_ticks_msec() + 12000
	if site != "square":
		var poses := {"shore": Vector3(149, 18, 6.8), "cave": Vector3(-88, 27, 4.5), "town": Vector3(42, 33, 8.7)}
		var pose: Vector3 = poses[site]
		var targets := {"shore": Vector2i(14, 26), "cave": Vector2i(37, 23), "town": Vector2i(44, 8)}
		scene.rig._yaw_goal = pose.x
		scene.rig._pitch_goal = pose.y
		scene.rig._dist_goal = pose.z
		scene._request_move(targets[site])
		while not _on_site(scene.state, site):
			if Time.get_ticks_msec() > until:
				printerr("Could not reach " + site)
				quit(1)
				return
			await process_frame
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for level: String in Quality.LEVELS:
		scene._set_quality(level, false)
		if not await _sample(scene, site, level):
			quit(1)
			return
		if level == "high" or level == "low":
			await RenderingServer.frame_post_draw
			var dest := path if level == "high" else path.get_basename() + "-low.png"
			if FileAccess.file_exists(dest) or root.get_texture().get_image().save_png(dest) != OK:
				printerr("Fresh output path required")
				quit(1)
				return
	scene.queue_free()
	await create_timer(0.15).timeout
	print("PASS eight players")
	quit(0)


func _on_site(state: WorldState, site: String) -> bool:
	var p := state.local_player()
	if site == "town":
		return state.region() == "larkcross" and p.get("x") == 44 and p.get("y") == 8 and p.get("action") == "idle"
	if site == "cave":
		return state.region() == "hollow" and p.get("x") == 37 and p.get("y") == 23 and p.get("action") == "idle"
	return state.region() == "lowmere" and p.get("x") == 14 and p.get("y") == 26 and p.get("action") == "idle"


func _sample(scene, site: String, level: String) -> bool:
	await create_timer(2.0).timeout
	if site == "cave":
		var eye: Vector3 = scene.rig.camera.global_position
		var chest: Vector3 = scene.characters[scene.state.you].global_position + Vector3.UP
		var reach: float = scene.world.ray_sight(eye, eye.direction_to(chest))
		if reach < eye.distance_to(chest) or not scene.rig.camera.is_position_in_frustum(chest):
			printerr("View into the Hollow is obstructed")
			return false
	var frame: Array[float] = []
	var gpu: Array[float] = []
	var tick: int = scene.state.tick
	var previous := Time.get_ticks_usec()
	for i in 600:
		await process_frame
		var now := Time.get_ticks_usec()
		frame.append((now - previous) / 1000.0)
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		previous = now
		if scene.characters.size() != 8 or not scene.hud.visible or (site != "square" and not _on_site(scene.state, site)):
			printerr("Lost a player or HUD")
			return false
	if scene.state.tick <= tick or gpu.max() <= 0:
		printerr("Missing live ticks or GPU measurements")
		return false
	print(site.to_upper(), " ", JSON.stringify({"level": level, "frames": frame.size(), "ticks": scene.state.tick - tick,
		"frame_ms": _stats(frame), "gpu_ms": _stats(gpu), "gpu": RenderingServer.get_video_adapter_name(),
		"viewport": root.size, "video_memory_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)}))
	return true
