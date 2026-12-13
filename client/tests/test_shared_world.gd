extends RefCounted
## state.world, state.friends and DEV-021 chat: parsing, state events and
## the outgoing encodings.

var t

const BASE := '{"type":"state","v":1,"tick":%d,"you":"Fern","players":[{"name":"Fern","x":10,"y":8,"action":"idle"},{"name":"Wren","x":11,"y":8,"action":"idle"}],"nodes":[],"inventory":{},"xp":{}%s}'


func _state(tick: int, extra: String) -> Dictionary:
	var r := Protocol.parse(BASE % [tick, extra])
	t.check(r.ok, "state %d parses" % tick)
	return r.state


func test_world_and_friends_parse() -> void:
	var s := _state(1, ',"world":{"id":"bellwater_1","name":"Bellwater 1","day":3,"minute":1439.5,"day_seconds":1440,"weather":"rain","weather_until_tick":900},"friends":["Wren","Wren","9bad","Ash"]')
	t.eq(s.world.minute, 1439.5, "fractional minute kept")
	t.eq(s.world.weather, "rain", "weather")
	t.eq(s.world.day, 3, "day")
	t.eq(s.world.day_seconds, 1440.0, "day length")
	t.eq(s.world.weather_until_tick, 900, "weather until tick")
	t.eq(s.world.name, "Bellwater 1", "world name")
	t.eq(s.friends, ["Wren", "Ash"], "friends deduplicated and validated")
	var odd := _state(2, ',"world":{"minute":1500,"weather":"hail","day_seconds":-5}')
	t.eq(odd.world.minute, 60.0, "minute wraps into a day")
	t.eq(odd.world.weather, "clear", "unknown weather falls back to clear")
	t.check(not odd.world.has("day_seconds"), "invalid day length dropped")
	t.check(not _state(3, ',"world":{"weather":"rain"}').has("world"), "world without minute ignored")
	t.check(not _state(4, ',"world":"noon"').has("world"), "non-object world ignored")
	t.check(not _state(5, '').has("friends"), "friends absent unless sent")


func test_world_state_events() -> void:
	var ws := WorldState.new()
	ws.apply(_state(1, ',"world":{"minute":600,"weather":"clear"}'))
	t.check(not ws.has_friends and ws.friends.is_empty(), "no friends support yet")
	t.eq(ws.world.weather, "clear", "world stored")
	var ev := ws.apply(_state(2, ',"world":{"minute":601,"weather":"mist"},"friends":["Wren"]'))
	t.check(ev.has({"type": "weather_changed", "from": "clear", "to": "mist"}), "weather change reported")
	t.check(ws.has_friends and ws.friends == PackedStringArray(["Wren"]), "first friend list stored")
	t.check(not ev.any(func(e: Dictionary) -> bool: return e.type == "friend_added"), "first list is not news")
	ev = ws.apply(_state(3, ',"friends":["Ash"]'))
	t.check(ev.has({"type": "friend_added", "name": "Ash"}) and ev.has({"type": "friend_removed", "name": "Wren"}), "friend changes reported")
	t.eq(ws.world.minute, 601.0, "world kept when a snapshot omits it")
	ws.reset()
	t.check(ws.world.is_empty() and not ws.has_friends, "reset clears world and friends")


func test_chat_messages() -> void:
	var r := Protocol.parse('{"type":"chat","channel":"local","from":"Wren","text":"  hi [color=red]all[/color]\\u0007 ","tick":12}')
	t.check(r.ok and r.type == "chat", "chat parses")
	t.eq(r.text, "hi [color=red]all[/color]", "chat text cleaned, markup kept literal")
	t.eq(r.tick, 12, "chat tick")
	t.check(not Protocol.parse('{"type":"chat","channel":"guild","from":"Wren","text":"x"}').ok, "unknown channel rejected")
	t.check(not Protocol.parse('{"type":"chat","channel":"global","from":"9x","text":"x"}').ok, "invalid sender rejected")
	t.check(not Protocol.parse('{"type":"chat","channel":"global","from":"Wren","text":"   "}').ok, "blank text rejected")
	var long := Protocol.parse('{"type":"chat","channel":"global","from":"Wren","text":"%s"}' % "y".repeat(400))
	t.eq((long.text as String).length(), Protocol.CHAT_MAX, "long chat clipped")
	t.eq(JSON.parse_string(Protocol.encode_chat("global", "Fair today")), {"type": "chat", "channel": "global", "text": "Fair today"}, "chat encoding")
	t.eq(JSON.parse_string(Protocol.encode_friend("friend_add", "Wren")), {"type": "friend_add", "name": "Wren"}, "friend encoding")
	var net := NetClient.new()
	t.check(not net.send_chat("guild", "x") and not net.send_chat("local", " \t "), "bad chat never sent")
	t.check(not net.send_friend(true, "9bad"), "bad friend name never sent")
	net.free()


func test_event_offers() -> void:
	var s := _state(1, ',"event":{"id":"fair1","title":"Harvest fair","text":"Raise the stalls.","reward":"Random prize"}')
	t.eq(s.event, {"id": "fair1", "title": "Harvest fair", "text": "Raise the stalls.", "reward": "Random prize"}, "event parsed")
	t.check(not _state(2, ',"event":{"title":"No id"}').has("event"), "event without id ignored")
	var ws := WorldState.new()
	ws.apply(s)
	t.eq(ws.event.id, "fair1", "event stored")
	ws.apply(_state(3, ''))
	t.check(ws.event.is_empty(), "absent event clears the offer")
	t.eq(JSON.parse_string(Protocol.encode_id_intent("event_dismiss", "fair1")), {"type": "event_dismiss", "id": "fair1"}, "dismiss encoding")


func test_merchant_and_gear() -> void:
	var s := _state(1, ',"merchant":{"id":"nella","name":"Nella Vey","x":8,"y":4,"offers":[{"id":"dust","name":"Glimmer dust","side":"sell","price":3},{"id":"reed_staff","name":"Reedglass staff","side":"buy","price":12},{"id":"dust","side":"sell","price":3},{"id":"gem","side":"steal","price":1},{"id":"free","side":"buy","price":0}]}')
	t.eq(s.merchant.name, "Nella Vey", "merchant name")
	t.eq(s.merchant.offers.size(), 2, "duplicate, unknown-side and free offers dropped")
	t.eq(s.merchant.offers[1], {"id": "reed_staff", "name": "Reedglass staff", "side": "buy", "price": 12}, "buy offer")
	t.eq(_state(2, ',"merchant":{"id":"x","x":99,"y":4}').merchant, {}, "off-grid merchant ignored")
	var g := Protocol.parse('{"type":"state","v":1,"tick":3,"you":"Fern","players":[{"name":"Fern","x":10,"y":8,"action":"idle","gear":{"hand":"reed_staff","trinket":"","wings":"x"}}],"nodes":[],"inventory":{},"xp":{}}')
	t.eq(g.state.players[0].gear, {"hand": "reed_staff", "trinket": ""}, "gear slots parsed, unknown slot dropped")
	var ws := WorldState.new()
	ws.apply(s)
	t.check(ws.blocked_tiles().has(Vector2i(8, 4)), "merchant tile blocks movement previews")
	ws.apply(g.state)
	t.eq(ws.merchant.id, "nella", "merchant kept when a snapshot omits it")
	t.eq(ws.local_player().gear.hand, "reed_staff", "gear stored on the player")
	t.eq(JSON.parse_string(Protocol.encode_id_intent("buy", "reed_staff")), {"type": "buy", "id": "reed_staff"}, "buy encoding")

func test_gear_recipes() -> void:
	var rows := '[{"id":"reed_coat","name":"Reed coat","slot":"body","inputs":{"cloth":1,"flax":1},"skill":"weaving","level":2,"xp":18,"effect":"-1 pulse damage","x":10,"y":6,"steps":12},' \
		+ '{"id":"tidebrand","name":"Tidebrand","slot":"hand","inputs":{"ore":2,"wood":1},"skill":"smithing","level":3,"xp":30,"effect":"+2 Power","x":10,"y":6,"steps":16},' \
		+ '{"id":"reed_coat","name":"Dup","slot":"body","inputs":{"cloth":1},"skill":"weaving","level":1,"xp":1,"x":10,"y":6,"steps":4},' \
		+ '{"id":"wings","slot":"back","inputs":{"cloth":1},"skill":"weaving","level":1,"xp":1,"x":10,"y":6,"steps":4},' \
		+ '{"id":"free","slot":"cape","inputs":{},"skill":"weaving","level":1,"xp":1,"x":10,"y":6,"steps":4},' \
		+ '{"id":"zero","slot":"cape","inputs":{"cloth":0},"skill":"weaving","level":1,"xp":1,"x":10,"y":6,"steps":4},' \
		+ '{"id":"far","slot":"cape","inputs":{"cloth":1},"skill":"weaving","level":1,"xp":1,"x":99,"y":6,"steps":4},' \
		+ '{"id":"instant","slot":"cape","inputs":{"cloth":1},"skill":"weaving","level":1,"xp":1,"x":10,"y":6,"steps":0}]'
	var s := _state(1, ',"gear_recipes":' + rows)
	t.eq(s.gear_recipes.size(), 2, "duplicate, unknown-slot, free, zero-count, off-grid and instant recipes dropped")
	var coat: Dictionary = s.gear_recipes[0]
	t.eq([coat.id, coat.name, coat.slot, coat.skill, coat.level, coat.xp, coat.steps, coat.effect, coat.x, coat.y],
		["reed_coat", "Reed coat", "body", "weaving", 2, 18, 12, "-1 pulse damage", 10, 6], "reed coat fields")
	t.eq(coat.inputs, {"cloth": 1, "flax": 1}, "reed coat materials")
	var g := Protocol.parse('{"type":"state","v":1,"tick":2,"you":"Fern","players":[{"name":"Fern","x":10,"y":8,"action":"idle","gear":{"hand":"tidebrand","trinket":"","body":"reed_coat","amulet":"","boots":"fen_boots","gloves":"","cape":"wake_cape"}}],"nodes":[],"inventory":{},"xp":{}}')
	t.eq(g.state.players[0].gear, {"hand": "tidebrand", "trinket": "", "body": "reed_coat", "amulet": "", "boots": "fen_boots", "gloves": "", "cape": "wake_cape"}, "all seven v1 gear slots parsed")
	var ws := WorldState.new()
	ws.apply(s)
	ws.apply(g.state)
	t.eq(ws.gear_recipes.size(), 2, "gear recipes kept when a snapshot omits them")
	t.eq(ws.local_player().gear.body, "reed_coat", "worn coat stored on the player")
	ws.reset()
	t.check(ws.gear_recipes.is_empty(), "reset forgets gear recipes")
	t.eq(JSON.parse_string(Protocol.encode_id_intent("craft", "reed_coat")), {"type": "craft", "id": "reed_coat"}, "craft encoding")

func test_map_gate_and_region() -> void:
	var locked := ',"map":{"width":33,"height":17,"region":"bracken","gate":{"x":29,"y":6,"id":"starwell","quest":"lantern","open":false}},"blocked":[{"x":27,"y":0},{"x":29,"y":6}]'
	var s := _state(1, locked)
	t.eq(s.map, {"width": 33, "height": 17, "region": "bracken", "gate": {"x": 29, "y": 6, "open": false, "id": "starwell", "quest": "lantern"}}, "map parsed")
	t.eq(_state(2, ',"map":{"width":99,"height":17,"region":"moon"}').map, {"width": Grid.WIDTH, "height": 17, "region": "bellwater"}, "size clamped, unknown region reads as the village")
	t.check(not _state(3, ',"map":{"width":"wide","height":17}').has("map"), "a malformed map is ignored")
	t.check(not _state(4, ',"map":{"width":33,"height":17,"gate":{"x":99,"y":6,"open":true}}').map.has("gate"), "an off-grid gate is dropped")
	t.check(not _state(5, ',"nodes":[]').has("map"), "absent map stays absent")
	var ws := WorldState.new()
	ws.apply(s)
	t.check(not ws.gate_open() and ws.blocked_tiles().has(Grid.GATE), "locked gate blocks the preview")
	t.eq(ws.region(), "bracken", "region from the server")
	var open := ',"map":{"width":33,"height":17,"region":"starwell","gate":{"x":29,"y":6,"id":"starwell","quest":"lantern","open":true}},"blocked":[{"x":27,"y":0}]'
	var events := ws.apply(_state(6, open))
	var kinds := events.map(func(e: Dictionary) -> String: return e.type)
	t.check(kinds.has("gate_opened") and kinds.has("region_changed"), "gate opening and region change reported (%s)" % [kinds])
	t.check(ws.gate_open() and not ws.blocked_tiles().has(Grid.GATE), "an open gate lets the preview through")
	ws.apply(_state(7, ',"nodes":[]'))
	t.eq(ws.region(), "starwell", "map kept when a snapshot omits it")
	ws.reset()
	t.check(ws.map.is_empty(), "reset clears the map")
	# Older servers: no map; the gate is open unless the tile is listed as blocked.
	ws.apply(_state(8, ',"blocked":[{"x":29,"y":6}]'))
	t.check(not ws.gate_open(), "gate locked when only state.blocked lists it")
	t.eq(ws.region(), "bellwater", "region falls back to the local tile")
	var hud := Hud.new()
	t.root.add_child(hud)
	hud.set_region("bracken")
	t.eq(hud.region_name(), "Bracken Rise", "HUD names the region under the world name")
	hud.set_region("starwell")
	t.eq(hud.region_name(), "The Starwell", "and the Starwell")
	t.eq(Hud.ITEM_NAMES.get("rowan"), "Rowan logs", "new items are named")
	for item: String in ["rowan", "sunstone", "heather", "dace"]:
		t.check(Hud.ITEM_GLYPHS.has(item) and Hud.TIER_TINTS.has(item), "%s has an icon and tier tint" % item)
	hud.free()


const VEIL := '{"id":"veil","name":"Veilfin","x":31,"y":4,"phase":"%s","hp":48,"max_hp":48,"player_hp":0,"player_max_hp":0,"pulse_in":0,"pulse_steps":%d,"guard_steps":4,"rest_ms":0,"xp":45,"damage":7,"recovery":0,"common":"veil_scale","rare":"night_pearl","rare_one_in":1250,"requires":"lantern","locked":%s,"rhythm":"%s"}'
const MOTH := '{"id":"glimmer","name":"Glimmer moth","x":3,"y":12,"phase":"ready","hp":12,"max_hp":12,"player_hp":0,"player_max_hp":0,"pulse_in":0,"pulse_steps":10,"guard_steps":4,"rest_ms":0,"xp":10,"damage":3,"recovery":0,"common":"dust","rare":"moon_glass","rare_one_in":100000,"locked":false}'




func test_lowmere_south_gate_and_region() -> void:
	var closed := ',"map":{"width":33,"height":29,"region":"bellwater","gate":{"x":29,"y":6,"id":"starwell","quest":"lantern","open":true},"south_gate":{"x":10,"y":17,"id":"lowmere","quest":"soundings","open":false}},"blocked":[{"x":10,"y":17}]'
	var s := _state(1, closed)
	t.eq(s.map.height, 29, "Lowmere's rows are inside the grid")
	t.eq(s.map.south_gate, {"x": 10, "y": 17, "open": false, "id": "lowmere", "quest": "soundings"}, "south gate parsed")
	t.check(not _state(2, ',"map":{"width":33,"height":29,"south_gate":{"x":10,"y":40,"open":true}}').map.has("south_gate"), "an off-grid south gate is dropped")
	t.check(not _state(3, ',"map":{"width":33,"height":29,"south_gate":{"x":10,"y":17,"open":"yes"}}').map.has("south_gate"), "a south gate without a boolean is dropped")
	var ws := WorldState.new()
	ws.apply(s)
	t.check(not ws.south_gate_open() and ws.blocked_tiles().has(Grid.SOUTH_GATE), "a closed south gate blocks the preview")
	t.check(ws.gate_open(), "the Starwell gate is independent of it")
	var open := ',"map":{"width":33,"height":29,"region":"lowmere","gate":{"x":29,"y":6,"id":"starwell","quest":"lantern","open":true},"south_gate":{"x":10,"y":17,"id":"lowmere","quest":"soundings","open":true}},"blocked":[]'
	var events := ws.apply(_state(4, open))
	var opened := events.filter(func(e: Dictionary) -> bool: return e.type == "gate_opened")
	t.eq(opened.map(func(e: Dictionary) -> String: return e.id), ["lowmere"], "only the Lowmere gate reports opening")
	t.check(events.any(func(e: Dictionary) -> bool: return e.type == "region_changed" and e.to == "lowmere"), "walking down reports Lowmere")
	t.check(ws.south_gate_open() and not ws.blocked_tiles().has(Grid.SOUTH_GATE), "an open south gate lets the preview through")
	ws.reset()
	ws.apply(_state(5, ',"blocked":[{"x":10,"y":17}]'))
	t.check(not ws.south_gate_open(), "on a server without map the listed tile keeps it closed")
	ws.apply(_state(6, ',"blocked":[]'))
	t.check(ws.south_gate_open(), "and nothing local closes it otherwise")
	var hud := Hud.new()
	t.root.add_child(hud)
	hud.set_region("lowmere")
	t.eq(hud.region_name(), "Lowmere", "HUD names Lowmere")
	hud.free()


func test_hollow_gate_and_region() -> void:
	var sealed := ',"map":{"width":43,"height":29,"region":"lowmere","south_gate":{"x":10,"y":17,"id":"lowmere","quest":"soundings","open":true},"hollow_gate":{"x":33,"y":23,"id":"hollow","quest":"coldlight","open":false}},"blocked":[{"x":33,"y":23},{"x":33,"y":22},{"x":36,"y":21},{"x":34,"y":18}]'
	var s := _state(1, sealed)
	t.eq(s.map.width, 43, "the reported width reaches Bellglass Hollow")
	t.eq(s.map.hollow_gate, {"x": 33, "y": 23, "open": false, "id": "hollow", "quest": "coldlight"}, "hollow gate parsed")
	t.eq(s.blocked, [Vector2i(33, 23), Vector2i(33, 22), Vector2i(36, 21)], "blocked tiles in the hollow are kept; (34, 18) is off the grid")
	t.check(not _state(2, ',"map":{"width":43,"height":29,"hollow_gate":{"x":40,"y":17,"open":true}}').map.has("hollow_gate"), "a hollow gate outside the spur is dropped")
	var ws := WorldState.new()
	ws.apply(s)
	t.check(not ws.hollow_gate_open() and ws.blocked_tiles().has(Grid.HOLLOW_GATE), "a sealed mouth blocks the preview")
	t.check(Grid.find_path(Vector2i(32, 23), Vector2i(37, 23), ws.blocked_tiles()).is_empty(), "no way in while sealed")
	var opened := ',"map":{"width":43,"height":29,"region":"hollow","south_gate":{"x":10,"y":17,"id":"lowmere","quest":"soundings","open":true},"hollow_gate":{"x":33,"y":23,"id":"hollow","quest":"coldlight","open":true}},"blocked":[{"x":33,"y":22}]'
	var events := ws.apply(_state(3, opened))
	t.eq(events.filter(func(e: Dictionary) -> bool: return e.type == "gate_opened").map(func(e: Dictionary) -> String: return e.id), ["hollow"], "only the hollow reports opening")
	t.check(events.any(func(e: Dictionary) -> bool: return e.type == "region_changed" and e.to == "hollow"), "walking in reports the hollow")
	t.check(ws.hollow_gate_open() and ws.south_gate_open() and ws.region() == "hollow", "open, and the region follows the server")
	t.eq(Grid.find_path(Vector2i(32, 23), Vector2i(40, 23), ws.blocked_tiles()).size(), 8, "the preview walks straight in")
	ws.reset()
	ws.apply(_state(4, ',"blocked":[{"x":33,"y":23}]'))
	t.check(not ws.hollow_gate_open(), "on a server without map the listed mouth stays closed")
	var hud := Hud.new()
	t.root.add_child(hud)
	hud.set_region("hollow")
	t.eq(hud.region_name(), "Bellglass Hollow", "HUD names Bellglass Hollow")
	hud.free()
func test_veilfin_seal_rhythm_and_loot() -> void:
	var Encounter := load("res://scripts/ui/encounter.gd")
	var s := _state(1, ',"monsters":[%s,%s]' % [VEIL % ["ready", 10, "true", "swell"], MOTH])
	var ws := WorldState.new()
	ws.apply(s)
	ws.quests = [{"id": "lantern", "title": "A Lantern for the Ridge", "status": "active"}]
	var veil: Dictionary = ws.monsters.veil
	t.check(veil.locked and veil.requires == "lantern" and veil.rhythm == "swell", "DEV-024 keys parsed (%s)" % [veil])
	t.check(not ws.monsters.glimmer.has("rhythm") and not ws.monsters.glimmer.has("requires"), "other creatures carry no rhythm or requirement")
	t.eq(Encounter.locked_hint(veil, ws), "Finish A Lantern for the Ridge to face the Veilfin.", "sealed hint names the quest")
	t.eq(Encounter.locked_hint(ws.monsters.glimmer, ws), "", "an open creature has no hint")
	ws.quests = []
	t.eq(Encounter.locked_hint(veil, ws), "Finish an earlier quest to face the Veilfin.", "unknown quest still explains the seal")
	t.eq(Encounter.rhythm_cue(veil), "Swell: slow pulse every 10 steps", "swell cue")
	var odd := _state(2, ',"monsters":[%s]' % (VEIL % ["ready", 10, "\"yes\"", "storm"]))
	t.check(not odd.monsters[0].has("locked") and not odd.monsters[0].has("rhythm"), "malformed optional keys are dropped")
	# The field guide seals the row and names the loot.
	var guide: Control = Encounter.new()
	t.root.add_child(guide)
	ws.quests = [{"id": "lantern", "title": "A Lantern for the Ridge", "status": "active"}]
	guide.toggle(ws)
	var row: Button = guide.hunts.veil
	t.check(row.disabled and row.text.ends_with("Sealed"), "sealed row is disabled (%s)" % row.text)
	t.check(row.tooltip_text.begins_with("Finish A Lantern") and row.tooltip_text.contains("Veil scale") and row.tooltip_text.contains("Night pearl  1 in 1250"), "tooltip explains the seal and names the loot (%s)" % row.tooltip_text)
	t.check(not guide.hunts.glimmer.disabled and guide.hunts.glimmer.tooltip_text.contains("Glimmer dust"), "other creatures stay open")
	ws.apply(_state(3, ',"monsters":[%s,%s]' % [VEIL % ["ready", 10, "false", "swell"], MOTH]))
	guide.refresh(ws)
	t.check(not guide.hunts.veil.disabled and not guide.hunts.veil.text.ends_with("Sealed"), "unlocked after the lantern quest")
	guide.free()
	for item: String in ["veil_scale", "night_pearl", "peat", "heartwood", "moon_glass"]:
		t.check(Hud.ITEM_NAMES.has(item) and Hud.ITEM_GLYPHS.has(item), "%s is named with an icon" % item)
	t.check(Glyph.KINDS.has("scale") and Glyph.KINDS.has("pearl"), "Veilfin loot icons exist")


func test_veilfin_view_follows_rhythm() -> void:
	var View := load("res://scripts/world/monster_view.gd")
	var v: Node3D = View.new()
	t.root.add_child(v)
	v.setup("veil")
	t.eq(v._wings.size(), 6, "three chained fin segments per side")
	var swell: Dictionary = Protocol.parse(BASE % [1, ',"monsters":[%s]' % (VEIL % ["ready", 10, "false", "swell"])]).state.monsters[0]
	v.refresh(swell, Vector3.ZERO, "")
	var slow: float = v.fin_rate()
	v._process(0.25)
	t.check(v._body.position.y > 0.8, "hovers about a metre up (%.2f)" % v._body.position.y)
	t.check(absf(v.aim_point().y - v.global_position.y - 1.0) < 0.01, "spells aim at the body")
	var rush: Dictionary = swell.duplicate()
	rush.rhythm = "rush"
	v.refresh(rush, Vector3.ZERO, "")
	t.check(v.fin_rate() > slow * 2.0, "a rush beats faster than a swell")
	var fins: Array = v._wings.map(func(w: Node3D) -> float: return w.rotation.z)
	t.check(absf(fins[0] + fins[3]) < 0.001, "fins mirror each other")
	var tip_lift := 0.0
	for i in 40:
		v._process(0.05)
		tip_lift = maxf(tip_lift, absf(v._wings[0].rotation.z + v._wings[1].rotation.z + v._wings[2].rotation.z))
	t.check(tip_lift < 0.7, "fin tips lift gently, never folding upright (%.2f rad)" % tip_lift)
	v.free()


func test_strongbox_state_and_requests() -> void:
	var s := _state(1, ',"bank":{"x":6,"y":5,"items":{"wood":4,"marks":12,"tidebrand":1,"empty":0,"bad":-2},"revision":3}')
	t.eq(s.bank, {"x": 6, "y": 5, "items": {"wood": 4, "marks": 12, "tidebrand": 1}, "revision": 3}, "bank parsed; empty and negative stacks dropped")
	for bad: String in [',"bank":{"x":99,"y":5,"items":{},"revision":1}', ',"bank":{"x":6,"y":5,"items":{},"revision":-1}', ',"bank":{"x":6,"y":5,"items":{}}', ',"bank":"vault"']:
		t.check(not Protocol.parse(BASE % [2, bad]).state.has("bank"), "malformed bank ignored: %s" % bad)
	t.eq(Protocol.encode_bank("deposit", "wood", 4, 3), '{"type":"deposit","id":"wood","count":4,"revision":3}', "deposit encoding")
	t.eq(Protocol.encode_deposit_all(3), '{"type":"deposit_all","revision":3}', "deposit-all encoding")
	var net := NetClient.new()
	t.check(not net.send_bank("steal", "wood", 1, 3) and not net.send_bank("deposit", "wood", 0, 3) and not net.send_bank("withdraw", "wood", 10000, 3) and not net.send_bank("deposit", "", 1, 3) and not net.send_bank("deposit", "wood", 1, -1), "malformed transfers never leave the client")
	net.free()
	var ws := WorldState.new()
	ws.apply(s)
	t.eq(ws.bank_tile(), Vector2i(6, 5), "bank tile")
	t.check(not ws.at_bank(), "Fern is not at the strongbox")
	var moved: Dictionary = Protocol.parse(BASE.replace('"x":10,"y":8', '"x":6,"y":5') % [2, ',"bank":{"x":6,"y":5,"items":{"wood":4,"marks":12,"tidebrand":1},"revision":3}']).state
	ws.apply(moved)
	t.check(ws.at_bank(), "standing idle on the tile")
	moved.tick = 3
	moved.inventory = {"fish": 2}
	moved.bank = {"x": 6, "y": 5, "items": {"wood": 4}, "revision": 4}
	var kinds := ws.apply(moved).map(func(e: Dictionary) -> String: return e.type)
	t.check(kinds.has("bank_changed") and kinds.has("inventory_banked") and not kinds.has("inventory_changed"), "a withdrawal is reported as moved, not earned (%s)" % [kinds])
	ws.apply(_state(4, ''))
	t.eq(ws.bank.revision, 4, "bank kept when a snapshot omits it")
	ws.reset()
	t.check(ws.bank.is_empty() and ws.bank_tile() == Vector2i(-1, -1), "reset clears the bank")


func test_strongbox_panel() -> void:
	var panel := BankPanel.new()
	t.root.add_child(panel)
	var sent: Array = []
	panel.transfer_requested.connect(func(kind: String, id: String, count: int, rev: int) -> void: sent.append([kind, id, count, rev]))
	panel.deposit_all_requested.connect(func(rev: int) -> void: sent.append(["all", rev]))
	var bank := {"x": 6, "y": 5, "items": {"wood": 3}, "revision": 7}
	panel.open(bank, {"fish": 12, "marks": 0}, false)
	var deposit_fish: Button = panel.find_child("deposit_fish", true, false)
	t.check(deposit_fish != null and panel.find_child("withdraw_wood", true, false) != null, "both sides list their items")
	t.check(panel.find_child("deposit_marks", true, false) == null, "empty stacks are not shown")
	t.check(deposit_fish.disabled and (panel.find_child("DepositAll", true, false) as Button).disabled, "away from the strongbox nothing can be moved")
	t.check((panel.find_child("Note", true, false) as Label).text.contains("Stand at"), "and the panel says why")
	deposit_fish.pressed.emit()
	t.eq(sent.size(), 0, "a disabled click sends nothing")
	panel.refresh(bank, {"fish": 12}, true)
	(panel.find_child("Amount5", true, false) as Button).pressed.emit()
	deposit_fish.pressed.emit()
	deposit_fish.pressed.emit()   # a double click while the first is in flight
	t.eq(sent, [["deposit", "fish", 5, 7]], "one request with the chosen amount and the current revision")
	t.check(deposit_fish.disabled and panel.pending, "controls wait for the server's answer")
	panel.refresh(bank, {"fish": 12}, true)
	t.check(panel.pending, "an unchanged revision is not an answer")
	bank = {"x": 6, "y": 5, "items": {"wood": 3, "fish": 5}, "revision": 8}
	panel.refresh(bank, {"fish": 7}, true)
	t.check(not panel.pending and not (panel.find_child("deposit_fish", true, false) as Button).disabled, "a newer revision frees the controls")
	(panel.find_child("AmountAll", true, false) as Button).pressed.emit()
	(panel.find_child("withdraw_wood", true, false) as Button).pressed.emit()
	t.eq(sent[-1], ["withdraw", "wood", 3, 8], "All withdraws the whole stack")
	panel._process(BankPanel.PENDING_SECONDS + 0.1)
	t.check(not panel.pending, "an answer that never comes does not lock the strongbox")
	(panel.find_child("DepositAll", true, false) as Button).pressed.emit()
	t.eq(sent[-1], ["all", 8], "deposit the whole satchel")
	t.eq(panel.count_for(20000), 9999 if panel.amount == 0 else panel.amount, "a single move never exceeds 9999")
	panel.refresh({}, {}, false)
	t.check(not panel.visible, "a server without a bank closes the panel")
	panel.free()


const XCH := ',"exchange":{"token":"tok123","phase":"%s","partner":"Wren","revision":%d,"expires_tick":%d,"mine":{"id":"%s","count":%d,"confirmed":%s},"theirs":{"id":"%s","count":%d,"confirmed":%s}}'


func _xch(phase: String, rev: int, mine: Array, theirs: Array, expires := 300) -> String:
	return XCH % [phase, rev, expires, mine[0], mine[1], mine[2], theirs[0], theirs[1], theirs[2]]


func _inv(tick: int, inventory: String, extra: String) -> Dictionary:
	var r := Protocol.parse((BASE % [tick, extra]).replace('"inventory":{}', '"inventory":' + inventory))
	t.check(r.ok, "state %d parses" % tick)
	return r.state


func test_exchange_state_and_requests() -> void:
	var s := _state(1, _xch("editing", 2, ["wood", 2, "true"], ["ore", 3, "false"]))
	t.eq(s.exchange, {"token": "tok123", "phase": "editing", "partner": "Wren", "revision": 2, "expires_tick": 300,
		"mine": {"id": "wood", "count": 2, "confirmed": true}, "theirs": {"id": "ore", "count": 3, "confirmed": false}}, "exchange parsed")
	t.eq(_state(2, _xch("incoming", 0, ["", 0, "false"], ["", 0, "false"])).exchange.mine, {"id": "", "count": 0, "confirmed": false}, "empty offers are id \"\" and count 0")
	for bad: String in [_xch("haggling", 0, ["", 0, "false"], ["", 0, "false"]), _xch("editing", -1, ["", 0, "false"], ["", 0, "false"]),
			_xch("editing", 0, ["wood", 0, "false"], ["", 0, "false"]), _xch("editing", 0, ["", 4, "false"], ["", 0, "false"]),
			_xch("editing", 0, ["wood", 10000, "false"], ["", 0, "false"]), _xch("editing", 0, ["", 0, "false"], ["", 0, "false"]).replace('"Wren"', '"9 bad"'),
			_xch("editing", 0, ["", 0, "false"], ["", 0, "false"]).replace('"tok123"', '""'), ',"exchange":"open"']:
		t.check(not Protocol.parse(BASE % [3, bad]).state.has("exchange"), "malformed exchange ignored: %s" % bad)
	t.eq(_state(4, ',"exchange_receipt":"tok123"').exchange_receipt, "tok123", "receipt parsed")
	t.eq(Protocol.encode_exchange_invite("Wren"), '{"type":"exchange_invite","name":"Wren"}', "invite encoding")
	t.eq(Protocol.encode_exchange_token("exchange_join", "tok123"), '{"type":"exchange_join","token":"tok123"}', "join encoding")
	t.eq(Protocol.encode_exchange_offer("tok123", 2, "wood", 5), '{"type":"exchange_offer","token":"tok123","revision":2,"id":"wood","count":5}', "offer encoding")
	t.eq(Protocol.encode_exchange_confirm("tok123", 2), '{"type":"exchange_confirm","token":"tok123","revision":2}', "confirm encoding")
	var net := NetClient.new()
	t.check(not net.send_exchange_invite("9 bad") and not net.send_exchange("exchange_steal", "tok") and not net.send_exchange("exchange_join", "")
		and not net.send_exchange_offer("tok", -1, "wood", 1) and not net.send_exchange_offer("tok", 0, "wood", 0) and not net.send_exchange_offer("tok", 0, "", 1)
		and not net.send_exchange_confirm("tok", -1) and not net.send_exchange_confirm("x".repeat(65), 0), "malformed exchange requests never leave the client")
	net.free()


func test_exchange_events() -> void:
	var ws := WorldState.new()
	ws.apply(_inv(1, '{"wood":5}', ''))
	var ev := ws.apply(_inv(2, '{"wood":5}', _xch("incoming", 0, ["", 0, "false"], ["", 0, "false"])))
	t.check(ev.has({"type": "exchange_opened", "phase": "incoming", "partner": "Wren"}), "an invitation is reported")
	ev = ws.apply(_inv(3, '{"wood":5}', _xch("editing", 0, ["", 0, "false"], ["", 0, "false"])))
	t.check(ev.has({"type": "exchange_joined", "partner": "Wren"}), "accepting opens the editor")
	ev = ws.apply(_inv(4, '{"wood":5}', _xch("editing", 1, ["", 0, "false"], ["ore", 3, "false"])))
	t.check(ev.has({"type": "exchange_partner_changed", "offer": {"id": "ore", "count": 3, "confirmed": false}}), "the partner's offer change is reported")
	ws.apply(_inv(5, '{"wood":5}', _xch("editing", 2, ["wood", 2, "true"], ["ore", 3, "true"])))
	ev = ws.apply(_inv(6, '{"wood":3,"ore":3}', ',"exchange_receipt":"tok123"'))
	var kinds := ev.map(func(e: Dictionary) -> String: return e.type)
	t.check(ev.has({"type": "exchange_closed", "partner": "Wren", "settled": true, "gave": {"id": "wood", "count": 2, "confirmed": true}, "got": {"id": "ore", "count": 3, "confirmed": true}}), "a receipt for the token means it settled")
	t.check(kinds.has("inventory_traded") and not kinds.has("inventory_changed"), "traded items are not reported as earned (%s)" % [kinds])
	t.check(ws.exchange.is_empty() and ws.exchange_receipt == "tok123", "the offer ends and the receipt is kept")
	ws.apply(_inv(7, '{"wood":3,"ore":3}', _xch("incoming", 0, ["", 0, "false"], ["", 0, "false"]).replace("tok123", "tok456")))
	ev = ws.apply(_inv(8, '{"wood":3,"ore":3}', ''))
	t.check(ev.has({"type": "exchange_closed", "partner": "Wren", "settled": false, "gave": {"id": "", "count": 0, "confirmed": false}, "got": {"id": "", "count": 0, "confirmed": false}}), "a disappearance without a matching receipt is a cancellation")
	ws.reset()
	t.check(ws.exchange.is_empty() and ws.exchange_receipt == "", "reset clears the exchange")


func test_exchange_panel() -> void:
	var panel := ExchangePanel.new()
	t.root.add_child(panel)
	var sent: Array = []
	panel.join_requested.connect(func(tok: String) -> void: sent.append(["join", tok]))
	panel.cancel_requested.connect(func(tok: String) -> void: sent.append(["cancel", tok]))
	panel.offer_requested.connect(func(tok: String, rev: int, id: String, n: int) -> void: sent.append(["offer", tok, rev, id, n]))
	panel.confirm_requested.connect(func(tok: String, rev: int) -> void: sent.append(["confirm", tok, rev]))
	var x := {"token": "tok123", "phase": "incoming", "partner": "Wren", "revision": 0, "expires_tick": 80,
		"mine": {"id": "", "count": 0, "confirmed": false}, "theirs": {"id": "", "count": 0, "confirmed": false}}
	var inv := {"wood": 12, "reed_staff": 1, "badge": 1, "ore": 2}
	panel.refresh(x, inv, 0)
	var accept: Button = panel.find_child("Accept", true, false)
	t.check(panel.visible and accept.visible and not (panel.find_child("Editor", true, false) as Control).visible, "an invitation shows Accept, not the editor")
	t.check((panel.find_child("Prompt", true, false) as Label).text.contains("Wren") and (panel.find_child("Clock", true, false) as Label).text == "20 s", "names the partner and the 20 s left")
	t.check(not (panel.find_child("Prompt", true, false) as Label).text.contains("tok"), "the token is never shown")
	accept.pressed.emit()
	accept.pressed.emit()
	t.eq(sent, [["join", "tok123"]], "one accept while it is in flight")
	x.phase = "editing"
	x.expires_tick = 240
	panel.refresh(x, inv, 0)
	t.check(not panel.pending and (panel.find_child("Editor", true, false) as Control).visible, "the editor opens")
	var confirm: Button = panel.find_child("Confirm", true, false)
	t.check(confirm.disabled, "nothing to confirm before both offer")
	t.check((panel.find_child("offer_reed_staff", true, false) as Button).disabled and (panel.find_child("offer_badge", true, false) as Button).disabled, "equipment cannot be offered")
	t.check((panel.find_child("offer_badge", true, false) as Button).tooltip_text.contains("Equipment"), "and the reason is given")
	(panel.find_child("Amount10", true, false) as Button).pressed.emit()
	(panel.find_child("offer_wood", true, false) as Button).pressed.emit()
	t.eq(sent[-1], ["offer", "tok123", 0, "wood", 10], "an offer of the chosen amount at the current revision")
	x.revision = 1
	x.mine = {"id": "wood", "count": 10, "confirmed": false}
	panel.refresh(x, inv, 10)
	t.check(not panel.pending and confirm.disabled, "still waiting for the partner's offer")
	x.revision = 2
	x.theirs = {"id": "ore", "count": 3, "confirmed": false}
	panel.refresh(x, inv, 12)
	t.check(panel.lock_left > 0.0 and confirm.disabled, "the partner's change locks Confirm for a moment")
	t.check((panel.find_child("offer_ore", true, false) as Button).disabled, "the partner's item cannot be offered back")
	t.check((panel.find_child("Note", true, false) as Label).text.contains("changed their offer"), "and the change is called out")
	panel._process(ExchangePanel.SWAP_LOCK + 0.1)
	t.check(not confirm.disabled and confirm.tooltip_text.contains("10 Alder logs") and confirm.tooltip_text.contains("3 Russet ore"), "then Confirm states exactly what moves (%s)" % confirm.tooltip_text)
	confirm.pressed.emit()
	t.eq(sent[-1], ["confirm", "tok123", 2], "confirm names the revision both offers were seen at")
	panel.release("Review the latest offers.")
	t.check(not panel.pending and (panel.find_child("Note", true, false) as Label).text == "Review the latest offers.", "a refusal frees the controls and says why")
	x.mine.confirmed = true
	panel.refresh(x, inv, 14)
	t.check(confirm.disabled and confirm.text == "Confirmed", "a confirmed side waits for the partner")
	(panel.find_child("Cancel", true, false) as Button).pressed.emit()
	t.eq(sent[-1], ["cancel", "tok123"], "cancel is always available")
	panel.refresh({}, inv, 15)
	t.check(not panel.visible, "the panel closes when the offer ends")
	t.eq(ExchangePanel.describe({"id": "marks", "count": 7}), "7 Marks", "exact quantities and names")
	panel.free()


const SHOP := ',"clothier":{"x":12,"y":4,"name":"Iven Pell","options":[{"id":"home","name":"Village colours","price":0,"owned":true},{"id":"kingfisher","name":"Kingfisher blue","price":0,"requires":"colours","owned":%s},{"id":"madder","name":"Madder red","price":5,"owned":%s},{"id":"saffron","name":"Saffron gold","price":9,"owned":false},{"id":"","name":"x","price":1,"owned":false},{"id":"madder","name":"dup","price":1,"owned":false},{"id":"bad","name":"Bad","price":-3,"owned":false}]}'


func test_clothier_state() -> void:
	var s := _state(1, (SHOP % ["false", "false"]) + ',"exchanges_enabled":true')
	t.eq(s.clothier.name, "Iven Pell", "clothier parsed")
	t.eq(s.clothier.options.map(func(o: Dictionary) -> String: return o.id), ["home", "kingfisher", "madder", "saffron"], "blank, duplicate and negative-price rows dropped, order kept")
	t.eq(s.clothier.options[1], {"id": "kingfisher", "name": "Kingfisher blue", "price": 0, "owned": false, "requires": "colours"}, "requirement kept")
	t.check(s.exchanges_enabled, "exchange flag parsed")
	for bad: String in [',"clothier":{"x":99,"y":4,"name":"I","options":[{"id":"home","name":"H","price":0,"owned":true}]}', ',"clothier":{"x":12,"y":4,"name":"I","options":[]}', ',"clothier":"window"']:
		t.check(not Protocol.parse(BASE % [2, bad]).state.has("clothier"), "malformed clothier ignored: %s" % bad)
	var dyed: Dictionary = Protocol.parse(BASE.replace('"action":"idle"},{"name":"Wren"', '"action":"idle","dye":"madder"},{"name":"Wren"') % [3, ""]).state
	t.eq(dyed.players[0].dye, "madder", "players[].dye parsed")
	var ws := WorldState.new()
	ws.apply(s)
	t.eq(ws.clothier_tile(), Vector2i(12, 4), "clothier tile")
	t.check(ws.exchanges_enabled and not ws.at_clothier(), "Fern is not at the window")
	t.eq(ws.local_player().dye, "home", "no dye sent means the villager's own colours")
	var next: Dictionary = Protocol.parse((BASE.replace('"x":10,"y":8,"action":"idle"', '"x":12,"y":4,"action":"idle","dye":"madder"') % [2, SHOP % ["false", "true"]])).state
	var ev := ws.apply(next)
	t.check(ws.at_clothier(), "idle at the window")
	t.check(ev.has({"type": "dye_unlocked", "id": "madder", "name": "Madder red"}), "a purchase is reported as an unlock")
	t.check(ev.has({"type": "dye_changed", "id": "madder"}), "a change of colour is reported")
	ws.reset()
	t.check(ws.clothier.is_empty() and not ws.exchanges_enabled, "reset clears the clothier and the flag")
	t.eq(Protocol.encode_id_intent("buy_dye", "madder"), '{"type":"buy_dye","id":"madder"}', "buy encoding")
	var net := NetClient.new()
	t.check(not net.send_intent("dye_everything", "madder"), "unknown intents never leave the client")
	net.free()


func test_clothier_panel() -> void:
	var titles := {"colours": "A Colour for the Crossing"}
	var shop: Dictionary = Protocol.parse(BASE % [1, SHOP % ["false", "false"]]).state.clothier
	var o := {}
	for row: Dictionary in shop.options:
		o[row.id] = row
	t.eq(ClothierPanel.choice(o.home, 0, "home", true, titles).text, "Wearing", "the colour worn says so")
	t.eq(ClothierPanel.choice(o.kingfisher, 50, "home", true, titles).why, "Finish A Colour for the Crossing to unlock Kingfisher blue", "the quest is named before anything is tried")
	t.eq(ClothierPanel.choice(o.madder, 3, "home", true, titles).why, "You need 5 marks in your satchel (you have 3)", "the price is explained")
	t.eq(ClothierPanel.choice(o.madder, 9, "home", false, titles).why, "Stand at the window to buy", "buying needs the window")
	t.eq(ClothierPanel.choice(o.madder, 9, "home", true, titles), {"action": "buy", "text": "Buy (5 marks)", "why": ""}, "ready to buy")
	var panel := ClothierPanel.new()
	t.root.add_child(panel)
	var sent: Array = []
	panel.buy_requested.connect(func(id: String) -> void: sent.append(["buy", id]))
	panel.wear_requested.connect(func(id: String) -> void: sent.append(["wear", id]))
	panel.open(shop, 6, "home", true, titles)
	var buy: Button = panel.find_child("Colour_madder", true, false).get_node("Action")
	var saffron: Button = panel.find_child("Colour_saffron", true, false).get_node("Action")
	t.check(not buy.disabled and saffron.disabled and saffron.tooltip_text.contains("9 marks"), "affordable colours can be bought, dearer ones explain why")
	t.check((panel.find_child("Intro", true, false) as Label).text.contains("for good"), "the dye book explains a purchase is permanent before it is made")
	buy.pressed.emit()
	buy.pressed.emit()
	t.eq(sent, [["buy", "madder"]], "one request while it is in flight")
	var owned: Dictionary = Protocol.parse(BASE % [2, SHOP % ["false", "true"]]).state.clothier
	panel.refresh(owned, 1, "home", true, titles)
	t.check(not panel.pending and buy.text == "Wear" and not buy.disabled, "an owned colour can be worn for free")
	buy.pressed.emit()
	t.eq(sent[-1], ["wear", "madder"], "wear request")
	panel.release("Stand at Iven's window on the east cottage.")
	t.check((panel.find_child("Note", true, false) as Label).text.begins_with("Stand at Iven"), "a refusal is shown")
	panel.refresh(owned, 1, "madder", true, titles)
	t.check(buy.disabled and buy.text == "Wearing", "the worn colour cannot be re-worn")
	var home: Button = panel.find_child("Colour_home", true, false).get_node("Action")
	t.check(not home.disabled and home.text == "Wear", "changing back to the villager's own colours is free")
	panel.refresh({}, 0, "home", false, {})
	t.check(not panel.visible, "a server without a clothier closes the dye book")
	panel.free()


const WEAVER := '{"id":"weaver","name":"Cairnweaver","x":41,"y":23,"phase":"%s","hp":60,"max_hp":60,"player_hp":20,"player_max_hp":20,"pulse_in":%d,"pulse_steps":%d,"guard_steps":4,"rest_ms":0,"xp":65,"damage":8,"recovery":0,"common":"chitin","rare":"star_opal","rare_one_in":625,"requires":"coldlight","locked":false,"rhythm":"%s","opponent":"Fern"%s}'


func test_cairnweaver_rhythm_chain_and_loot() -> void:
	var Encounter := load("res://scripts/ui/encounter.gd")
	var s := _state(1, ',"monsters":[%s]' % (WEAVER % ["duel", 9, 12, "toll", ""]))
	var weaver: Dictionary = s.monsters[0]
	t.check(weaver.id == "weaver" and weaver.rhythm == "toll" and not weaver.has("ward_chain"), "the Cairnweaver parses; a zero chain is omitted (%s)" % [weaver])
	t.eq(Encounter.rhythm_cue(weaver), "Toll: deep pulse every 12 steps", "toll cue")
	t.eq(Encounter.chain_cue(weaver), "Chain 0/3", "an empty chain still shows for the Cairnweaver")
	var echo: Dictionary = _state(2, ',"monsters":[%s]' % (WEAVER % ["duel", 3, 7, "echo", ',"ward_chain":2'])).monsters[0]
	t.eq([Encounter.rhythm_cue(echo), Encounter.chain_cue(echo)], ["Echo: answering pulse every 7 steps", "Chain 2/3"], "echo and a two-link chain")
	var after: Dictionary = _state(3, ',"monsters":[%s]' % (WEAVER % ["duel", 5, 6, "aftertone", ',"ward_chain":3'])).monsters[0]
	t.eq([Encounter.rhythm_cue(after), Encounter.chain_cue(after)], ["Aftertone: quick pulse every 6 steps", "Chain full"], "aftertone and a full chain")
	for bad: String in [',"ward_chain":4', ',"ward_chain":-1', ',"ward_chain":"3"', ',"ward_chain":1.5']:
		t.check(not _state(4, ',"monsters":[%s]' % (WEAVER % ["duel", 5, 6, "aftertone", bad])).monsters[0].has("ward_chain"), "a malformed chain is dropped (%s)" % bad)
	t.eq(Encounter.chain_cue(_state(5, ',"monsters":[%s]' % MOTH).monsters[0]), "", "other creatures show no chain")
	# The duel strip names the beat and the chain, and marks the counter on Quick.
	var ws := WorldState.new()
	ws.apply(_state(6, ',"monsters":[%s]' % (WEAVER % ["duel", 5, 6, "aftertone", ',"ward_chain":3'])))
	ws.you = "Fern"
	ws.players = {"Fern": {"name": "Fern", "x": 40, "y": 23, "action": "idle", "monster_id": "weaver"}}
	var strip: Control = Encounter.new()
	t.root.add_child(strip)
	strip.refresh(ws)
	t.check(strip.visible and strip._timing.text.contains("Aftertone") and strip._timing.text.contains("Chain full"), "the strip reads the beat and the chain (%s)" % strip._timing.text)
	t.eq(strip.buttons.quick.text, "1  Quick +6", "a full chain marks the counter on Quick")
	ws.players = {}   # the fixture villager is not a full snapshot row
	ws.apply(_state(7, ',"monsters":[%s]' % (WEAVER % ["duel", 9, 12, "toll", ',"ward_chain":1'])))
	ws.players = {"Fern": {"name": "Fern", "x": 40, "y": 23, "action": "idle", "monster_id": "weaver"}}
	strip.refresh(ws)
	t.eq(strip.buttons.quick.text, "1  Quick", "and clears once it is spent or broken")
	# DEV-033: under a chime mantle, the last two steps before a pulse are named.
	ws.players = {}
	ws.apply(_state(8, ',"monsters":[%s]' % (WEAVER % ["duel", 2, 12, "toll", ""])))
	ws.players = {"Fern": {"name": "Fern", "x": 40, "y": 23, "action": "idle", "monster_id": "weaver", "gear": {"cape": "wake_cape"}}}
	strip.refresh(ws)
	t.check(strip._timing.text.contains("Incoming pulse") and not strip._timing.text.contains("Late ward"), "two steps out under a wake cape: no late-ward cue")
	ws.players = {"Fern": {"name": "Fern", "x": 40, "y": 23, "action": "idle", "monster_id": "weaver", "gear": {"cape": "chime_mantle"}}}
	strip.refresh(ws)
	t.check(strip._timing.text.contains("Late ward mends 2"), "the strip names the late Ward (%s)" % strip._timing.text)
	# DEV-034: Rainchord staff notes, and the third Spark marked on its button.
	for bad: String in [',"rain_notes":3', ',"rain_notes":-1', ',"rain_notes":"2"', ',"rain_notes":1.5']:
		t.check(not _state(9, ',"monsters":[%s]' % (WEAVER % ["duel", 9, 12, "toll", bad])).monsters[0].has("rain_notes"), "a malformed note count is dropped (%s)" % bad)
	ws.players = {}
	ws.apply(_state(10, ',"monsters":[%s]' % (WEAVER % ["duel", 9, 12, "toll", ',"rain_notes":1'])))
	ws.players = {"Fern": {"name": "Fern", "x": 40, "y": 23, "action": "idle", "monster_id": "weaver", "gear": {"hand": "rain_staff"}}}
	strip.refresh(ws)
	t.check(ws.monsters.weaver.rain_notes == 1 and strip._timing.text.contains("Rain notes 1/2") and strip.buttons.spark.text == "4  Spark", "one note held (%s)" % strip._timing.text)
	ws.players = {}
	ws.apply(_state(11, ',"monsters":[%s]' % (WEAVER % ["duel", 9, 12, "toll", ',"rain_notes":2'])))
	ws.players = {"Fern": {"name": "Fern", "x": 40, "y": 23, "action": "idle", "monster_id": "weaver", "gear": {"hand": "rain_staff"}}}
	strip.refresh(ws)
	t.check(strip._timing.text.contains("Next Spark +6") and strip.buttons.spark.text == "4  Spark +6", "two notes mark the third Spark (%s)" % strip.buttons.spark.text)
	ws.players = {}
	ws.apply(_state(12, ',"monsters":[%s]' % (WEAVER % ["duel", 9, 12, "toll", ""])))
	ws.players = {"Fern": {"name": "Fern", "x": 40, "y": 23, "action": "idle", "monster_id": "weaver", "gear": {"hand": "rain_staff"}}}
	strip.refresh(ws)
	t.check(strip._timing.text.contains("Rain notes 0/2") and strip.buttons.spark.text == "4  Spark", "spent, the count starts again")
	strip.free()
	for item: String in ["chitin", "star_opal"]:
		t.check(Hud.ITEM_NAMES.has(item) and Hud.ITEM_GLYPHS.has(item) and Hud.TIER_TINTS.has(item), "%s is named with a tinted icon" % item)
	t.eq([Hud.ITEM_NAMES.chitin, Hud.ITEM_NAMES.star_opal], ["Bellglass chitin", "Star opal"], "loot names")


## Codex review of DEV-034: every cue at once (beat, warning, recovery,
## chain, rain notes, late ward, charged spark) must stay readable on small
## windows without running into the identity card or the minimap column.
func test_crowded_duel_strip_fits_small_windows() -> void:
	var Encounter := load("res://scripts/ui/encounter.gd")
	var ws := WorldState.new()
	ws.apply(_state(13, ',"monsters":[%s]' % (WEAVER % ["duel", 2, 12, "toll", ',"ward_chain":2,"rain_notes":2,"charged":true'])))
	ws.monsters.weaver.recovery = 1
	ws.you = "Fern"
	ws.players = {"Fern": {"name": "Fern", "x": 40, "y": 23, "action": "idle", "monster_id": "weaver", "gear": {"hand": "rain_staff", "cape": "chime_mantle"}}}
	for res: Vector2i in [Vector2i(1024, 600), Vector2i(1280, 720), Vector2i(1280, 1024), Vector2i(1600, 900), Vector2i(2560, 1080)]:
		t.root.size = res
		var hud := Hud.new()
		t.root.add_child(hud)
		var strip: Control = Encounter.new()
		hud._root.add_child(strip)
		await t.process_frame
		strip.refresh(ws)
		await t.process_frame
		await t.process_frame
		var text: String = strip._timing.text
		for cue: String in ["Toll", "Ward", "Recovery 1", "Chain 2/3", "Next Spark +6", "Late ward mends 2", "Spark charged"]:
			t.check(text.contains(cue), "%s is named at %s" % [cue, res])
		t.check(strip._timing.get_visible_line_count() == strip._timing.get_line_count(), "every cue line shows at %s (%d of %d)" % [res, strip._timing.get_visible_line_count(), strip._timing.get_line_count()])
		var box: Rect2 = strip.get_global_rect()
		t.check(Rect2(Vector2.ZERO, hud._root.size).encloses(box), "the strip is on screen at %s (%s)" % [res, box])
		for name: String in ["Identity", "RightColumn"]:
			var other: Rect2 = (hud._root.get_node(name) as Control).get_global_rect()
			t.check(not box.intersects(other), "the strip clears %s at %s (%s / %s)" % [name, res, box, other])
		t.check(box.size.x <= 560.0, "the strip stays compact at %s (%.0f wide)" % [res, box.size.x])
		var spark: Button = strip.buttons.spark
		var need := spark.get_theme_font("font").get_string_size(spark.text, HORIZONTAL_ALIGNMENT_LEFT, -1, spark.get_theme_font_size("font_size")).x
		t.check(spark.text == "4  Spark +6" and need <= spark.size.x, "Spark +6 is not cut off at %s" % res)
		hud.free()
		await t.process_frame
	t.root.size = Vector2i(1600, 900)


func test_cairnweaver_view() -> void:
	var View := load("res://scripts/world/monster_view.gd")
	var v: Node3D = View.new()
	t.root.add_child(v)
	v.setup("weaver")
	t.check(v._body.get_node_or_null("Bell") != null, "a bell carapace")
	t.eq([v._legs.size(), v._knees.size(), v._chain_lights.size()], [6, 6, 3], "six jointed legs and three chain lights")
	var bell: ArrayMesh = v.bell_mesh()
	var box := bell.get_aabb()
	t.check(box.size.x > 1.1 and box.size.x < 1.35 and box.size.y > 0.6, "about 1.2 m across (%s)" % box)
	# Your review: the shell was wound inside out, so its normals faced in and the
	# inner glow lit the outside. Outer rows must face out, and front faces with them.
	var arrays := bell.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var inward := 0
	var outer := 0
	for i in verts.size():
		if uvs[i].y > 0.1 and uvs[i].y < 0.99:
			outer += 1
			if normals[i].dot(Vector3(verts[i].x, 0, verts[i].z).normalized()) <= 0.0:
				inward += 1
	t.check(outer > 200 and inward == 0, "every outer shell normal faces out (%d of %d inward)" % [inward, outer])
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var back := 0
	var faces := 0
	for k in range(0, index.size(), 3):
		var p0 := verts[index[k]]
		var p1 := verts[index[k + 1]]
		var p2 := verts[index[k + 2]]
		if uvs[index[k]].y > 0.1 and uvs[index[k]].y < 0.99 and uvs[index[k + 2]].y < 0.99 and uvs[index[k + 1]].y < 0.99:
			var mid := (p0 + p1 + p2) / 3.0
			var out := Vector3(mid.x, 0, mid.z).normalized()
			faces += 1
			if (p1 - p0).cross(p2 - p0).dot(out) > 0.0:   # counter-clockwise from outside: a back face in Godot
				back += 1
	t.check(faces > 200 and back == 0, "outer triangles are front faces from outside, so FRONT_FACING marks the outside (%d of %d back)" % [back, faces])
	# Your review: the ribs lit 93% of the carapace. Now thin ribs, a band and the lip glow on dark glass.
	var share: float = View.bell_lit_share()
	t.check(share > 0.08 and share < 0.3, "glowing accents cover %.0f%% of the bell" % (share * 100.0))
	var code: String = v._bell_material.shader.code
	t.check(code.contains("RIB_EDGE = vec2(%.3f, %.3f)" % [View.RIB_EDGE.x, View.RIB_EDGE.y]) and code.contains("smoothstep(RIB_EDGE.x, RIB_EDGE.y"), "the shader draws the ribs the share measures")
	t.check(View.SHELL_CROWN.get_luminance() < 0.25 and View.SHELL_LIP.get_luminance() < 0.12, "the glass between them is dark")
	var m: Dictionary = Protocol.parse(BASE % [1, ',"monsters":[%s]' % (WEAVER % ["duel", 9, 12, "toll", ',"ward_chain":2'])]).state.monsters[0]
	v.refresh(m, Vector3(40, 0, 23), "")
	v._process(0.2)
	t.check(v._body.position.y > 0.85 and v._body.position.y < 1.1, "carried about a metre up (%.2f)" % v._body.position.y)
	t.check(absf(v.aim_point().y - v.global_position.y - 1.15) < 0.01, "spells aim at the bell")
	var lit: Array = v._chain_lights.map(func(c: MeshInstance3D) -> bool: return c.material_override == v._chain_on)
	t.eq(lit, [true, true, false], "two links lit")
	var toll_rate: float = v.weave_rate()
	var toll_tint: Vector3 = v._bell_material.get_shader_parameter("tint")
	m.rhythm = "aftertone"
	m.pulse_in = 8
	v.refresh(m, Vector3(40, 0, 23), "")
	t.check(v.weave_rate() > toll_rate * 2.5, "the aftertone shivers faster than the toll rocks")
	t.check((v._bell_material.get_shader_parameter("tint") as Vector3).distance_to(toll_tint) > 0.2, "each beat has its own light")
	m.pulse_in = 3
	v.refresh(m, Vector3(40, 0, 23), "")
	t.eq(v._bell_material.get_shader_parameter("tint"), Vector3(Color("ff9231").r, Color("ff9231").g, Color("ff9231").b), "the warning glows like every creature's")
	m.phase = "ready"
	v.refresh(m, Vector3.ZERO, "")
	t.check(v._chain_lights.all(func(c: MeshInstance3D) -> bool: return c.material_override == v._chain_off), "out of a duel the chain is dark")
	var feet := 0
	v._process(0.1)
	for knee: Node3D in v._knees:
		var foot := knee.global_transform * Vector3(0.28, -1.12, 0)
		if absf(foot.y - v.global_position.y) < 0.15:
			feet += 1
	t.eq(feet, 6, "every foot rests near the floor")
	v.free()
