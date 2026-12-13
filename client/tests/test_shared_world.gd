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
