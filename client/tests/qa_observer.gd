extends SceneTree
## Two independent main scenes, cameras and sockets on one headless engine.
## Requires confirmed contacts (DEV-039 + combat scene hookup). Use only a new
## village on a disposable loopback port. Example after importing the client:
## godot --headless --audio-driver Dummy --path client --script res://tests/qa_observer.gd -- --url=ws://127.0.0.1:18797/ws
## Append --defeat after the URL for the live disconnect and loss case.

const FIGHTER := "Fern"
const WATCHER := "Oak"
const TARGET := "glimmer"

var scenes := {}
var contacts := {FIGHTER: [], WATCHER: []}
var cues := {FIGHTER: [], WATCHER: []}
var reports := {FIGHTER: [], WATCHER: []}
var shown := {FIGHTER: [], WATCHER: []}
var active := {FIGHTER: [], WATCHER: []}
var popups := {FIGHTER: [], WATCHER: []}
var gains := {FIGHTER: [], WATCHER: []}
var failed := false
var observer_xp := {}
var observer_bag := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition and not failed:
		printerr("FAIL ", message)
		failed = true


func _until(predicate: Callable, why: String) -> bool:
	var end := Time.get_ticks_msec() + 12000
	while not failed and not predicate.call():
		if Time.get_ticks_msec() > end:
			_check(false, why)
			break
		await process_frame
	return not failed


func _connect_player(who: String, url: String) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1600, 900)
	viewport.own_world_3d = true
	root.add_child(viewport)
	var scene = load("res://scenes/main.tscn").instantiate()
	scenes[who] = scene
	scene.config = ClientConfig.from_args(["--name=" + who, "--url=" + url])
	viewport.add_child(scene)
	scene.net.server_error.connect(func(code, reason): _check(false, "%s %s %s" % [who, code, reason]))
	scene.combat.impact.connect(func(info): reports[who].append(info.duplicate()))
	scene.combat.impact_cue.connect(func(kind, amount, local): cues[who].append([kind, amount, local]))
	# Main has already consumed the snapshot by the time this handler runs.
	scene.net.state_received.connect(_snapshot.bind(who))
	# Observe creation, including brief labels gone by the next snapshot.
	scene.world.child_entered_tree.connect(func(node):
		if node is Label3D and (" XP" in node.text or "Glimmer dust" in node.text or "Moon glass" in node.text):
			popups[who].append(node.text)
	)
	scene.hud._log.child_entered_tree.connect(func(node):
		if node is Label and (" xp (" in node.text or "Glimmer dust" in node.text or "Moon glass" in node.text):
			gains[who].append(node.text)
	)


func _snapshot(state: Dictionary, who: String) -> void:
	if failed:
		return
	var scene = scenes[who]
	_check(state.you == who, "identity changed")
	if who == WATCHER:
		if observer_xp.is_empty():
			observer_xp = state.xp.duplicate()
			observer_bag = state.inventory.duplicate()
		_check(state.inventory == observer_bag and state.xp == observer_xp, "observer progress changed")
		_check(not scene.combat.visible, "observer got fighter controls")
		for p: Dictionary in state.players:
			_check(not p.has("xp") and not p.has("inventory"), "private player fields")
	for hit: Dictionary in state.get("impacts", []):
		var i: int = contacts[who].size()
		_check(hit.tick == state.tick and hit.player == FIGHTER and hit.monster_id == TARGET, "wrong contact")
		for field in ["xp", "loot", "reward", "inventory", "drops"]:
			_check(not hit.has(field), "private field in public hit " + field)
		_check(not contacts[who].has(hit), "contact replayed")
		contacts[who].append(hit.duplicate())
		if i >= reports[who].size() or i >= cues[who].size():
			_check(false, "lost contact on " + who)
			return
		var defended: bool = hit.kind in ["ward", "hurt"]
		var info: Dictionary = reports[who][i]
		_check(info.mine == (who == FIGHTER), "wrong owner")
		_check(info.target == ("player" if defended else "creature"), "wrong target")
		for key in hit:
			_check(info.get(key) == hit[key], "impact changed " + str(key))
		_check(cues[who][i] == [hit.kind, hit.amount, defended and who == FIGHTER], "cue mismatch on " + who)
		var matches := 0
		for mark: Dictionary in scene.splats._live:
			if mark.info.tick != hit.tick or mark.info.index != hit.index:
				continue
			matches += 1
			if info.has("contact"):
				var striking: bool = scene.state.players[FIGHTER].get("technique", "") == hit.kind
				var delay := 0.0
				if striking and not defended:
					delay = float(load("res://scripts/world/combat_motion.gd").CONTACT[hit.kind])
				if i > 0 and reports[who][i - 1].tick == hit.tick:
					delay = maxf(delay, reports[who][i - 1].contact)
				_check(is_equal_approx(-mark.age, delay), "wrong splash delay on " + who)
			_check(mark.key == ("player:Fern" if defended else "creature:glimmer"), "splash on wrong body")
			var point: Variant = scene.splats.anchor_point(mark) if scene.splats.has_method("layout") else scene.splats.screen_point(mark)
			_check(point is Vector2 and scene.get_viewport().get_visible_rect().has_point(point), "splash off screen")
			var label := str(hit.absorbed if hit.kind == "ward" else hit.amount)
			if hit.final:
				label += "  Down" if hit.kind == "hurt" else "  Felled"
			_check(scene.splats.get_script().label(mark.info) == label, "wrong splash number")
		_check(matches == 1, "%s has %d splashes for %s" % [who, matches, hit.kind])
	_check(cues[who].size() == contacts[who].size() and reports[who].size() == contacts[who].size(), "extra feedback")


# A queued mark with negative age has no draw call yet. Sample after
# scene processing and count each uninterrupted appearance only once.
func _sample() -> void:
	if failed:
		return
	for who: String in scenes:
		var scene = scenes[who]
		var now := []
		for mark: Dictionary in scene.splats._live:
			if mark.age < 0.0:
				continue
			var key := Vector2i(mark.info.tick, mark.info.index)
			_check(not now.has(key), "two concurrent splashes on " + who)
			now.append(key)
			if active[who].has(key):
				continue
			var i: int = shown[who].size()
			if i >= contacts[who].size():
				_check(false, "unconfirmed or replayed splash on " + who)
				return
			var hit: Dictionary = contacts[who][i]
			_check(key == Vector2i(hit.tick, hit.index), "out of order splash on " + who)
			shown[who].append(key)
			if scene.splats.has_method("layout"):
				var rows: Array = scene.splats.layout().filter(func(row): return row.s == mark)
				_check(rows.size() == 1 and scene.get_viewport().get_visible_rect().encloses(rows[0].rect), "missing visible splash on " + who)
		active[who] = now


func _journal(watcher) -> void:
	var before: int = cues[watcher.state.you].size()
	for open in [true, false]:
		for down in [true, false]:
			var key := InputEventKey.new()
			key.keycode = KEY_J
			key.pressed = down
			watcher.get_viewport().push_input(key, true)
		await process_frame
		_check(watcher.hud.journal.visible == open, "journal focus")
	_check(cues[watcher.state.you].size() == before, "journal replayed a cue")


func _rejoin(scene, who: String, count: int, phase := "rest") -> void:
	# Close only the test socket, then allow NetClient's regular retry.
	var xp: Dictionary = scene.state.xp.duplicate()
	var bag: Dictionary = scene.state.inventory.duplicate()
	scene.net._ws.close(1001, "fixture reconnect")
	if not await _until(func(): return not scene.state.has_state, "disconnect"):
		return
	_check(scene.splats.live_count() == 0, "old splash survived reconnect")
	if not await _until(func(): return scene.state.has_state and scene.state.players.size() == 2, "rejoin"):
		return
	await _journal(scene)
	var resumed: int = scene.state.tick
	if not await _until(func(): return scene.state.tick >= resumed + 3, "post-reconnect state"):
		return
	_check(scene.splats.live_count() == 0 and cues[who].size() == count, "replayed hit on rejoin")
	_check(scene.state.monsters.glimmer.phase == phase, "rejoin changed encounter phase")
	_check(scene.state.xp == xp and scene.state.inventory == bag, "rejoin altered " + who + " progress")


# Lose deliberately. A retry during the live fight must resume the next
# pulse, without replaying the previous one or erasing the fighter's duel.
func _defeat(fern, oak) -> void:
	var initial_bag: Dictionary = fern.state.inventory.duplicate()
	var initial_xp: Dictionary = fern.state.xp.duplicate()
	fern.combat.choose("quick")
	if not await _until(func(): return shown[WATCHER].size() >= 2, "missing first pulse"):
		return
	var dropped: int = oak.state.tick
	oak.net._ws.close(1001, "spectator retry during duel")
	if not await _until(func(): return not oak.state.has_state, "spectator disconnect"):
		return
	_check(oak.splats.live_count() == 0, "first pulse survived disconnect")
	if not await _until(func(): return oak.state.has_state and oak.state.players.size() == 2, "spectator retry"):
		return
	var resumed: int = oak.state.tick
	_check(oak.state.monsters.glimmer.phase == "duel" and oak.state.monsters.glimmer.player_hp == 9, "did not resume between pulses")
	_check(cues[WATCHER].size() == 2 and oak.splats.live_count() == 0, "replayed first pulse")
	await _journal(oak)
	if not await _until(func(): return shown[WATCHER].size() >= 5 and shown[FIGHTER].size() >= 5, "missing knockdown"):
		return
	_check(contacts[FIGHTER] == contacts[WATCHER], "contact stream changed across spectator retry")
	for i in 5:
		var hit: Dictionary = contacts[WATCHER][i]
		_check(hit.kind == ("quick" if i == 0 else "hurt") and hit.amount == (2 if i == 0 else 3), "unexpected knockdown sequence")
		_check(hit.final == (i == 4) and hit.x == 4 and hit.y == 12, "knockdown moved to spawn")
		if i >= 2:
			_check(hit.tick == contacts[WATCHER][i - 1].tick + 10, "pulse cadence changed")
	for scene in [fern, oak]:
		_check(scene.state.monsters.glimmer.phase == "ready", "defeat consumed the encounter")
		_check(scene.characters.Fern.tile == Grid.SPAWN, "defeated player did not return to spawn")
	# The snapshot has already moved Fern to spawn. Check the actual
	# spectator projection after the visual actor catches up as well.
	if not await _until(func(): return oak.characters.Fern.global_position.distance_to(Grid.tile_to_world(Grid.SPAWN)) < 0.1, "visual respawn"):
		return
	var down: Dictionary = reports[WATCHER][4]
	var expected := Grid.tile_to_world(Vector2i(4, 12)) + Vector3.UP * 2.0
	var point: Variant = oak.splats.anchor.call(down)
	_check(point is Vector3 and point.distance_to(expected) < 0.01, "Down followed the respawn")
	_check(not fern.combat.visible, "controls survived defeat")
	await _rejoin(fern, FIGHTER, 5, "ready")
	_check(fern.characters.Fern.tile == Grid.SPAWN and fern.state.inventory == initial_bag and fern.state.xp == initial_xp, "defeat changed private progress")
	for who in [FIGHTER, WATCHER]:
		_check(popups[who].is_empty() and gains[who].is_empty(), "defeat granted rewards")
		_check(cues[who].size() == 5 and shown[who].size() == 5, "extra knockdown feedback")
	print("Live retry ticks ", dropped, " to ", resumed, " | Quick and four pulses, Down at (4,12), spawn ", Grid.SPAWN)


func _fight(fern, oak) -> void:
	if not await _until(func(): return fern.state.players.size() == 2 and oak.state.players.size() == 2, "join"):
		return
	for scene in [fern, oak]:
		_check(scene.state.inventory.get("dust", -1) == 0 and scene.state.xp.strength == 0, "fresh village required")
	_check(fern.net.send_move(Vector2i(4, 12)) and oak.net.send_move(Vector2i(5, 12)), "walk")
	if not await _until(func(): return fern.characters.Fern.tile == Vector2i(4, 12) and oak.characters.Oak.tile == Vector2i(5, 12), "approach"):
		return
	await create_timer(0.6).timeout
	_check(fern.net.send_intent("engage", TARGET), "engage")
	if not await _until(func(): return fern.combat.visible, "duel"):
		return
	if "--defeat" in OS.get_cmdline_user_args():
		await _defeat(fern, oak)
		return
	# Take the first pulse, block the second, then leave 1 HP for the last Power.
	for move in ["power", "ward", "spark", "power", "power"]:
		if move == "ward":
			if not await _until(func(): return fern.state.monsters.glimmer.player_hp == 9, "incoming hit"):
				return
			if not await _until(func(): return contacts[WATCHER].size() >= 2, "observer missed pulse"):
				return
			await _journal(oak)
		if not await _until(func(): return not fern.combat.buttons[move].disabled, "unavailable " + move):
			return
		var prior: int = contacts[FIGHTER].size()
		fern.combat.choose(move)
		if not await _until(func(): return contacts[FIGHTER].slice(prior).any(func(hit): return hit.kind == move), "missing " + move):
			return
	if not await _until(func(): return oak.state.monsters.glimmer.phase == "rest", "observer never saw victory"):
		return
	var expected := [["power", 4], ["hurt", 3], ["ward", 0], ["spark", 3], ["power", 4], ["hurt", 3], ["power", 1]]
	_check(contacts[FIGHTER] == contacts[WATCHER], "fighter and spectator disagree")
	var actual := []
	for hit in contacts[WATCHER]:
		actual.append([hit.kind, hit.amount])
		_check(hit.final == (actual.size() == expected.size()), "wrong finisher")
		_check(hit.absorbed == (3 if hit.kind == "ward" else 0), "wrong absorption")
	_check(actual == expected, "unexpected sequence " + str(actual))
	_check(fern.state.inventory.dust == 1 and fern.state.xp.strength == 10 and fern.state.xp.magic == 10 and fern.state.xp.defence == 10, "fighter progress")
	_check(observer_bag.dust == 0 and observer_xp.strength == 0 and observer_xp.defence == 0 and observer_xp.magic == 0, "spectator progress")
	if failed:
		return
	if not await _until(func(): return shown[FIGHTER].size() == expected.size() and shown[WATCHER].size() == expected.size(), "some splashes never appeared"):
		return
	var rewards: Array = popups[FIGHTER].duplicate()
	var log_lines: Array = gains[FIGHTER].duplicate()
	_check(rewards.size() == 1 and "+1 Glimmer dust" in rewards[0] and "+30 XP" in rewards[0], "missing fighter popup " + str(rewards))
	_check(log_lines.size() == 3, "expected one gain per rewarded skill " + str(log_lines))
	await _journal(oak)
	await _rejoin(oak, WATCHER, expected.size())
	await _rejoin(fern, FIGHTER, expected.size())
	_check(contacts[FIGHTER] == contacts[WATCHER], "observer replayed contacts")
	_check(popups[WATCHER].is_empty() and gains[WATCHER].is_empty(), "spectator saw private rewards")
	_check(rewards == popups[FIGHTER] and log_lines == gains[FIGHTER], "replayed private rewards")
	print("Fighter popup ", rewards, " XP log rows ", log_lines.size(), " spectator rows ", gains[WATCHER].size())
	print("Observer ", actual, " | shown ", shown[WATCHER].size(), " | post-rejoin cues ", cues[WATCHER].size())


func _run() -> void:
	var config := ClientConfig.from_args(OS.get_cmdline_user_args())
	var url := config.url
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" or not url.begins_with("ws://127.0.0.1:") or url == ClientConfig.DEFAULT_URL:
		printerr("Use headless Dummy audio and a disposable loopback server")
		quit(1)
		return
	if not ResourceLoader.exists("res://scripts/combat/hit_splats.gd"):
		print("SKIP requires the confirmed combat client")
		quit(0)
		return
	create_timer(60.0).timeout.connect(func():
		printerr("FAIL observer timeout")
		quit(1)
	)
	_connect_player(FIGHTER, url)
	_connect_player(WATCHER, url)
	process_frame.connect(_sample)
	await _fight(scenes[FIGHTER], scenes[WATCHER])
	process_frame.disconnect(_sample)
	for scene in scenes.values():
		scene.net.shutdown()
		scene.sfx.stop_all()
		scene.get_viewport().queue_free()
	await create_timer(0.2).timeout
	if not failed:
		print("PASS two clients, ordered combat, journal, spectator privacy and reconnect")
	quit(1 if failed else 0)
