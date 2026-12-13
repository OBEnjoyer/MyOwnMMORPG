extends SceneTree
## Deterministic combat presentation checks, no server or window needed.
##   godot --headless --path client --script res://tests/combat_check.gd
## Covers DEV-039 impact parsing, once-only presentation per connection,
## tick and index, the impact_cue contract, direct duel controls, ability
## icon states and hit splash stacking.

const Encounter := preload("res://scripts/ui/encounter.gd")
const HitSplats := preload("res://scripts/combat/hit_splats.gd")
const AbilityIcon := preload("res://scripts/combat/ability_icon.gd")
const MovePlan := preload("res://scripts/combat/move_plan.gd")

const MOTH := '{"id":"glimmer","name":"Glimmer moth","x":3,"y":12,"max_hp":12,"player_max_hp":12,"pulse_steps":10,"guard_steps":4,"damage":3,"common":"dust","rare":"moon_glass","rare_one_in":100000,"xp":10,"locked":false,"charged":false,"guard_ready":false,"phase":"%s","opponent":"%s","hp":%d,"player_hp":%d,"pulse_in":%d,"guarding":%s,"recovery":%d,"rest_ms":0}'
const STATE := '{"type":"state","v":1,"tick":%d,"you":"%s","players":[{"name":"Fern","x":3,"y":11,"action":"duel","monster_id":"glimmer","technique":"%s"},{"name":"Wren","x":5,"y":12,"action":"idle"}],"nodes":[],"inventory":{},"xp":{},"monsters":[%s]%s}'
const HIT := '{"tick":%d,"monster_id":"glimmer","player":"%s","kind":"%s","amount":%d,"absorbed":%d,"healed":%d,"final":%s,"x":3,"y":11}'

var failures := 0
var checks := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", what)


## Any engine or script error while drawing or running counts as a failure.
class Errors:
	extends Logger
	var count := 0
	func _log_error(_f: String, _file: String, _line: int, code: String, rationale: String, _n: bool, error_type: int, _bt: Array[ScriptBacktrace]) -> void:
		if error_type != Logger.ERROR_TYPE_WARNING:
			count += 1
			printerr("ENGINE ERROR ", rationale if rationale != "" else code)
	func _log_message(_m: String, _e: bool) -> void:
		pass


var errors := Errors.new()


func _initialize() -> void:
	OS.add_logger(errors)
	_run.call_deferred()


func _run() -> void:
	test_parse()
	test_motion_frames_carry_no_impacts()
	test_world_state()
	test_cues_once_in_order()
	test_no_inference_without_impacts()
	test_observer_and_reconnect()
	await test_direct_controls()
	test_reconnect_gate()
	test_icons()
	await test_keycaps()
	test_splats()
	await test_drawing()
	await test_splash_lanes()
	test_tell_state()
	await test_tell_drawing()
	test_contact_timing_and_feedback()
	await test_bonus_marks()
	await test_label_avoidance()
	await test_tiny_window()
	test_racehob_guide()
	check(errors.count == 0, "no engine errors (%d)" % errors.count)
	OS.remove_logger(errors)
	print("%d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _moth(hp: int, player_hp: int, pulse_in: int, recovery := 0, guarding := false, opponent := "Fern", phase := "duel") -> String:
	return MOTH % [phase, opponent, hp, player_hp, pulse_in, "true" if guarding else "false", recovery]


func _hit(tick: int, kind: String, amount: int, absorbed := 0, healed := 0, final := false, player := "Fern") -> String:
	return HIT % [tick, player, kind, amount, absorbed, healed, "true" if final else "false"]


func _state(tick: int, monster: String, hits: Array = [], you := "Fern", technique := "") -> Dictionary:
	var extra := ',"impacts":[%s]' % ",".join(hits) if not hits.is_empty() else ""
	var r := Protocol.parse(STATE % [tick, you, technique, monster, extra])
	check(r.ok, "state %d parses" % tick)
	return r.get("state", {})


func test_parse() -> void:
	var s := _state(10, _moth(8, 12, 5), [_hit(10, "power", 4), _hit(10, "hurt", 2, 1)])
	check(s.impacts.size() == 2, "two contacts kept")
	check(s.impacts[0].kind == "power" and s.impacts[0].amount == 4 and s.impacts[0].index == 0, "first contact and its index")
	check(s.impacts[1].kind == "hurt" and s.impacts[1].absorbed == 1 and s.impacts[1].index == 1, "second contact keeps order")
	check(not _state(11, _moth(8, 12, 5)).has("impacts"), "absent list means none")
	var bad := [
		_hit(99, "quick", 2),                       # another tick
		_hit(12, "ward", 3, 3),                     # a ward never takes health
		_hit(12, "ward", 0, 3, 0, true),            # nor ends a fight
		_hit(12, "kick", 2),                        # unknown kind
		_hit(12, "quick", -1),                      # negative amount
		_hit(12, "quick", 2, 0, 2),                 # only a ward heals
		'{"tick":12,"monster_id":"glimmer","player":"Fern","kind":"quick","amount":2}',   # missing keys
		'"quick"',
		_hit(12, "quick", 2).replace('"glimmer"', '"dragon"'),
		_hit(12, "spark", 3),                       # the one valid entry, at index 9
	]
	var mixed := _state(12, _moth(8, 12, 5), bad)
	check(mixed.impacts.size() == 1 and mixed.impacts[0].kind == "spark" and mixed.impacts[0].index == 9, "malformed contacts are dropped without shifting indices")


func test_motion_frames_carry_no_impacts() -> void:
	var base: Dictionary = JSON.parse_string(STATE % [20, "Fern", "", _moth(8, 12, 5), ',"impacts":[%s]' % _hit(20, "quick", 2)])
	var frame := {"type": "motion", "v": 1, "you": "Fern", "base": 20, "tick": 21, "players": base.players, "world": {}}
	var rebuilt := Protocol.rebuild_motion(base, frame)
	check(not rebuilt.is_empty() and not rebuilt.has("impacts"), "a motion frame never repeats the baseline's contacts")


func test_world_state() -> void:
	var ws := WorldState.new()
	ws.apply(_state(30, _moth(10, 12, 5), [_hit(30, "quick", 2)]))
	check(ws.impacts.size() == 1, "contacts stored for their tick")
	ws.apply(_state(30, _moth(10, 12, 5), [_hit(30, "quick", 2)]))
	check(ws.tick == 30 and ws.impacts.size() == 1, "a duplicate tick is ignored")
	ws.apply(_state(31, _moth(10, 12, 4)))
	check(ws.impacts.is_empty(), "omission clears")
	ws.apply(_state(32, _moth(8, 12, 3), [_hit(32, "quick", 2)]))
	ws.reset()
	check(ws.impacts.is_empty(), "reset clears")


class Sink:
	var cues: Array = []
	var infos: Array = []
	func cue(kind: String, amount: int, local: bool) -> void:
		cues.append([kind, amount, local])
	func info(i: Dictionary) -> void:
		infos.append(i)


func _panel() -> Array:
	var panel: Control = Encounter.new()
	root.add_child(panel)
	var sink := Sink.new()
	panel.impact_cue.connect(sink.cue)
	panel.impact.connect(sink.info)
	return [panel, sink]


func test_cues_once_in_order() -> void:
	var made := _panel()
	var panel: Control = made[0]
	var sink: Sink = made[1]
	var ws := WorldState.new()
	ws.apply(_state(40, _moth(12, 12, 2)))
	panel.refresh(ws)
	ws.apply(_state(41, _moth(8, 10, 10), [_hit(41, "power", 4), _hit(41, "hurt", 2, 1)], "Fern", "power"))
	panel.refresh(ws)
	panel.refresh(ws)   # the same snapshot shown again
	panel.toggle(ws)
	check(sink.cues == [["power", 4, false], ["hurt", 2, true]], "strike before pulse, once each (%s)" % [sink.cues])
	ws.apply(_state(41, _moth(8, 10, 10), [_hit(41, "power", 4)]))   # stale frame
	panel.refresh(ws)
	check(sink.cues.size() == 2, "a stale frame shows nothing again")
	ws.apply(_state(45, _moth(8, 12, 10, 1), [_hit(45, "ward", 0, 3, 2)]))
	panel.refresh(ws)
	check(sink.cues[-1] == ["ward", 0, true], "a ward cue carries 0 and is local")
	check(sink.infos[-1].absorbed == 3 and sink.infos[-1].healed == 2 and sink.infos[-1].target == "player", "the ward keeps absorbed and healed")
	ws.apply(_state(50, _moth(0, 12, 6, 0, false, "", "rest"), [_hit(50, "quick", 3, 0, 0, true)]))
	panel.refresh(ws)
	check(sink.cues[-1] == ["quick", 3, false] and sink.infos[-1].final, "overkill shows only the HP actually lost, marked final")
	panel.free()


func test_no_inference_without_impacts() -> void:
	var made := _panel()
	var panel: Control = made[0]
	var sink: Sink = made[1]
	var ws := WorldState.new()
	ws.apply(_state(60, _moth(12, 12, 1)))
	panel.refresh(ws)
	ws.apply(_state(61, _moth(6, 9, 10), [], "Fern", "power"))   # an older server: health moved, no list
	panel.refresh(ws)
	ws.apply(_state(62, _moth(0, 9, 9, 0, false, "", "rest")))
	panel.refresh(ws)
	check(sink.cues.is_empty() and sink.infos.is_empty(), "health changes alone never make a splash or a cue")
	panel.free()


func test_observer_and_reconnect() -> void:
	var made := _panel()
	var panel: Control = made[0]
	var sink: Sink = made[1]
	var ws := WorldState.new()
	ws.apply(_state(70, _moth(12, 12, 5), [_hit(70, "spark", 3), _hit(70, "hurt", 3)], "Wren"))
	panel.refresh(ws)
	check(sink.cues == [["spark", 3, false], ["hurt", 3, false]], "an observer hears both, never as the local target")
	check(not sink.infos[0].mine and sink.infos[1].player == "Fern", "observer contacts are marked as someone else's")
	check(not panel.visible, "an observer gets no duel strip")
	# Disconnect, then a new connection replays the same tick number.
	ws.reset()
	panel.refresh(ws)
	ws.apply(_state(70, _moth(12, 12, 5), [_hit(70, "spark", 3)], "Wren"))
	panel.refresh(ws)
	check(sink.cues.size() == 3, "a new connection starts its own sequence")
	panel.free()


func test_direct_controls() -> void:
	var made := _panel()
	var panel: Control = made[0]
	var sent: Array = []
	panel.order.connect(func(kind: String, id: String) -> void: sent.append([kind, id]))
	var ws := WorldState.new()
	ws.apply(_state(80, _moth(12, 12, 8, 0, false, "Wren")))
	panel.refresh(ws)
	check(not panel.strike(false, false) and not panel.ward(), "no duel: clicks and Space fall through")
	ws.apply(_state(81, _moth(12, 12, 8)))
	panel.refresh(ws)
	check(panel.engaged() == "glimmer", "the duel is engaged")
	check(panel.strike(false, false) and sent == [["technique", "quick"]], "click on the creature: Quick")
	check(panel.strike(true, false) and sent.size() == 1, "one move per tick")
	ws.apply(_state(82, _moth(12, 12, 7)))
	panel.refresh(ws)
	panel.strike(true, false)
	ws.apply(_state(83, _moth(12, 12, 6)))
	panel.refresh(ws)
	panel.strike(false, true)
	check(sent == [["technique", "quick"], ["technique", "power"], ["technique", "spark"]], "Shift: Power, Ctrl: Spark (%s)" % [sent])
	ws.apply(_state(84, _moth(12, 12, 6)))
	panel.refresh(ws)
	panel.ward()
	check(sent.size() == 3, "Space before the tell sends nothing")
	ws.apply(_state(85, _moth(12, 12, 4)))
	panel.refresh(ws)
	check(panel.ward() and sent[-1] == ["technique", "ward"], "Space during the tell: Ward")
	ws.apply(_state(86, _moth(12, 12, 3, 2)))
	panel.refresh(ws)
	panel.strike(false, false)
	check(sent.size() == 4, "recovery blocks every move")
	await process_frame
	panel.free()


func test_icons() -> void:
	var made := _panel()
	var panel: Control = made[0]
	var ws := WorldState.new()
	ws.apply(_state(90, _moth(12, 12, 6)))
	panel.refresh(ws)
	var b: Dictionary = panel.buttons
	check(b.power.risky and not b.quick.risky, "Power at 6 steps would miss the Ward; Quick would not")
	check(b.ward.disabled and not b.ward.tell, "Ward waits for the tell")
	ws.apply(_state(91, _moth(12, 12, 4)))
	panel.refresh(ws)
	check(b.ward.tell and not b.ward.disabled and b.spark.risky, "the tell opens Ward and flags Spark")
	ws.apply(_state(92, _moth(10, 12, 3, 2, true), [], "Fern", "quick"))
	panel.refresh(ws)
	check(b.quick.disabled and b.quick.cooldown > 0.9 and not b.power.risky, "recovering: swept and nothing risky once warded")
	check(is_equal_approx(MovePlan.sweep({"recovery": 2}, "quick", 0.125), 0.75), "the sweep eases between ticks")
	check(MovePlan.sweep({"recovery": 1}, "quick", 2.0) > 0.0, "but stays shaded until the server frees it")
	var chain := _moth(12, 12, 8).replace('"phase"', '"ward_chain":3,"phase"')
	ws.apply(_state(93, chain))
	panel.refresh(ws)
	check(b.quick.bonus == "+6" and b.quick.tooltip_text.contains("+6") and b.quick.tooltip_text.contains("click the creature"), "a full chain marks Quick, hover help names the pointer")
	for id: String in Encounter.MOVES:
		check(b[id].text == "" and b[id].custom_minimum_size.x <= 80.0, "%s is a compact icon, not a text button" % id)
	panel.free()


func test_splats() -> void:
	var layer: Control = HitSplats.new()
	root.add_child(layer)
	var base := {"tick": 100, "index": 0, "monster_id": "glimmer", "player": "Fern", "kind": "quick", "amount": 2, "absorbed": 0, "healed": 0, "final": false, "mine": true}
	layer.add_impact(base)
	layer.add_impact(base.duplicate())
	check(layer.live_count() == 1, "one contact, one splash")
	for i: int in 6:
		var next := base.duplicate()
		next.index = i + 1
		layer.add_impact(next)
	check(layer.live_count("creature:glimmer") == HitSplats.MAX_PER_TARGET, "rapid hits stay capped per target")
	var ward := base.duplicate()
	ward.merge({"index": 20, "kind": "ward", "amount": 0, "absorbed": 3, "healed": 2}, true)
	layer.add_impact(ward)
	check(layer.live_count("player:Fern") == 1, "a ward lands on the villager, not the creature")
	check(HitSplats.label(ward) == "3", "the ward shows the blocked pulse")
	check(HitSplats.label({"kind": "power", "amount": 5, "final": true}) == "5  Felled", "a finishing blow shows its real amount")
	check(HitSplats.label({"kind": "hurt", "amount": 1, "final": true}) == "1  Down", "a defeat is marked")
	layer.clear()
	layer.add_impact(base)
	check(layer.live_count() == 1, "after a disconnect the same index can show on the new connection")
	layer.free()


## Draws every icon state and every splash kind for a few frames, so a
## shape that cannot triangulate shows up as an engine error.
func test_drawing() -> void:
	var box := HBoxContainer.new()
	root.add_child(box)
	for id: String in Encounter.MOVES:
		for share: float in [0.0, 0.004, 0.25, 0.5, 0.75, 0.999, 1.0]:
			var icon: Button = AbilityIcon.new(id, "1", "")
			icon.cooldown = share
			icon.risky = share == 0.0
			icon.tell = id == "ward"
			icon.disabled = share > 0.6
			icon.set_bonus("+6" if share == 0.5 else "")
			box.add_child(icon)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	var layer: Control = HitSplats.new()
	root.add_child(layer)
	layer.camera = cam
	layer.anchor = func(_i: Dictionary) -> Variant: return Vector3(0, 0, -4)
	var n := 0
	for kind: String in ["quick", "power", "spark", "hurt", "ward"]:
		for final: bool in [false, true]:
			if kind == "ward" and final:
				continue
			layer.add_impact({"tick": 200, "index": n, "monster_id": "glimmer", "player": "Fern", "kind": kind, "amount": 0 if kind == "ward" else 4,
				"absorbed": 2, "healed": 2 if kind == "ward" else 0, "final": final, "mine": n % 2 == 0})
			n += 1
	check(layer.anchor_point(layer._live[0]) != null, "a splash finds its anchor on screen")
	layer.anchor = func(_i: Dictionary) -> Variant: return null
	check(layer.anchor_point(layer._live[0]) != null, "a finishing splash stays where its target was")
	for frame: int in 20:
		await process_frame
	box.free()
	layer.free()
	cam.free()


## QA repro 2: a move sent on tick 56, then a reconnect to a restarted server
## that reaches tick 56 again. The first new move must go out at once, once.
func test_reconnect_gate() -> void:
	for how: String in ["first_state", "disconnect", "regression"]:
		var made := _panel()
		var panel: Control = made[0]
		var sent: Array = []
		panel.order.connect(func(kind: String, id: String) -> void: sent.append(id))
		var ws := WorldState.new()
		ws.apply(_state(56, _moth(12, 12, 8)))
		panel.refresh(ws)
		panel.strike(true, false)
		ws.reset()
		match how:
			"first_state":
				panel.reset_impacts()   # main does this on every first_state
			"disconnect":
				panel.refresh(ws)       # main refreshes once the state is gone
		for tick: int in [54, 55]:
			ws.apply(_state(tick, _moth(12, 12, 8, 0, false, "", "ready")))
			panel.refresh(ws)
		ws.apply(_state(56, _moth(12, 12, 8)))
		panel.refresh(ws)
		panel.strike(false, false)
		panel.strike(false, false)
		check(sent == ["power", "quick"], "after %s at a reused tick: one immediate Quick (%s)" % [how, sent])
		panel.free()


## QA repro 3: keycap digits stay at least 14 px on screen and the tile at
## least 46 px, at the four QA window sizes, without leaving the tile.
func test_keycaps() -> void:
	var before := root.size
	for res: Vector2i in [Vector2i(1024, 576), Vector2i(1024, 600), Vector2i(1280, 720), Vector2i(3440, 1440)]:
		root.size = res
		var icon: Button = AbilityIcon.new("quick", "1", "")
		root.add_child(icon)
		for frame: int in 3:
			await process_frame
		var k: float = icon.screen_scale()
		check(icon.key_font_size() * k >= 14.0 - 0.01, "keycap digit %.1f px on screen at %s" % [icon.key_font_size() * k, res])
		check(icon.size.y * k >= 46.0 - 0.5, "tile %.1f px on screen at %s" % [icon.size.y * k, res])
		check(Rect2(Vector2.ZERO, icon.size).encloses(icon.key_badge()), "keycap inside its tile at %s" % res)
		icon.free()
	root.size = before


## QA repro 1: Power on the creature and a hurt on the villager in the same
## tick, with both targets projecting to (almost) one point. At the four QA
## sizes and through the whole life of the pair, measured bounds never
## intersect and each splash keeps its own target, with a leader once moved.
func test_splash_lanes() -> void:
	var before := root.size
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	var points := {"creature:glimmer": Vector3(0, 1.1, -6), "player:Fern": Vector3(0.0005, 1.1, -6)}
	for res: Vector2i in [Vector2i(1024, 576), Vector2i(1024, 600), Vector2i(1280, 720), Vector2i(3440, 1440)]:
		root.size = res
		var layer: Control = HitSplats.new()
		root.add_child(layer)
		layer.camera = cam
		layer.anchor = func(i: Dictionary) -> Variant: return points[HitSplats.target_key(i)]
		await process_frame
		var hit := {"tick": 300, "monster_id": "glimmer", "player": "Fern", "absorbed": 0, "healed": 0, "final": false, "mine": true}
		layer.add_impact(hit.merged({"index": 0, "kind": "power", "amount": 4}))
		layer.add_impact(hit.merged({"index": 1, "kind": "hurt", "amount": 3, "absorbed": 1}))
		for age: float in [0.0, 0.04, 0.3, 0.55, 0.7]:
			for s: Dictionary in layer._live:
				s.age = age
			var rows: Array = layer.layout()
			check(rows.size() == 2, "both splashes laid out at %s" % res)
			if rows.size() != 2:
				continue
			check(not rows[0].rect.intersects(rows[1].rect), "bounds apart at %s age %.2f (%s / %s)" % [res, age, rows[0].rect, rows[1].rect])
			for row: Dictionary in rows:
				var own: Vector2 = cam.unproject_position(points[row.s.key])
				check(row.anchor.distance_to(own) < 0.01, "%s points at its own target at %s" % [row.s.key, res])
			var moved := rows.filter(func(r: Dictionary) -> bool: return r.s.shift.length() > 6.0)
			check(moved.size() >= 1, "the later splash took its own lane at %s" % res)
			check(rows[0].s.key == "creature:glimmer" and rows[1].s.info.kind == "hurt", "server order kept at %s" % res)
		# A lone splash stays on its target.
		layer.clear()
		layer.add_impact(hit.merged({"tick": 301, "index": 0, "kind": "quick", "amount": 2}))
		var lone: Array = layer.layout()
		check(lone.size() == 1 and lone[0].s.shift == Vector2.ZERO, "a lone splash is not displaced at %s" % res)
		var k: float = layer.screen_scale()
		check(HitSplats.geometry(hit.merged({"kind": "quick", "amount": 2}), k).fs * k >= 14.0 - 0.01, "own digits at least 14 px at %s" % res)
		layer.free()
	cam.free()
	root.size = before


func test_tell_state() -> void:
	var Tell := load("res://scripts/combat/tell_overlay.gd")
	var m := {"pulse_in": 9, "guard_steps": 4, "guarding": false}
	check(Tell.tell_state(m, 0.0).phase == "calm", "far from the pulse: calm")
	m.pulse_in = 6
	check(Tell.tell_state(m, 0.0).phase == "gather", "two steps before the window: the warning gathers")
	m.pulse_in = 4
	var w: Dictionary = Tell.tell_state(m, 0.0)
	check(w.phase == "window" and w.steps == 4, "the window counts four steps")
	m.pulse_in = 1
	check(Tell.tell_state(m, 0.0).steps == 1, "last step")
	check(Tell.tell_state(m, 0.1).progress > Tell.tell_state(m, 0.0).progress, "the tell eases between steps")
	check(Tell.tell_state(m, 5.0).left > 0.0, "but never past the next server step")
	m.guarding = true
	check(Tell.tell_state(m, 0.0).phase == "warded", "a raised Ward shows as warded")
	check(Tell.tell_state({"pulse_in": 5, "guard_steps": 5}, 0.0).phase == "window", "a Wake cape's longer window is honoured")


## Every creature's warning in every phase, drawn for a few frames.
func test_tell_drawing() -> void:
	var Tell := load("res://scripts/combat/tell_overlay.gd")
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.global_position = Vector3(3, 6, 18)
	cam.look_at(Vector3(3, 1, 12))
	cam.make_current()
	var overlay: Control = Tell.new()
	root.add_child(overlay)
	var rows := [["glimmer", ""], ["mire", ""], ["veil", "swell"], ["veil", "rush"], ["weaver", "toll"], ["weaver", "echo"], ["weaver", "aftertone"], ["racehob", "knock1"], ["racehob", "knock2"], ["racehob", "knock3"]]
	for row: Array in rows:
		for state: Array in [[6, false], [4, false], [2, false], [1, false], [2, true]]:
			overlay.show_fight({"id": row[0], "x": 3, "y": 12, "pulse_in": state[0], "guard_steps": 4, "guarding": state[1], "rhythm": row[1]}, 0.05)
			check(overlay.creature_point() != null, "%s is located on screen" % row[0])
			await process_frame
	overlay.show_fight({}, 0.0)
	check(overlay.creature_point() == null, "no fight, no tell")
	overlay.free()
	cam.free()


func test_contact_timing_and_feedback() -> void:
	var made := _panel()
	var panel: Control = made[0]
	var sink: Sink = made[1]
	var ws := WorldState.new()
	ws.apply(_state(400, _moth(12, 12, 1)))
	panel.refresh(ws)
	ws.apply(_state(401, _moth(8, 9, 10, 5), [_hit(401, "power", 4), _hit(401, "hurt", 3)], "Fern", "power"))
	panel.refresh(ws)
	check(sink.cues.size() == 2, "cues stay immediate for sound and checks")
	check(is_equal_approx(sink.infos[0].contact, CombatMotion.CONTACT.power) and sink.infos[1].contact == 0.0, "Power waits for its contact frame, the pulse has none")
	check(panel.feedback == "Missed the Ward: Space during the tell", "a pulse taken with time to Ward explains the miss (%s)" % panel.feedback)
	var layer: Control = HitSplats.new()
	root.add_child(layer)
	for i: Dictionary in sink.infos:
		layer.add_impact(i)
	check(layer._live[0].age < -0.39 and layer._live[1].age <= layer._live[0].age + 0.001, "the hurt in the same tick never shows before the blow")
	check(absf(layer.delay_of(sink.infos[-1]) + float(layer._live[1].age)) < 0.001 and layer.delay_of(sink.infos[-1]) >= layer.delay_of(sink.infos[-2]) - 0.001, "delay_of gives the hurt the blow's wait for its body reaction")
	check(layer.delay_of({"tick": -5, "index": 0}) == 0.0, "an unknown contact waits for nothing")
	layer.free()
	ws.apply(_state(402, _moth(8, 9, 2, 3)))
	panel.refresh(ws)
	ws.apply(_state(403, _moth(8, 6, 10, 2), [_hit(403, "hurt", 3)], "Fern", "power"))
	panel.refresh(ws)
	check(panel.feedback == "Still recovering when it struck", "a committed move explains the hit (%s)" % panel.feedback)
	ws.apply(_state(404, _moth(8, 6, 10, 0), [_hit(404, "ward", 0, 3, 2)], "Fern", "ward"))
	panel.refresh(ws)
	check(panel.feedback == "Late ward, 2 mended", "a late Ward with a mend says so")
	ws.apply(_state(405, _moth(0, 6, 6, 0, false, "", "rest"), [_hit(405, "quick", 2, 0, 0, true)]))
	panel.refresh(ws)
	check(sink.infos[-1].contact == 0.0, "a finishing blow with no move left on the villager shows at once")
	panel._process(FEEDBACK_WAIT)
	check(panel.feedback == "", "the note clears")
	# The press itself answers at once, before the server does.
	ws.apply(_state(406, _moth(12, 12, 8)))
	panel.refresh(ws)
	panel.strike(false, false)
	check(panel.buttons.quick._flash > 0.9, "a sent move brightens its icon")
	panel.free()


const FEEDBACK_WAIT := 2.0


## Held bonuses become visible marks, read from the row before the strike
## and the striker's gear, never from health.
func test_bonus_marks() -> void:
	check(Encounter.bonus_mark({"kind": "quick"}, {"ward_chain": 3}, {}) == "counter", "a full chain on Quick is a counter")
	check(Encounter.bonus_mark({"kind": "quick"}, {"ward_chain": 2}, {}) == "", "two links are not")
	check(Encounter.bonus_mark({"kind": "spark"}, {}, {"hand": "rain_staff"}) == "note1", "the first Rainchord Spark")
	check(Encounter.bonus_mark({"kind": "spark"}, {"rain_notes": 1}, {"hand": "rain_staff"}) == "note2", "the second")
	check(Encounter.bonus_mark({"kind": "spark"}, {"rain_notes": 2}, {"hand": "rain_staff"}) == "chord", "the third spends the chord")
	check(Encounter.bonus_mark({"kind": "spark"}, {"charged": true}, {"hand": "reed_staff"}) == "charged", "a Dusk charge")
	check(Encounter.bonus_mark({"kind": "power"}, {"ward_chain": 3, "charged": true}, {}) == "", "Power spends neither")
	check(Encounter.bonus_mark({"kind": "spark"}, {"rain_notes": 2, "charged": true}, {"hand": "rain_staff"}) == "chord", "the chord outranks a charge")
	check(Encounter.bonus_mark({"kind": "spark"}, {"rain_notes": 0, "charged": true}, {"hand": "rain_staff"}) == "charged", "a charge outranks one note")
	# Through the panel: the previous tick's row decides, even when the strip refreshes twice.
	var made := _panel()
	var panel: Control = made[0]
	var sink: Sink = made[1]
	var ws := WorldState.new()
	var chain := _moth(12, 12, 6).replace('"phase"', '"ward_chain":3,"phase"')
	ws.apply(_state(500, chain))
	panel.refresh(ws)
	panel.refresh(ws)
	ws.apply(_state(501, _moth(1, 12, 5, 2), [_hit(501, "quick", 11)], "Fern", "quick"))
	panel.refresh(ws)
	check(sink.infos[-1].mark == "counter", "the counter is marked (%s)" % sink.infos[-1].get("mark"))
	panel.free()
	# Every mark draws, and its area is part of the measured bounds.
	var before_size := root.size
	root.size = Vector2i(1280, 720)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	var layer: Control = HitSplats.new()
	root.add_child(layer)
	layer.camera = cam
	layer.anchor = func(_i: Dictionary) -> Variant: return Vector3(0, 0, -5)
	var n := 0
	for mark: String in ["note1", "note2", "chord", "counter", "charged"]:
		var info := {"tick": 600, "index": n, "monster_id": "weaver", "player": "Fern", "kind": "quick" if mark == "counter" else "spark", "amount": 5, "absorbed": 0, "healed": 0, "final": false, "mine": true, "mark": mark}
		var plain := info.duplicate()
		plain.mark = ""
		var k: float = layer.screen_scale()
		check(HitSplats.geometry(plain, k).rect.encloses(HitSplats.geometry(plain, k).rect) and HitSplats.geometry(info, k).rect.grow(0.01).encloses(HitSplats.geometry(plain, k).rect) and HitSplats.geometry(info, k).rect != HitSplats.geometry(plain, k).rect, "%s widens the bounds" % mark)
		layer.add_impact(info)
		n += 1
	for s: Dictionary in layer._live:
		s.age = 0.2
	var rows: Array = layer.layout()
	for a: int in rows.size():
		for b: int in range(a + 1, rows.size()):
			check(not rows[a].rect.intersects(rows[b].rect), "marked splashes stay apart (%d, %d)" % [a, b])
	for frame: int in 6:
		await process_frame
	layer.free()
	root.size = before_size
	cam.free()


## Names, speech and rewards over the field are taken space: the measured
## label rect matches the label's own mesh on screen, and a splash that
## would cover one moves clear of it.
func test_label_avoidance() -> void:
	var before_size := root.size
	root.size = Vector2i(1280, 720)
	var cam := Camera3D.new()
	cam.fov = 70.0
	root.add_child(cam)
	cam.make_current()
	var plain := Label3D.new()
	plain.text = "Fern Reedwick"
	plain.pixel_size = 0.004
	plain.font_size = 32
	root.add_child(plain)
	plain.position = Vector3(0.4, 0.2, -5.0)
	var fixed := Label3D.new()
	fixed.text = "Fern Reedwick"
	fixed.fixed_size = true
	fixed.pixel_size = 0.0008
	fixed.font_size = 32
	root.add_child(fixed)
	fixed.position = Vector3(0.4, 0.2, -5.0)
	await process_frame
	await process_frame
	var view_h := root.get_visible_rect().size.y
	var r := HitSplats.label_rect(cam, plain, view_h)
	var box := plain.get_aabb()
	var lo := cam.unproject_position(plain.global_transform * Vector3(box.position.x, box.end.y, 0))
	var hi := cam.unproject_position(plain.global_transform * Vector3(box.end.x, box.position.y, 0))
	check(r.has_area() and r.position.distance_to(lo) < 1.0 and r.end.distance_to(hi) < 1.0, "a scaled label measures as its projected mesh (%s vs %s-%s)" % [r, lo, hi])
	var f := HitSplats.label_rect(cam, fixed, view_h)
	# The measured text also counts the outline, which the mesh leaves out.
	var ring := float(fixed.outline_size) * fixed.pixel_size * view_h / (2.0 * tan(deg_to_rad(cam.fov) * 0.5))
	check(f.has_area() and f.grow(0.5).encloses(r) and absf(f.size.x - r.size.x - ring) < 1.0 and absf(f.size.y - r.size.y - ring) < 1.0, "a fixed-size label at depth 5 matches a label 5x larger plus its outline (%s vs %s, ring %.2f)" % [f, r, ring])
	plain.modulate.a = 0.0
	check(not HitSplats.label_rect(cam, plain, view_h).has_area(), "a faded label takes no space")
	plain.modulate.a = 1.0
	plain.position.z = 5.0
	check(not HitSplats.label_rect(cam, plain, view_h).has_area(), "a label behind the camera takes no space")
	plain.free()
	# A splash right on the name moves clear of it, and would cover it without avoidance.
	var layer: Control = HitSplats.new()
	root.add_child(layer)
	layer.camera = cam
	layer.anchor = func(_i: Dictionary) -> Variant: return Vector3(0.4, 0.2, -5.0)
	layer.add_impact({"tick": 700, "index": 0, "monster_id": "glimmer", "player": "Fern", "kind": "hurt", "amount": 3, "absorbed": 1, "healed": 0, "final": false, "mine": true, "target": "player"})
	layer._live[0].age = 0.2
	var name_rect := HitSplats.label_rect(cam, fixed, view_h)
	check(layer.label_rects().size() == 1, "the layer finds the label in the tree (%d)" % layer.label_rects().size())
	var rows: Array = layer.layout()
	check(rows.size() == 1 and not rows[0].rect.intersects(name_rect), "the splash keeps clear of the name (%s, %s)" % [rows[0].rect if rows.size() else null, name_rect])
	check(rows.size() == 1 and rows[0].rect.position.y + rows[0].rect.size.y <= name_rect.position.y + 0.5 or rows[0].rect.position.y >= name_rect.end.y - 0.5, "it moves above or below, not partly over")
	layer.avoid_labels = false
	layer._live[0].shift = Vector2.ZERO
	var bare: Array = layer.layout()
	check(bare.size() == 1 and bare[0].rect.intersects(name_rect), "without avoidance it would cover the name")
	# Near the top edge the lane above would leave the screen: it goes another way.
	layer.avoid_labels = true
	var edge := cam.project_position(Vector2(root.get_visible_rect().size.x * 0.5, 24.0), 5.0)
	fixed.global_position = edge
	layer.anchor = func(_i: Dictionary) -> Variant: return edge
	layer._live[0].shift = Vector2.ZERO
	var top: Array = layer.layout()
	var top_name := HitSplats.label_rect(cam, fixed, view_h)
	check(top.size() == 1 and not top[0].rect.intersects(top_name) and layer.get_rect().encloses(top[0].rect), "at the top edge it keeps clear of the name and on screen (%s, %s)" % [top[0].rect if top.size() else null, top_name])
	for frame: int in 3:
		await process_frame
	layer.free()
	fixed.free()
	cam.free()
	root.size = before_size


## A window far too small to play (Godot's 64 px headless default) must not
## grow icons, keycaps or splash text past the screen.
func test_tiny_window() -> void:
	var before_size := root.size
	root.size = Vector2i(64, 64)
	var made := _panel()
	var panel: Control = made[0]
	for frame: int in 3:
		await process_frame
	var cap := ceilf(AbilityIcon.MIN_TILE_PX / AbilityIcon.MIN_SCALE)
	for id: String in panel.buttons:
		var b: Control = panel.buttons[id]
		check(b.screen_scale() >= AbilityIcon.MIN_SCALE and b.custom_minimum_size.x <= cap, "%s tile stays bounded (%s)" % [id, b.custom_minimum_size])
		check(b.key_font_size() <= ceili(AbilityIcon.MIN_KEY_PX / AbilityIcon.MIN_SCALE), "%s keycap stays bounded (%d)" % [id, b.key_font_size()])
	var layer: Control = HitSplats.new()
	root.add_child(layer)
	var geo := HitSplats.geometry({"kind": "power", "amount": 9, "absorbed": 0, "healed": 0, "final": true, "mine": true}, layer.screen_scale())
	check(geo.fs <= ceili(HitSplats.MIN_TEXT_PX / HitSplats.MIN_SCALE), "splash text stays bounded (%d)" % geo.fs)
	layer.free()
	panel.free()
	root.size = before_size


## DEV-040 Racehob: its knock rhythm is named in the duel and the guide, and
## while its story is under way the guide names the step that unlocks it.
func test_racehob_guide() -> void:
	var Tell := load("res://scripts/combat/tell_overlay.gd")
	check(Tell.knock_count("knock1") == 1 and Tell.knock_count("knock2") == 2 and Tell.knock_count("knock3") == 3 and Tell.knock_count("swell") == 3, "knock counts")
	check(Encounter.rhythm_cue({"rhythm": "knock2", "pulse_steps": 9}) == "Two knocks: pulse on the missing knock, every 9 steps", "the duel names the knocks (%s)" % Encounter.rhythm_cue({"rhythm": "knock2", "pulse_steps": 9}))
	check(Encounter.rhythm_cue({"rhythm": "knock1", "pulse_steps": 6}).begins_with("One knock:"), "one knock")
	check(Encounter.guide_rhythm({"rhythm": "knock3"}) == "Rhythm: knocks, the pulse on the missing knock", "the guide names the Racehob rhythm")
	check(Encounter.guide_rhythm({"rhythm": "rush"}).contains("swell") and Encounter.guide_rhythm({"rhythm": "echo"}).contains("toll") and Encounter.guide_rhythm({}) == "", "and the others, steady pulses say nothing")
	var ws := WorldState.new()
	var row := {"name": "Racehob", "locked": true, "requires": "millrace"}
	ws.quests = [{"id": "millrace", "title": "A Knock in the Millrace", "status": "active", "objectives": [{"label": "Follow the thread", "current": 1, "required": 1}, {"label": "Find the den", "current": 0, "required": 1}, {"label": "Defeat the racehob", "current": 0, "required": 1}]}]
	check(Encounter.locked_hint(row, ws) == "Find the den to face the Racehob.", "an active story names its next step (%s)" % Encounter.locked_hint(row, ws))
	ws.quests[0].status = "available"
	check(Encounter.locked_hint(row, ws) == "Finish A Knock in the Millrace to face the Racehob.", "a story not begun still names the story")
	row.locked = false
	check(Encounter.locked_hint(row, ws) == "", "unlocked says nothing")
