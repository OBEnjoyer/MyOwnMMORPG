extends SceneTree
## One rendered client sharing a fresh village with seven connected peers.
## Keep the camera, sky and quality fixed for like-for-like comparisons.


func _stats(data: Array[float]) -> Dictionary:
	data.sort()
	return {"p50": snappedf(data[data.size() / 2], 0.01),
		"p95": snappedf(data[int(data.size() * 0.95)], 0.01),
		"max": snappedf(data.back(), 0.01)}


func _initialize() -> void:
	var config := ClientConfig.from_args(OS.get_cmdline_user_args())
	if not config.url.begins_with("ws://127.0.0.1:") or config.url == ClientConfig.DEFAULT_URL:
		printerr("Use a fresh isolated world")
		quit(1)
		return
	var path := config.screenshot_path.get_basename() + "-square.png"
	config.screenshot_path = ""
	config.show_title = false
	var scene = load("res://scenes/main.tscn").instantiate()
	scene.config = config
	root.add_child(scene)
	current_scene = scene
	var until := Time.get_ticks_msec() + 12000
	while not scene.state.has_state or scene.characters.size() != 8:
		if Time.get_ticks_msec() > until:
			printerr("Expected eight connected players")
			quit(1)
			return
		await process_frame
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	await create_timer(2.0).timeout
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
		if scene.characters.size() != 8 or not scene.hud.visible:
			printerr("Lost a player or HUD")
			quit(1)
			return
	if scene.state.tick <= tick or gpu.max() <= 0:
		printerr("Missing live ticks or GPU measurements")
		quit(1)
		return
	print("SQUARE ", JSON.stringify({"frames": frame.size(), "ticks": scene.state.tick - tick,
		"frame_ms": _stats(frame), "gpu_ms": _stats(gpu), "gpu": RenderingServer.get_video_adapter_name(),
		"viewport": root.size, "video_memory_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)}))
	await RenderingServer.frame_post_draw
	if FileAccess.file_exists(path) or root.get_texture().get_image().save_png(path) != OK:
		printerr("Fresh output path required")
		quit(1)
		return
	scene.queue_free()
	await create_timer(0.15).timeout
	print("PASS eight players")
	quit(0)
