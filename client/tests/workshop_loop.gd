extends SceneTree
## Standalone integration test. Use an isolated new server with a fresh save
## Set BELLWATER_FULL_TRADES=1 to exercise all 15 skills and rebuild the ferry bell.
## godot --path client --script res://tests/workshop_loop.gd -- --url=ws://127.0.0.1:8795/ws

var game
var state: WorldState
var step := "join"
var deadline := 0
var screenshot := ""
var guards := 0
var guarded := false
var last_tick := -1
var extended := OS.get_environment("BELLWATER_FULL_TRADES") == "1"
var jobs := [
	["herbs", "herbs"], ["flax"], ["cloth"], ["t1", "wood"], ["board"],
	["r1", "ore"], ["rivets"], ["skiff"], ["chart"], ["t3", "wood"],
	["r2", "ore"], ["inlay"], ["plate"], ["bellwork"], ["t1", "wood"],
	["board"], ["r1", "ore"], ["rivets"]
]
var deliveries := ["board", "rivets", "bellwork", "chime"]
var job := 0
var part := 0


func _initialize() -> void:
	var config := ClientConfig.from_args(OS.get_cmdline_user_args())
	if not config.url.begins_with("ws://127.0.0.1:") or config.url == ClientConfig.DEFAULT_URL:
		_fail("use a new loopback test village on a separate port")
		return
	screenshot = config.screenshot_path
	config.screenshot_path = ""
	game = load("res://scenes/main.tscn").instantiate()
	game.config = config
	root.add_child(game)
	current_scene = game
	state = game.state
	deadline = Time.get_ticks_msec() + (180000 if extended else 65000)
	await process_frame
	game.net.server_error.connect(func(code, detail): _fail(code + " " + detail))


func _fail(detail: String) -> void:
	printerr("FAIL ", step, " ", detail)
	quit(1)


func _click(button: Button) -> void:
	if not is_instance_valid(button) or not button.is_visible_in_tree() or button.disabled:
		_fail("button unavailable")
		return
	var pos := button.get_global_rect().get_center()
	var caption := button.text.get_slice("\n", 0)
	for down in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = pos
		mouse.global_position = pos
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = down
		root.push_input(mouse, true)
	print("Clicked ", caption)


func _capture(suffix: String) -> void:
	if screenshot == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := screenshot.get_basename() + suffix + ".png"
	if FileAccess.file_exists(path) or root.get_texture().get_image().save_png(path) != OK:
		_fail("could not write new render")


func _process(_delta: float) -> bool:
	if game == null:
		return false
	if Time.get_ticks_msec() > deadline:
		_fail("timeout")
		return false
	if state == null or not state.has_state or last_tick == state.tick:
		return false
	last_tick = state.tick
	var inv := state.inventory
	var shop = game.workshop
	var e := state.encounter
	match step:
		"join":
			if state.quest("frame").get("status") != "available" or inv.wood != 0 or inv.ore != 0:
				_fail("expected new character")
				return false
			if state.skills.size() < 15 or shop.choices.size() < 11 or e.is_empty():
				_fail("missing activities")
				return false
			game._send_quest("accept", "frame")
			step = "accepted"
		"accepted":
			if state.quest("frame").status == "active":
				game._request_gather(game.node_views.t1)
				step = "wood"
		"wood":
			if inv.wood == 1:
				game._request_gather(game.node_views.r1)
				step = "ore"
		"ore":
			if inv.ore == 1:
				game._send_quest("complete", "frame")
				step = "frame"
		"frame":
			if state.quest("frame").status == "complete":
				_click(shop.opener)
				step = "open"
		"open":
			_capture("-workshop")
			_click(shop.choices.badge)
			step = "crafted"
		"crafted":
			if inv.badge == 1:
				step = "equip"
		"equip":
			_click(shop.equipment)
			step = "equipped"
		"equipped":
			if state.local_player().get("equipped") == "badge":
				game._send_quest("accept", "survey")
				step = "survey"
		"survey":
			if state.quest("survey").status == "active":
				game._request_activity(game.activity_views.pool)
				step = "fish"
		"fish":
			if inv.fish == 1:
				game._request_activity(game.activity_views.herbs)
				step = "herbs"
		"herbs":
			if inv.herbs == 1:
				game._send_quest("complete", "survey")
				step = "cooking"
		"cooking":
			if state.quest("survey").status == "complete":
				shop.scroll.ensure_control_visible(shop.choices.stew)
				step = "cook"
		"cook":
			_click(shop.choices.stew)
			step = "stew"
		"stew":
			if inv.stew == 1 and state.xp.cooking == 15:
				game._send_quest("accept", "echo")
				step = "echo"
		"echo":
			if state.quest("echo").status == "active":
				_click(shop.encounter)
				step = "duel"
		"duel":
			if e.phase == "duel" and e.opponent == state.you and e.guarding:
				guarded = true
			if e.phase == "duel" and e.opponent == state.you and e.pulse_in <= e.guard_steps and not e.guarding:
				if guards == 0:
					_capture("-sprite")
				_click(shop.encounter)
				guards += 1
			if inv.chime == 1 and e.phase == "rest":
				game._send_quest("complete", "echo")
				step = "done"
		"done":
			if state.quest("echo").status == "complete":
				if not guarded or guards < 1 or state.xp.harmony != 55 or state.xp.crafting != 40 or state.xp.fishing != 25 or state.xp.foraging != 25:
					_fail("unexpected XP or no guard")
					return false
				print("PASS three quests, workshop, equipment, cooking, reed guard and skill XP")
				if extended:
					step = "next"
				else:
					quit(0)
		"next":
			if job == jobs.size():
				for skill: String in ["woodcutting", "mining", "crafting", "harmony", "fishing",
					"foraging", "cooking", "gardening", "weaving", "carpentry", "smithing",
					"engraving", "boatbuilding", "navigation", "restoration"]:
					if int(state.xp.get(skill, 0)) < 1:
						_fail("missing XP for " + skill)
						return false
				if state.project.is_empty():
					_fail("missing shared project")
					return false
				_click(shop.project_button)
				step = "deliver"
				return false
			var id: String = jobs[job][0]
			if id == "herbs":
				if state.activities[id].ready:
					game._request_activity(game.activity_views[id])
					step = "output"
			elif game.node_views.has(id):
				if state.nodes[id].ready:
					game._request_gather(game.node_views[id])
					step = "output"
			else:
				shop.scroll.ensure_control_visible(shop.choices[id])
				step = "recipe"
		"recipe":
			_click(shop.choices[jobs[job][0]])
			step = "output"
		"output":
			var item: String = jobs[job].back()
			if inv.get(item, 0) > 0:
				job += 1
				step = "next"
		"deliver":
			shop.scroll.ensure_control_visible(shop.parts[deliveries[part]])
			step = "part"
		"part":
			_click(shop.parts[deliveries[part]])
			step = "credit"
		"credit":
			var id: String = deliveries[part]
			if state.project.parts[id].owner == state.you:
				if inv[id] != 0 or not shop.parts[id].disabled:
					_fail("expected a single debit and a disabled contribution")
					return false
				part += 1
				step = "deliver" if part < deliveries.size() else "bell"
		"bell":
			if state.project.complete:
				_capture("-ferry")
				step = "finish"
		"finish":
			print("PASS all 15 skills and four permanent ferry contributions")
			quit(0)
	return false
