extends SceneTree
## Real server check for interrupted work, personal speed and skill unlocks.
## First start a new village on a separate loopback port with an empty save.
## godot --path client --script res://tests/gathering_loop.gd -- --url=ws://127.0.0.1:8795/ws

var scene
var state: WorldState
var stage := "join"
var tick := -1
var deadline := 0
var prefix := ""
var seen_work := false
var original_steps := 0
var original_fishing := 0


func _initialize() -> void:
	var config := ClientConfig.from_args(OS.get_cmdline_user_args())
	if not config.url.begins_with("ws://127.0.0.1:") or config.url == ClientConfig.DEFAULT_URL:
		_fail("use an isolated loopback village with a new database")
		return
	prefix = config.screenshot_path.get_basename()
	config.screenshot_path = ""
	scene = load("res://scenes/main.tscn").instantiate()
	scene.config = config
	root.add_child(scene)
	current_scene = scene
	state = scene.state
	deadline = Time.get_ticks_msec() + 90000
	await process_frame
	scene.net.server_error.connect(func(code, detail): _fail(code + " " + detail))


func _fail(message: String) -> void:
	printerr("FAIL ", stage, " ", message)
	quit(1)


func _capture(tag: String) -> void:
	if prefix.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := prefix + "-" + tag + ".png"
	if FileAccess.file_exists(path) or root.get_texture().get_image().save_png(path) != OK:
		_fail("cannot create capture")


func _process(_delta: float) -> bool:
	if scene == null:
		return false
	if Time.get_ticks_msec() >= deadline:
		_fail("timed out")
		return false
	if not state.has_state or tick == state.tick:
		return false
	tick = state.tick
	var me := state.local_player()
	var progress: Dictionary = me.get("gather", {})
	var bag := state.inventory
	match stage:
		"join":
			if not state.nodes.has("t4") or not state.activities.has("pool2") or state.xp.woodcutting != 0:
				_fail("expected new character and tiered server")
				return false
			original_steps = state.nodes.t1.steps
			original_fishing = state.activities.pool.steps
			if original_steps < 2 or original_fishing < 2:
				_fail("instant gathering")
			scene._send_quest("accept", "frame")
			stage = "accepted"
		"accepted":
			if state.quest("frame").status == "active":
				scene._request_gather(scene.node_views.t1)
				stage = "interrupt"
		"interrupt":
			if not progress.is_empty() and progress.elapsed >= 3:
				if bag.wood != 0 or scene.hud.gather_progress() <= 0.0:
					_fail("early reward or missing progress")
				scene.net.send_stop()
				stage = "stopped"
		"stopped":
			if me.action == "idle":
				if bag.wood != 0 or state.xp.woodcutting != 0 or scene.hud.gather_progress() > 0:
					_fail("cancel retained XP, item or progress")
				scene._request_gather(scene.node_views.t1)
				stage = "wood"
		"wood":
			if not seen_work and not progress.is_empty() and progress.elapsed >= 5:
				_capture("chopping")
				seen_work = true
			if bag.wood == 1:
				if not seen_work:
					_fail("no chopping pose")
				scene._request_gather(scene.node_views.r1)
				stage = "ore"
		"ore":
			if bag.ore == 1:
				scene._send_quest("complete", "frame")
				stage = "unlock"
		"unlock":
			if state.quest("frame").status == "complete":
				if state.nodes.t1.steps >= original_steps or state.activities.pool.steps != original_fishing:
					_fail("speed did not respect personal skill")
				if not scene._can_gather(state.nodes.t4, Vector2i(18, 5)):
					_fail("willow did not unlock")
				print("Alder ", original_steps, " to ", state.nodes.t1.steps, " ticks. Fishing ", original_fishing)
				scene._request_gather(scene.node_views.t4)
				stage = "willow"
				seen_work = false
		"willow":
			if not seen_work and not progress.is_empty() and progress.elapsed >= 5:
				_capture("willow")
				seen_work = true
			if bag.willow == 1:
				if not seen_work or state.xp.woodcutting != 45:
					_fail("wrong tier reward")
				scene._request_activity(scene.activity_views.pool)
				stage = "fish"
				seen_work = false
		"fish":
			if not seen_work and not progress.is_empty() and progress.elapsed >= 6:
				if bag.fish != 0 or not scene.characters[state.you]._float.visible:
					_fail("early fish or missing fishing rig")
				_capture("fishing")
				seen_work = true
			if bag.fish == 1:
				if not seen_work or state.xp.fishing != 10:
					_fail("unexpected fishing result")
					return false
				print("PASS cancellation, personal speed, willow reward, sustained fishing and HUD")
				quit(0)
	return false
