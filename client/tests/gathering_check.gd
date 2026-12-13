extends SceneTree
## Check the path from an authoritative snapshot through the HUD and both rigs.
## This fixture grants no rewards. Only a real server can complete an activity.

const MockServer := preload("res://tests/mock_ws_server.gd")
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		errors += 1


func _run() -> void:
	var server := MockServer.new()
	if server.start() != OK:
		push_error("Could not open the local test fixture")
		quit(1)
		return
	var scene = load("res://scenes/main.tscn").instantiate()
	scene.config = ClientConfig.from_args(PackedStringArray(["--url=ws://127.0.0.1:%d/ws" % server.port]))
	root.add_child(scene)
	var s := MockServer.state(1, "Fern", 17, 5)
	s.nodes.append({"id": "t4", "kind": "tree", "name": "Willow", "skill": "woodcutting",
		"level": 2, "steps": 16, "xp": 25, "item": "willow", "x": 18, "y": 5, "ready": true})
	s.activities = [{"id": "pool2", "skill": "fishing", "item": "perch", "name": "Perch",
		"level": 2, "steps": 18, "xp": 25, "x": 15, "y": 4, "ready": true}]
	s.skills = [{"id": "woodcutting", "level": 1, "xp": 0, "floor": 0, "next": 20}]
	s.players.append({"name": "Oak", "x": 16, "y": 4, "action": "gather",
		"gather": {"id": "pool2", "skill": "fishing", "elapsed": 3, "steps": 18}})
	scene._on_state(Protocol.parse(JSON.stringify(s)).state)
	_check(not scene._can_gather(scene.state.nodes.t4, Vector2i(18, 5)), "Willow unlocked early")
	_check(scene.state.activities.pool2.item == "perch", "Missing higher-tier fish")
	s.tick = 2
	s.skills[0].level = 2
	s.players[0].action = "gather"
	s.players[0].gather = {"id": "t4", "skill": "woodcutting", "elapsed": 8, "steps": 16}
	scene._on_state(Protocol.parse(JSON.stringify(s)).state)
	scene._update_peer_targets()
	_check(scene._can_gather(scene.state.nodes.t4, Vector2i(18, 5)), "Level 2 remained locked")
	_check(is_equal_approx(scene.hud.gather_progress(), 0.5), "Wrong personal progress")
	_check(scene.characters.Fern.gather_target == Vector3(18, 0, 5), "Willow target lost")
	_check(scene.characters.Oak.gather_kind == "fish", "Peer used the wrong gathering motion")
	var actor: CharacterView = scene.characters.Fern
	actor.set_process(false)
	var impacts := 0
	for frame in 110:
		actor._process(1.0 / 60)
		if actor.consume_impact():
			impacts += 1
	_check(impacts >= 1 and impacts <= 2, "Chop contacts drifted from the animation")
	_check(scene.state.inventory.wood == 0, "Animation created an item")
	s.tick = 3
	s.players[0].action = "walk"
	scene._on_state(Protocol.parse(JSON.stringify(s)).state)
	_check(scene.hud.gather_progress() == 0.0, "Stale progress after movement")
	_check(scene.state.local_player().gather.is_empty(), "Walk retained work data")
	s.tick = 4
	s.players[0].action = "craft"
	s.players[0].craft_id = "stew"
	scene._on_state(Protocol.parse(JSON.stringify(s)).state)
	_check(actor._recipe == "stew", "Lost production activity")
	s.tick = 5
	s.players[0].action = "gather"
	s.players[0].gather.steps = 0
	var parsed := Protocol.parse(JSON.stringify(s))
	_check(parsed.state.players[0].gather.is_empty(), "Invalid timer accepted")
	scene.free()
	server.stop()
	# Let queued frees and the audio server release what the scene played
	# before quitting, so a clean run reports no leaked instances. Headless
	# frames outrun the mixer thread, so wait a little real time as well.
	for i in 2:
		await process_frame
	await create_timer(0.3).timeout
	if errors == 0:
		print("PASS level gates, progress, peer targets, skill animation, interruption and malformed timers")
	quit(0 if errors == 0 else 1)
