extends RefCounted

var t

const SAMPLE := '{"type":"state","v":1,"tick":1,"you":"Fern","players":[{"name":"Fern","x":10,"y":8,"action":"idle"}],"nodes":[{"id":"t1","kind":"tree","x":7,"y":7,"ready":true}],"inventory":{"wood":0,"ore":0},"xp":{"woodcutting":0,"mining":0}}'


func test_names() -> void:
	for ok_name in ["Fern", "a", "Ab_9", "Abcdefghijklmnop"]:
		t.check(Protocol.is_valid_name(ok_name), "valid name %s" % ok_name)
	for bad in ["", "9ab", "_ab", "Abcdefghijklmnopq", "F\u00e9", "a b", "a-b"]:
		t.check(not Protocol.is_valid_name(bad), "invalid name '%s'" % bad)


func test_encode_intents() -> void:
	t.eq(JSON.parse_string(Protocol.encode_hello("Fern")), {"type": "hello", "name": "Fern"}, "hello")
	var mv := Protocol.encode_move(Vector2i(9, 8))
	t.check(mv.contains('"x":9') and mv.contains('"y":8'), "move uses integers: " + mv)
	t.eq(JSON.parse_string(Protocol.encode_gather("t1")), {"type": "gather", "id": "t1"}, "gather")
	t.eq(Protocol.encode_stop(), '{"type":"stop"}', "stop")


func test_parse_contract_sample() -> void:
	var r := Protocol.parse(SAMPLE)
	t.check(r.ok, "sample parses")
	t.eq(r.type, "state", "type")
	var s: Dictionary = r.state
	t.eq(s.tick, 1, "tick int")
	t.eq(s.you, "Fern", "you")
	t.eq(s.players[0], {"name": "Fern", "x": 10, "y": 8, "action": "idle"}, "player")
	t.eq(s.nodes[0], {"id": "t1", "kind": "tree", "x": 7, "y": 7, "ready": true}, "node")
	t.eq(s.inventory, {"wood": 0, "ore": 0}, "inventory")
	t.eq(s.xp, {"woodcutting": 0, "mining": 0}, "xp")


func test_parse_error_message() -> void:
	var r := Protocol.parse('{"type":"error","code":"invalid","message":"blocked tile"}')
	t.check(r.ok and r.type == "error", "error parses")
	t.eq(r.code, "invalid", "code")
	t.eq(r.message, "blocked tile", "message")


func test_rejects_malformed() -> void:
	for bad in ["", "nope", "[]", '{"type":5}', '{"type":"warp"}',
			'{"type":"state","v":2,"tick":1,"you":"Fern"}',
			'{"type":"state","v":1,"tick":1.5,"you":"Fern"}',
			'{"type":"state","v":1,"tick":1,"you":"9x"}',
			'{"type":"state","v":1,"tick":1,"you":"Fern","players":{}}']:
		t.check(not Protocol.parse(bad).ok, "rejects %s" % bad)
	var big := '{"type":"error","message":"%s"}' % "x".repeat(Protocol.MAX_MESSAGE_BYTES)
	t.check(not Protocol.parse(big).ok, "rejects oversized")


func test_sanitises_entities() -> void:
	var text := JSON.stringify({
		"type": "state", "v": 1, "tick": 4, "you": "Fern",
		"players": [
			{"name": "Fern", "x": 10, "y": 8, "action": "dance"},
			{"name": "Fern", "x": 1, "y": 1, "action": "idle"},
			{"name": "Ghost", "x": 99, "y": 8, "action": "idle"},
			{"name": "Bad name", "x": 1, "y": 1},
			{"name": "Oak", "x": 1.0, "y": 2.0, "action": "walk"},
		],
		"nodes": [
			{"id": "r1", "kind": "rock", "x": 12, "y": 6, "ready": "yes"},
			{"id": "z", "kind": "crystal", "x": 1, "y": 1, "ready": true},
		],
		"inventory": {"wood": 3, "ore": -2, "gem": 1.5},
		"xp": {"mining": 20},
	})
	var r := Protocol.parse(text)
	t.check(r.ok, "parses")
	var s: Dictionary = r.state
	t.eq(s.players.size(), 2, "drops duplicate, out-of-bounds and invalid players")
	t.eq(s.players[0].action, "idle", "unknown action becomes idle")
	t.eq(s.players[1], {"name": "Oak", "x": 1, "y": 2, "action": "walk"}, "integral floats accepted")
	t.eq(s.nodes.size(), 1, "drops unknown node kinds")
	t.eq(s.nodes[0].ready, false, "non-bool ready is false")
	t.eq(s.inventory, {"wood": 3}, "drops negative and fractional counts")


func test_motion_rebuild_and_parser_isolation() -> void:
	var base := {"type": "state", "v": 1, "tick": 4, "you": "Fern", "players": [{"name": "Fern", "x": 1, "y": 1, "action": "idle"}],
		"nodes": [{"id": "t1", "kind": "tree", "x": 7, "y": 7, "ready": true}], "inventory": {"wood": 2}, "xp": {"woodcutting": 5},
		"world": {"minute": 10.0, "weather": "rain"}, "quests": [{"id": "q", "title": "Q", "status": "active"}], "motion_supported": true}
	var keep := base.duplicate(true)
	var frame := {"type": "motion", "v": 1, "you": "Fern", "base": 4, "tick": 5, "players": [], "world": {"minute": 11.0, "weather": "clear"}}
	var full := Protocol.rebuild_motion(base, frame)
	t.eq(full.keys(), base.keys(), "the rebuilt state has exactly the baseline's fields")
	t.eq([full.tick, full.players, full.world.minute], [5, [], 11.0], "tick, players and world replaced")
	t.eq(full.nodes, base.nodes, "other fields kept")
	t.eq(base, keep, "rebuilding leaves the baseline untouched")
	for wrong: Dictionary in [{"base": 3}, {"tick": 6}, {"you": "Wren"}, {"v": 2}, {"players": {}}, {"world": []}, {"type": "state"}]:
		var f := frame.duplicate(true)
		f.merge(wrong, true)
		t.eq(Protocol.rebuild_motion(base, f), {}, "rejected: %s" % [wrong])
	t.eq(Protocol.rebuild_motion({}, frame), {}, "no baseline, no rebuild")
	# The parser copies what it keeps: mutating every container of the parsed
	# state must never reach the raw baseline a later frame is rebuilt from.
	var parsed := Protocol.parse_object(full)
	t.check(parsed.ok, "rebuilt state parses")
	_scribble(parsed.state)
	t.eq(base, keep, "game logic cannot change the baseline through the parsed state")
	t.eq(Protocol.encode_motion(true), '{"type":"motion","enabled":true}', "opt-in frame")
	t.eq(Protocol.encode_motion(false), '{"type":"motion","enabled":false}', "fallback frame")


func _scribble(v: Variant) -> void:
	if v is Dictionary:
		for k: Variant in (v as Dictionary).keys():
			_scribble(v[k])
		v["scribbled"] = true
	elif v is Array:
		for item: Variant in v:
			_scribble(item)
		(v as Array).append("scribbled")


## DEV-037: other traders arrive as an array in the merchant shape; bad
## entries, repeats, Nella's own id and anything past the cap are dropped.
func test_other_merchants() -> void:
	var base: Dictionary = JSON.parse_string(SAMPLE)
	base.merchant = {"id": "nella", "name": "Nella Vey", "x": 8, "y": 4, "offers": []}
	var tamsin := {"id": "tamsin", "name": "Tamsin Rill", "x": 47, "y": 11, "offers": [{"id": "board", "name": "Alder board", "side": "sell", "price": 3}]}
	base.other_merchants = [tamsin, tamsin, {"id": "nella", "x": 9, "y": 4}, {"id": "lost", "x": 99, "y": 99}, "junk",
		{"id": "a", "x": 47, "y": 8}, {"id": "b", "x": 47, "y": 8}, {"id": "c", "x": 47, "y": 8}]
	var r := Protocol.parse(JSON.stringify(base))
	t.check(r.ok, "a snapshot with other traders parses")
	var others: Array = r.state.other_merchants
	t.eq(others.map(func(m: Dictionary) -> String: return m.id), ["tamsin"], "only Tamsin survives: repeats, Nella's id, off-grid and junk drop, and the cap counts raw entries")
	t.eq(others[0].offers[0], {"id": "board", "name": "Alder board", "side": "sell", "price": 3}, "her offers parse like Nella's")
	base.erase("other_merchants")
	t.check(not Protocol.parse(JSON.stringify(base)).state.has("other_merchants"), "an older server sends none and keeps the field absent")
	base.other_merchants = []
	t.eq(Protocol.parse(JSON.stringify(base)).state.other_merchants, [], "an empty array clears the list")
	var ws := WorldState.new()
	base.other_merchants = [tamsin]
	ws.apply(Protocol.parse(JSON.stringify(base)).state)
	t.eq(ws.merchants().map(func(m: Dictionary) -> String: return m.id), ["nella", "tamsin"], "Nella first, then the others")
	t.eq(ws.merchant_by_id("tamsin").name, "Tamsin Rill", "found by id")
	t.check(ws.merchant_by_id("nobody").is_empty() and ws.blocked_tiles().has(Vector2i(47, 11)), "unknown ids are empty; her window tile is solid")


## state.merchant_receipt (19e9f6b): the private settlement of a trade, kept
## only on its own tick, with every key well formed. It never carries into a
## compact motion frame, and omission clears it in WorldState.
func test_merchant_receipt() -> void:
	var base := '{"type":"state","v":1,"tick":%d,"you":"Fern","players":[{"name":"Fern","x":8,"y":5,"action":"idle"}],"nodes":[],"inventory":{"marks":3},"xp":{}%s}'
	var good := ',"merchant_receipt":{"merchant":"nella","side":"sell","item":"wood","price":3,"tick":7}'
	var r := Protocol.parse(base % [7, good])
	t.eq(r.state.get("merchant_receipt"), {"merchant": "nella", "side": "sell", "item": "wood", "price": 3, "tick": 7}, "a settled sale parses")
	t.check(not Protocol.parse(base % [7, ""]).state.has("merchant_receipt"), "no receipt on a quiet tick (or an older server)")
	for bad: String in ['{"merchant":"nella","side":"sell","item":"wood","price":3,"tick":6}', '{"merchant":"nella","side":"steal","item":"wood","price":3,"tick":7}',
			'{"merchant":"","side":"buy","item":"wood","price":3,"tick":7}', '{"merchant":"nella","side":"buy","item":"","price":3,"tick":7}',
			'{"merchant":"nella","side":"buy","item":"wood","price":0,"tick":7}', '{"merchant":"nella","side":"buy","item":"wood","price":2.5,"tick":7}',
			'{"merchant":"nella","side":"buy","item":"wood","tick":7}', '"nella"']:
		t.check(not Protocol.parse(base % [7, ',"merchant_receipt":' + bad]).state.has("merchant_receipt"), "malformed or stale receipt ignored: %s" % bad)
	var raw: Dictionary = Protocol.decode(base % [7, good]).data
	var frame := {"type": "motion", "v": 1, "you": "Fern", "base": 7, "tick": 8, "players": raw.players, "world": {"minute": 11.0, "weather": "clear"}}
	var rebuilt := Protocol.rebuild_motion(raw, frame)
	t.check(not rebuilt.is_empty() and not rebuilt.has("merchant_receipt"), "a compact frame never repeats the receipt")
	var ws := WorldState.new()
	ws.apply(r.state)
	t.eq(ws.merchant_receipt.get("item"), "wood", "the state keeps this tick's receipt")
	ws.apply(Protocol.parse(base % [8, ""]).state)
	t.check(ws.merchant_receipt.is_empty(), "the next tick without one clears it")


## players[].harvest_id (server v1): the resource a player actually won on
## this tick, only for that player. Absent, empty or malformed means none.
func test_harvest_id() -> void:
	var line := '{"type":"state","v":1,"tick":9,"you":"Fern","players":[{"name":"Fern","x":7,"y":8,"action":"idle","harvest_id":"t1"},{"name":"Wren","x":8,"y":8,"action":"idle"},{"name":"Oak","x":6,"y":8,"action":"idle","harvest_id":7},{"name":"Ash","x":5,"y":8,"action":"idle","harvest_id":""}],"nodes":[],"inventory":{},"xp":{}}'
	var r := Protocol.parse(line)
	var by_name := {}
	for p: Dictionary in r.state.players:
		by_name[p.name] = p
	t.eq(by_name.Fern.get("harvest_id"), "t1", "the winner's harvest parses")
	t.check(not by_name.Wren.has("harvest_id") and not by_name.Oak.has("harvest_id") and not by_name.Ash.has("harvest_id"), "absent, numeric or empty: none")
	var ws := WorldState.new()
	ws.apply(r.state)
	t.eq([ws.players.Fern.harvest_id, ws.players.Wren.harvest_id], ["t1", ""], "the state keeps it per player, empty for the rest")
	ws.apply(Protocol.parse(line.replace(',"harvest_id":"t1"', '').replace('"tick":9', '"tick":10')).state)
	t.eq(ws.players.Fern.harvest_id, "", "the next tick without it clears it")
