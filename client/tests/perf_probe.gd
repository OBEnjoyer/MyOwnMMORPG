extends SceneTree
## Render performance per graphics preset. Builds the village, fixes a
## camera over the square, and for each level records CPU and GPU frame
## times after a warm-up. Needs a real renderer: run windowed, e.g.
##   godot --path client --script res://tests/perf_probe.gd -- --frames=240 --out=perf.json
## Optional: --levels=low,high  --sky=1260,rain (any Atmosphere preview).
## Under --headless the dummy renderer reports zero GPU time; the run only
## proves the harness works.

var frames := 240
var warmup := 60
var levels: PackedStringArray = Quality.LEVELS
var out_path := ""
var world: WorldBuilder
var results := {}
var _level_index := -1
var _frame := 0
var _cpu: PackedFloat64Array = []
var _gpu: PackedFloat64Array = []
var _last_usec := 0


func _init() -> void:
	for raw: String in OS.get_cmdline_user_args():
		if raw.begins_with("--frames=") and raw.substr(9).is_valid_int():
			frames = clampi(raw.substr(9).to_int(), 30, 5000)
		elif raw.begins_with("--levels="):
			var picked: PackedStringArray = []
			for l in raw.substr(9).split(",", false):
				if Quality.valid(l):
					picked.append(l)
			if not picked.is_empty():
				levels = picked
		elif raw.begins_with("--out="):
			out_path = raw.substr(6)
	world = WorldBuilder.new()
	root.add_child(world)
	world.build()
	var cam := Camera3D.new()
	cam.fov = 55.0
	world.add_child(cam)
	cam.look_at_from_position(Vector3(7.0, 9.0, 17.0), Vector3(8.0, 0.5, 5.0))
	cam.current = true
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	_next_level()


func _next_level() -> void:
	_level_index += 1
	if _level_index >= levels.size():
		_finish()
		return
	Quality.apply(levels[_level_index], world, root)
	_frame = 0
	_cpu.clear()
	_gpu.clear()
	_last_usec = Time.get_ticks_usec()


func _process(_delta: float) -> bool:
	if _level_index >= levels.size():
		return true
	var now := Time.get_ticks_usec()
	var frame_ms := (now - _last_usec) / 1000.0
	_last_usec = now
	_frame += 1
	if _frame > warmup:
		_cpu.append(frame_ms)
		_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
	if _frame >= warmup + frames:
		results[levels[_level_index]] = {"frame_ms": _stats(_cpu), "gpu_ms": _stats(_gpu),
			"grass_clumps": world.grass_clumps, "renderer": RenderingServer.get_video_adapter_name()}
		_next_level()
	return false


static func _stats(v: PackedFloat64Array) -> Dictionary:
	if v.is_empty():
		return {}
	var s := v.duplicate()
	s.sort()
	var total := 0.0
	for x in s:
		total += x
	return {"avg": snappedf(total / s.size(), 0.01), "p50": snappedf(s[s.size() / 2], 0.01),
		"p95": snappedf(s[mini(int(s.size() * 0.95), s.size() - 1)], 0.01), "max": snappedf(s[-1], 0.01)}


func _finish() -> void:
	var text := JSON.stringify({"frames": frames, "viewport": root.size, "results": results}, "  ")
	print(text)
	if out_path != "":
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		if f != null:
			f.store_string(text)
	quit()
