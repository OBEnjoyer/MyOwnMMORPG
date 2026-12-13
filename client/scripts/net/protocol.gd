class_name Protocol
extends RefCounted
## Encodes client intents and validates server messages for protocol v1.
## The server is authoritative: parsing only normalises and rejects malformed
## data, it never invents state.

const VERSION := 1
const WEATHERS := ["clear", "cloudy", "rain", "mist"]
const CHAT_MAX := 160
const GEAR_SLOTS := ["hand", "trinket", "head", "body", "cape", "amulet", "shield", "gloves", "boots"]
const ACTIONS := ["idle", "walk", "gather", "fish", "forage", "craft", "duel", "equip", "unequip"]
const NODE_KINDS := ["tree", "rock"]
const REGIONS := ["bellwater", "bracken", "starwell", "lowmere", "hollow", "larkcross"]
const MAX_OTHER_MERCHANTS := 4
const MONSTER_IDS := ["glimmer", "mire", "veil", "weaver", "racehob"]
const QUEST_STATUSES := ["locked", "available", "active", "complete"]
const MAX_TEXT := 400
const MAX_MESSAGE_BYTES := 65536
const MAX_ENTITIES := 512
const ACCOUNT_WORLD := "bellwater_1"
const PASSWORD_MIN := 15
const PASSWORD_MAX := 128

static var _name_re: RegEx


static func is_valid_name(player_name: String) -> bool:
	if _name_re == null:
		_name_re = RegEx.new()
		_name_re.compile("^[A-Za-z][A-Za-z0-9_]{0,15}$")
	return _name_re.search(player_name) != null


static func encode_hello(player_name: String) -> String:
	return _encode({"type": "hello", "name": player_name})


static func encode_step(step: Vector2i) -> String:
	return _encode({"type": "step", "dx": step.x, "dy": step.y})


static func encode_run(enabled: bool) -> String:
	return _encode({"type": "run", "enabled": enabled})


## DEV-021 chat: channel local|global, one plain line of 1-160 characters.
static func encode_chat(channel: String, text: String) -> String:
	return _encode({"type": "chat", "channel": channel, "text": text})


## DEV-021 friends: kind friend_add|friend_remove with a display name.
static func encode_friend(kind: String, friend_name: String) -> String:
	return _encode({"type": kind, "name": friend_name})


static func encode_move(tile: Vector2i) -> String:
	return _encode({"type": "move", "x": int(tile.x), "y": int(tile.y)})


static func encode_gather(node_id: String) -> String:
	return _encode({"type": "gather", "id": node_id})


static func encode_guard() -> String:
	return _encode({"type": "guard"})


static func encode_stop() -> String:
	return _encode({"type": "stop"})


## Generic id intent: accept/complete (quests), fish/forage (activities).
static func encode_id_intent(kind: String, id: String) -> String:
	return _encode({"type": kind, "id": id})


## Account pilot probe; the server answers with an availability message.
static func encode_availability() -> String:
	return _encode({"type": "availability"})


## Account sign-in or creation: exactly type, world, username and password.
## Only AccountGate calls this, over a verified WSS socket. The password is
## sent as typed (spaces and case kept) and never stored or logged.
static func encode_credentials(kind: String, world: String, username: String, password: String) -> String:
	return _encode({"type": kind, "world": world, "username": username, "password": password})


## Passwords: 15-128 Unicode characters, not trimmed.
static func is_valid_password(password: String) -> bool:
	return password.length() >= PASSWORD_MIN and password.length() <= PASSWORD_MAX


## Keeps "type" first on the wire (insertion order, no key sorting).
static func _encode(msg: Dictionary) -> String:
	return JSON.stringify(msg, "", false)


## Returns {ok: true, type: "state", state: {...}} or {ok: true, type: "error", ...}
## or {ok: false, reason: String}.
static func parse(text: String) -> Dictionary:
	var decoded := decode(text)
	if not decoded.ok:
		return decoded
	return parse_object(decoded.data)


## A frame's raw JSON object: {ok: true, data: {...}} or {ok: false, reason}.
## NetClient keeps the raw object of the last full state to rebuild motion
## frames, then hands every message to parse_object.
static func decode(text: String) -> Dictionary:
	if text.to_utf8_buffer().size() > MAX_MESSAGE_BYTES:
		return _fail("oversized")
	var json := JSON.new()
	if json.parse(text) != OK:
		return _fail("malformed")
	var data: Variant = json.data
	if typeof(data) != TYPE_DICTIONARY:
		return _fail("not_object")
	return {"ok": true, "data": data}


## DEV-027: asks a server that offers state.motion_supported to send compact
## movement frames (enabled) or full states only (disabled).
static func encode_motion(enabled: bool) -> String:
	return _encode({"type": "motion", "enabled": enabled})


## DEV-027 motion frame {type:"motion", v, you, base, tick, players, world}:
## the previous full state with exactly tick, players and world replaced.
## Returns the rebuilt raw state, or {} when the frame does not continue
## `baseline` (wrong or missing base, a skipped tick, another identity or a
## malformed field). Never merges player entries: the list is replaced whole.
static func rebuild_motion(baseline: Dictionary, frame: Dictionary) -> Dictionary:
	if baseline.get("type") != "state" or frame.get("type") != "motion":
		return {}
	if not _is_integral(frame.get("v")) or int(frame.v) != VERSION:
		return {}
	if typeof(frame.get("you")) != TYPE_STRING or frame.you != baseline.get("you"):
		return {}
	if not _is_integral(frame.get("base")) or not _is_integral(frame.get("tick")) or not _is_integral(baseline.get("tick")):
		return {}
	if int(frame.base) != int(baseline.tick) or int(frame.tick) != int(frame.base) + 1:
		return {}
	var players: Variant = frame.get("players")
	if not players is Array or typeof(frame.get("world")) != TYPE_DICTIONARY:
		return {}
	var full := baseline.duplicate()   # parse_object copies what it keeps, so the baseline stays intact
	full.tick = frame.tick
	full.players = players
	full.world = frame.world
	full.erase("impacts")   # DEV-039: contacts belong to their own full frame only
	full.erase("merchant_receipt")   # a settlement belongs to its own tick only
	return full


## A decoded message object: the same results as parse.
static func parse_object(msg: Dictionary) -> Dictionary:
	var kind: Variant = msg.get("type", "")
	if typeof(kind) != TYPE_STRING:
		return _fail("bad_type")
	match kind:
		"state":
			return _parse_state(msg)
		"chat":
			return _parse_chat(msg)
		"availability":
			return _parse_availability(msg)
		"error":
			return {
				"ok": true,
				"type": "error",
				"code": _as_text(msg.get("code", "unknown"), "unknown"),
				"message": _as_text(msg.get("message", ""), ""),
			}
	return _fail("unknown_type")


## {type:"availability", mode, auth_available, worlds:[{id, name}]}. Only the
## shape is checked here; AccountGate decides whether it may ask for a
## password (it never trusts this message alone; the socket must be verified).
static func _parse_availability(msg: Dictionary) -> Dictionary:
	var worlds: Array = []
	if msg.get("worlds") is Array:
		for w: Variant in (msg.worlds as Array).slice(0, 8):
			if typeof(w) == TYPE_DICTIONARY and typeof(w.get("id")) == TYPE_STRING:
				worlds.append({"id": str(w.id).left(32), "name": _as_text(w.get("name"), str(w.id)).left(40)})
	return {"ok": true, "type": "availability", "mode": _as_text(msg.get("mode"), "").left(16),
		"auth_available": msg.get("auth_available") is bool and msg.auth_available, "worlds": worlds}


static func _parse_state(msg: Dictionary) -> Dictionary:
	if not _is_integral(msg.get("v")) or int(msg.get("v")) != VERSION:
		return _fail("version")
	if not _is_integral(msg.get("tick")):
		return _fail("tick")
	var you: Variant = msg.get("you")
	if typeof(you) != TYPE_STRING or not is_valid_name(you):
		return _fail("you")

	var players: Array = []
	var raw_players: Variant = msg.get("players", [])
	if typeof(raw_players) != TYPE_ARRAY:
		return _fail("players")
	var seen_names := {}
	for entry: Variant in (raw_players as Array).slice(0, MAX_ENTITIES):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var p: Dictionary = entry
		var pname: Variant = p.get("name")
		if typeof(pname) != TYPE_STRING or not is_valid_name(pname) or seen_names.has(pname):
			continue
		if not _is_integral(p.get("x")) or not _is_integral(p.get("y")):
			continue
		var tile := Vector2i(int(p.get("x")), int(p.get("y")))
		if not Grid.in_bounds(tile):
			continue
		var action: Variant = p.get("action", "idle")
		if typeof(action) != TYPE_STRING or not ACTIONS.has(action):
			action = "idle"
		seen_names[pname] = true
		var player := {"name": pname, "x": tile.x, "y": tile.y, "action": action}
		if p.has("equipped"):
			player["equipped"] = _as_text(p.get("equipped"), "").substr(0, 32)
		if action == "gather" and p.has("gather"):
			player.gather = _parse_gather(p.gather)
		if action == "craft" and p.has("craft_id"):
			player.craft_id = _as_text(p.craft_id, "").left(32)
		if action == "duel" and p.get("monster_id") in MONSTER_IDS:
			player.monster_id = p.monster_id
			player.technique = _as_text(p.get("technique"), "").left(12)
		if typeof(p.get("dye")) == TYPE_STRING and (p.dye as String).length() <= 16:
			player.dye = p.dye   # DEV-026 selected colour id; unknown ids render as home
		if p.get("running") is bool:
			player.running = p.running
		# The resource this player actually harvested on this tick (server v1,
		# only for the one who won it); absent otherwise and on older servers.
		if typeof(p.get("harvest_id")) == TYPE_STRING and (p.harvest_id as String) != "" and (p.harvest_id as String).length() <= 32:
			player.harvest_id = p.harvest_id
		if p.get("gear") is Dictionary:
			var gear := {}
			for slot: Variant in (p.gear as Dictionary):
				if typeof(slot) == TYPE_STRING and slot in GEAR_SLOTS:
					gear[slot] = _as_text(p.gear[slot], "").left(32)
			player.gear = gear
		players.append(player)

	var nodes: Array = []
	var raw_nodes: Variant = msg.get("nodes", [])
	if typeof(raw_nodes) != TYPE_ARRAY:
		return _fail("nodes")
	var seen_ids := {}
	for entry: Variant in (raw_nodes as Array).slice(0, MAX_ENTITIES):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var n: Dictionary = entry
		var nid: Variant = n.get("id")
		var nkind: Variant = n.get("kind")
		if typeof(nid) != TYPE_STRING or nid == "" or nid.length() > 32 or seen_ids.has(nid):
			continue
		if typeof(nkind) != TYPE_STRING or not NODE_KINDS.has(nkind):
			continue
		if not _is_integral(n.get("x")) or not _is_integral(n.get("y")):
			continue
		var ntile := Vector2i(int(n.get("x")), int(n.get("y")))
		if not Grid.in_bounds(ntile):
			continue
		seen_ids[nid] = true
		nodes.append({
			"id": nid,
			"kind": nkind,
			"x": ntile.x,
			"y": ntile.y,
			"ready": typeof(n.get("ready")) == TYPE_BOOL and bool(n.get("ready")),
		})
		nodes.back().merge(_resource_fields(n))

	var state := {
		"v": VERSION,
		"tick": int(msg.get("tick")),
		"you": you,
		"players": players,
		"nodes": nodes,
		"inventory": _counter_map(msg.get("inventory", {})),
		"xp": _counter_map(msg.get("xp", {})),
	}
	# Additive v1 sections. Present only when the server sent them, so a
	# server that sends them on change only keeps the last known values.
	if msg.get("blocked") is Array:
		state.blocked = []
		for row: Variant in msg.blocked.slice(0, MAX_ENTITIES):
			var prop := _station(row, [])
			if not prop.is_empty():
				state.blocked.append(Vector2i(prop.x, prop.y))
	if msg.has("world"):
		var w := _parse_world(msg.world)
		if not w.is_empty():
			state.world = w
	if msg.get("friends") is Array:
		var names: Array = []
		for n: Variant in (msg.friends as Array).slice(0, MAX_ENTITIES):
			if typeof(n) == TYPE_STRING and is_valid_name(n) and not names.has(n):
				names.append(n)
		state.friends = names
	if msg.has("merchant"):
		state.merchant = _parse_merchant(msg.merchant)
	# DEV-037: other traders, such as Tamsin Rill at her Larkcross window. An
	# array replaces the list; invalid entries, repeats and Nella herself drop.
	if msg.get("other_merchants") is Array:
		var others: Array = []
		var ids := {str(state.get("merchant", {}).get("id", "")): true}
		for raw: Variant in (msg.other_merchants as Array).slice(0, MAX_OTHER_MERCHANTS):
			var m := _parse_merchant(raw)
			if not m.is_empty() and not ids.has(m.id):
				ids[m.id] = true
				others.append(m)
		state.other_merchants = others
	if msg.has("bank"):
		var bank := _parse_bank(msg.bank)
		if not bank.is_empty():
			state.bank = bank
	if msg.has("map"):
		var m := _parse_map(msg.map)
		if not m.is_empty():
			state.map = m
	# DEV-008 exchange: present only while an offer is open; absent ends it.
	if msg.has("exchange"):
		var x := _parse_exchange(msg.exchange)
		if not x.is_empty():
			state.exchange = x
	# DEV-027: the server can send compact motion frames once asked (NetClient).
	state.motion_supported = msg.get("motion_supported") is bool and bool(msg.motion_supported)
	if msg.get("exchanges_enabled") is bool:
		state.exchanges_enabled = msg.exchanges_enabled
	if msg.has("clothier"):
		var shop := _parse_clothier(msg.clothier)
		if not shop.is_empty():
			state.clothier = shop
	if typeof(msg.get("exchange_receipt")) == TYPE_STRING and (msg.exchange_receipt as String).length() <= 64:
		state.exchange_receipt = msg.exchange_receipt
	# DEV-022: an optional event offer; absent means no offer.
	var ev := _parse_event(msg.get("event"))
	if not ev.is_empty():
		state.event = ev
	if msg.has("project"):
		state["project"] = _parse_project(msg.project)
	if msg.has("workshop"):
		state["workshop"] = _parse_workshop(msg.workshop)
	if msg.has("recipes"):
		state["recipes"] = _parse_recipes(msg.recipes)
	if msg.has("gear_recipes"):
		state["gear_recipes"] = _parse_gear_recipes(msg.gear_recipes)
	if msg.get("monsters") is Array:
		state.monsters = _parse_monsters(msg.monsters)
	if msg.has("encounter"):
		state["encounter"] = _parse_encounter(msg.encounter)
	if msg.has("quests"):
		state["quests"] = _parse_quests(msg.get("quests"))
	if msg.has("skills"):
		state["skills"] = _parse_skills(msg.get("skills"))
	if msg.has("activities"):
		state["activities"] = _parse_activities(msg.get("activities"))
	# DEV-039: confirmed contacts of this tick, in resolution order. Absent
	# means none; a malformed entry is dropped without shifting the others.
	var hits := _parse_impacts(msg.get("impacts"), state.tick)
	if not hits.is_empty():
		state["impacts"] = hits
	# The private settlement of a trade on this tick (19e9f6b); absent on older
	# servers and on every tick without a sale or purchase.
	var receipt := _parse_merchant_receipt(msg.get("merchant_receipt"), state.tick)
	if not receipt.is_empty():
		state["merchant_receipt"] = receipt
	return {"ok": true, "type": "state", "state": state}


## state.merchant_receipt {merchant, side, item, price, tick}: kept only when
## every key is well formed and it belongs to this very tick.
static func _parse_merchant_receipt(raw: Variant, tick: int) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var merchant := _as_text(raw.get("merchant"), "")
	var item := _as_text(raw.get("item"), "")
	if merchant == "" or merchant.length() > 32 or item == "" or item.length() > 32 or not raw.get("side") in ["sell", "buy"]:
		return {}
	if not _is_integral(raw.get("price")) or int(raw.price) <= 0 or int(raw.price) > 1000000:
		return {}
	if not _is_integral(raw.get("tick")) or int(raw.tick) != tick:
		return {}
	return {"merchant": merchant, "side": str(raw.side), "item": item, "price": int(raw.price), "tick": tick}


const IMPACT_KINDS := ["quick", "power", "spark", "hurt", "ward"]
const MAX_IMPACTS := 32
const MAX_IMPACT_HP := 9999

## DEV-039 state.impacts. Each kept entry carries every contract key plus
## "index", its position in the server's list, so a client can show each
## (connection, tick, index) once. Entries from another tick are rejected.
static func _parse_impacts(raw: Variant, tick: int) -> Array:
	var out: Array = []
	if not raw is Array:
		return out
	var list: Array = raw
	for i: int in mini(list.size(), MAX_IMPACTS):
		var e: Variant = list[i]
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = e
		var ok := _is_integral(d.get("tick")) and int(d.tick) == tick
		ok = ok and typeof(d.get("monster_id")) == TYPE_STRING and d.monster_id in MONSTER_IDS
		ok = ok and typeof(d.get("player")) == TYPE_STRING and is_valid_name(d.player)
		ok = ok and typeof(d.get("kind")) == TYPE_STRING and d.kind in IMPACT_KINDS
		ok = ok and d.get("final") is bool
		for key: String in ["amount", "absorbed", "healed", "x", "y"]:
			ok = ok and _is_integral(d.get(key))
		if not ok:
			continue
		var amount := int(d.amount)
		var absorbed := int(d.absorbed)
		var healed := int(d.healed)
		if amount < 0 or absorbed < 0 or healed < 0 or amount > MAX_IMPACT_HP or absorbed > MAX_IMPACT_HP or healed > MAX_IMPACT_HP:
			continue
		if d.kind == "ward" and (amount != 0 or d.final):
			continue   # a block takes no health and ends no fight
		if d.kind != "ward" and healed != 0:
			continue
		out.append({"index": i, "tick": tick, "monster_id": d.monster_id, "player": d.player, "kind": d.kind,
			"amount": amount, "absorbed": absorbed, "healed": healed, "final": d.final, "x": int(d.x), "y": int(d.y)})
	return out


## Shared clock and weather. Returns {} unless minute is a valid number.
static func _parse_world(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var w: Dictionary = raw
	var minute: Variant = w.get("minute")
	if not (minute is float or minute is int) or is_nan(float(minute)) or is_inf(float(minute)):
		return {}
	var weather: Variant = w.get("weather")
	if not WEATHERS.has(weather):
		weather = "clear"
	var out := {
		"id": _as_text(w.get("id", "bellwater_1"), "bellwater_1").left(32),
		"name": _as_text(w.get("name", "Bellwater 1"), "Bellwater 1").left(32),
		"minute": fposmod(float(minute), 1440.0),
		"weather": weather,
	}
	if _is_integral(w.get("day")) and int(w.day) >= 1:
		out.day = int(w.day)
	var ds: Variant = w.get("day_seconds")
	if (ds is float or ds is int) and float(ds) > 0.0 and float(ds) <= 86400.0:
		out.day_seconds = float(ds)
	if _is_integral(w.get("weather_until_tick")):
		out.weather_until_tick = int(w.weather_until_tick)
	return out


## DEV-023 state.map {width, height, region, gate:{x, y, id, quest, open}}.
## The size never exceeds the client grid; an unknown region reads as the
## village; a gate is kept only when it lies on the grid with a bool open.
static func _parse_map(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var m: Dictionary = raw
	if not _is_integral(m.get("width")) or not _is_integral(m.get("height")):
		return {}
	var out := {
		"width": clampi(int(m.width), 1, Grid.WIDTH),
		"height": clampi(int(m.height), 1, Grid.HEIGHT),
		"region": m.region if REGIONS.has(m.get("region")) else "bellwater",
	}
	var g := _parse_gate(m.get("gate"))
	if not g.is_empty():
		out.gate = g
	# DEV-029: Lowmere's gate in the escarpment, same shape as the Starwell's.
	var sg := _parse_gate(m.get("south_gate"))
	if not sg.is_empty():
		out.south_gate = sg
	# DEV-031: the mouth of Bellglass Hollow, opened by The Cold Light Below.
	var hg := _parse_gate(m.get("hollow_gate"))
	if not hg.is_empty():
		out.hollow_gate = hg
	return out


## A quest gate {x, y, open, id, quest} on the grid; {} when invalid.
static func _parse_gate(g: Variant) -> Dictionary:
	if not (g is Dictionary and _valid_numbers(g, ["x", "y"]) and g.get("open") is bool):
		return {}
	var tile := Vector2i(int(g.x), int(g.y))
	if not Grid.in_bounds(tile):
		return {}
	return {"x": tile.x, "y": tile.y, "open": g.open,
		"id": _as_text(g.get("id"), "").left(32), "quest": _as_text(g.get("quest"), "").left(32)}


## A trader {id, name, x, y, offers:[{id, name, side: sell|buy, price}]};
## {} when invalid. side is the player's action: sell to or buy from them.
static func _parse_merchant(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var m: Dictionary = raw
	var mid := _as_text(m.get("id"), "")
	if mid == "" or mid.length() > 32 or not _is_integral(m.get("x")) or not _is_integral(m.get("y")):
		return {}
	var tile := Vector2i(int(m.x), int(m.y))
	if not Grid.in_bounds(tile):
		return {}
	var offers: Array = []
	var seen := {}
	if m.get("offers") is Array:
		for o: Variant in (m.offers as Array).slice(0, 32):
			if typeof(o) != TYPE_DICTIONARY:
				continue
			var oid := _as_text(o.get("id"), "")
			var side: Variant = o.get("side")
			if oid == "" or oid.length() > 32 or not side in ["sell", "buy"] or seen.has(side + oid):
				continue
			if not _is_integral(o.get("price")) or int(o.price) <= 0:
				continue
			seen[side + oid] = true
			offers.append({"id": oid, "name": _as_text(o.get("name"), oid.capitalize()).left(40), "side": side, "price": int(o.price)})
	return {"id": mid, "name": _as_text(m.get("name"), mid.capitalize()).left(40), "x": tile.x, "y": tile.y, "offers": offers}


## An optional world event offer {id, title, text, reward}; {} when invalid.
static func _parse_event(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var e: Dictionary = raw
	var eid := _as_text(e.get("id"), "")
	if eid == "" or eid.length() > 32:
		return {}
	return {"id": eid, "title": _as_text(e.get("title"), "").left(60), "text": _as_text(e.get("text"), "").left(MAX_TEXT), "reward": _as_text(e.get("reward"), "").left(120)}


## A delivered chat line: {type:"chat", channel, from, text, tick}.
static func _parse_chat(msg: Dictionary) -> Dictionary:
	var channel: Variant = msg.get("channel")
	var from: Variant = msg.get("from")
	var text: Variant = msg.get("text")
	if not channel in ["local", "global"]:
		return _fail("chat_channel")
	if typeof(from) != TYPE_STRING or not is_valid_name(from):
		return _fail("chat_from")
	if typeof(text) != TYPE_STRING:
		return _fail("chat_text")
	var clean := ChatPanel.clean(text).left(CHAT_MAX)
	if clean == "":
		return _fail("chat_text")
	var tick := -1
	if _is_integral(msg.get("tick")):
		tick = int(msg.get("tick"))
	return {"ok": true, "type": "chat", "channel": channel, "from": from, "text": clean, "tick": tick}


static func _parse_quests(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	var seen := {}
	for entry: Variant in (raw as Array).slice(0, 128):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var q: Dictionary = entry
		var qid := _as_text(q.get("id"), "")
		var status := _as_text(q.get("status"), "")
		if qid == "" or qid.length() > 48 or seen.has(qid) or not QUEST_STATUSES.has(status):
			continue
		seen[qid] = true
		var objectives: Array = []
		var raw_obj: Variant = q.get("objectives", [])
		if typeof(raw_obj) == TYPE_ARRAY:
			for o: Variant in (raw_obj as Array).slice(0, 16):
				if typeof(o) != TYPE_DICTIONARY:
					continue
				var req: Variant = o.get("required")
				var cur: Variant = o.get("current")
				if not _is_integral(req) or not _is_integral(cur) or int(req) < 0 or int(cur) < 0:
					continue
				objectives.append({"label": _as_text(o.get("label"), "Objective").substr(0, 120), "current": int(cur), "required": int(req)})
		out.append({
			"id": qid,
			"title": _as_text(q.get("title"), qid).substr(0, 80),
			"description": _as_text(q.get("description"), "").substr(0, MAX_TEXT),
			"status": status,
			"objectives": objectives,
			"rewards": _counter_map(q.get("rewards", {})),
			"requires": _as_text(q.get("requires"), "").substr(0, 160),
		})
	return out


static func _parse_skills(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	var seen := {}
	for entry: Variant in (raw as Array).slice(0, 64):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var s: Dictionary = entry
		var sid := _as_text(s.get("id"), "")
		if sid == "" or sid.length() > 32 or seen.has(sid):
			continue
		var nums := {}
		var ok := true
		for k in ["xp", "level", "floor", "next"]:
			var v: Variant = s.get(k)
			if not _is_integral(v) or int(v) < 0:
				ok = false
				break
			nums[k] = int(v)
		if not ok:
			continue
		seen[sid] = true
		out.append({
			"id": sid,
			"name": _as_text(s.get("name"), sid.capitalize()).substr(0, 40),
			"xp": nums.xp, "level": nums.level, "floor": nums.floor, "next": nums.next,
			"perk": _as_text(s.get("perk"), "").substr(0, 160),
		})
	return out


static func _parse_activities(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	var seen := {}
	for entry: Variant in (raw as Array).slice(0, MAX_ENTITIES):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var a: Dictionary = entry
		var aid := _as_text(a.get("id"), "")
		if aid == "" or aid.length() > 32 or seen.has(aid):
			continue
		if not _is_integral(a.get("x")) or not _is_integral(a.get("y")):
			continue
		var tile := Vector2i(int(a.get("x")), int(a.get("y")))
		if not Grid.in_bounds(tile):
			continue
		seen[aid] = true
		out.append({
			"id": aid,
			"name": _as_text(a.get("name"), aid).substr(0, 60),
			"x": tile.x, "y": tile.y,
			"skill": _as_text(a.get("skill"), "").substr(0, 32),
			"ready": typeof(a.get("ready")) == TYPE_BOOL and bool(a.get("ready")),
		})
		out.back().merge(_resource_fields(a))
	return out


## Accept incremental extensions to the v1 resource snapshot. Legacy snapshots
## keep their original shape. A bad optional field cannot grant access or XP.
static func _resource_fields(raw: Dictionary) -> Dictionary:
	var fields := {}
	for key: String in ["name", "skill", "item"]:
		var value := _as_text(raw.get(key), "")
		if value != "":
			fields[key] = value.left(64 if key == "name" else 32)
	for key: String in ["level", "xp", "steps"]:
		if _is_integral(raw.get(key)) and int(raw[key]) > 0:
			fields[key] = int(raw[key])
	return fields


static func _parse_gather(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not _valid_numbers(raw, ["elapsed", "steps"]):
		return {}
	var id := _as_text(raw.get("id"), "")
	var skill := _as_text(raw.get("skill"), "")
	if id.is_empty() or id.length() > 32 or skill.is_empty() or skill.length() > 32:
		return {}
	if raw.steps < 1 or raw.elapsed > raw.steps:
		return {}
	return {"id": id, "skill": skill, "elapsed": int(raw.elapsed), "steps": int(raw.steps)}


static func _valid_numbers(row: Dictionary, keys: Array) -> bool:
	for key: String in keys:
		if not _is_integral(row.get(key)) or int(row[key]) < 0:
			return false
	return true


static func _station(raw: Variant, fields: Array) -> Dictionary:
	if not raw is Dictionary or not _valid_numbers(raw, ["x", "y"] + fields):
		return {}
	var tile := Vector2i(int(raw.x), int(raw.y))
	if not Grid.in_bounds(tile):
		return {}
	var result := {"x": tile.x, "y": tile.y, "name": _as_text(raw.get("name"), "").left(72)}
	for field: String in fields:
		result[field] = int(raw[field])
	return result


static func _parse_project(raw: Variant) -> Dictionary:
	var project := _station(raw, [])
	if project.is_empty() or raw.get("id") != "ferry_bell" or not raw.get("parts") is Array:
		return {}
	if not raw.get("complete") is bool or raw.parts.is_empty() or raw.parts.size() > 16:
		return {}
	var parts := {}
	for part: Variant in raw.parts:
		if not part is Dictionary or not part.get("contributor") is String:
			return {}
		var key := _as_text(part.get("id"), "")
		if key.is_empty() or key.length() > 32 or parts.has(key):
			return {}
		var owner: String = part.contributor
		if owner != "" and not is_valid_name(owner):
			return {}
		parts[key] = {"name": _as_text(part.get("name"), key).left(48), "owner": owner}
	project.merge({"id": "ferry_bell", "parts": parts, "complete": raw.complete,
		"perk": _as_text(raw.get("perk"), "")})
	return project


static func _parse_workshop(raw: Variant) -> Dictionary:
	var shop := _station(raw, ["wood", "ore", "xp", "steps"])
	if shop.is_empty() or raw.get("recipe") != "badge":
		return {}
	shop.recipe = "badge"
	return shop


static func _parse_recipes(raw: Variant) -> Array:
	var out := []
	if not raw is Array:
		return out
	var seen := {"badge": true, "inlay": true}
	for row: Variant in raw.slice(0, 64):
		var entry := _station(row, ["steps", "xp"])
		if entry.is_empty():
			continue
		var id := _as_text(row.get("id"), "")
		var skill := _as_text(row.get("skill"), "")
		var inputs := _counter_map(row.get("inputs"))
		if id == "" or id.length() > 32 or skill == "" or seen.has(id) or inputs.is_empty():
			continue
		if inputs.size() != row.inputs.size() or inputs.size() > 12 or inputs.values().has(0):
			continue
		seen[id] = true
		entry.merge({"id": id, "skill": skill.left(32), "inputs": inputs,
			"tool": _as_text(row.get("tool"), "").left(32)})
		out.append(entry)
	return out


## DEV-015 gear recipes: {id, name, slot, inputs:{item:count}, skill, level,
## xp, effect, x, y, steps}. Invalid rows are dropped; ids are unique.
static func _parse_gear_recipes(raw: Variant) -> Array:
	var out := []
	if not raw is Array:
		return out
	var seen := {}
	for row: Variant in raw.slice(0, 64):
		var entry := _station(row, ["steps", "xp", "level"])
		if entry.is_empty():
			continue
		var id := _as_text(row.get("id"), "")
		var slot: Variant = row.get("slot")
		var skill := _as_text(row.get("skill"), "")
		var inputs := _counter_map(row.get("inputs"))
		if id == "" or id.length() > 32 or seen.has(id) or not slot in GEAR_SLOTS or skill == "":
			continue
		if inputs.is_empty() or inputs.size() != (row.inputs as Dictionary).size() or inputs.size() > 12 or inputs.values().has(0):
			continue
		if entry.steps <= 0 or entry.level < 1 or entry.xp < 0:
			continue
		seen[id] = true
		entry.merge({"id": id, "slot": slot, "skill": skill.left(32), "inputs": inputs,
			"effect": _as_text(row.get("effect"), "").left(80)})
		if entry.name == "":
			entry.name = id.capitalize()
		out.append(entry)
	return out


static func _parse_encounter(raw: Variant) -> Dictionary:
	var e := _station(raw, ["hp", "max_hp", "player_hp", "player_max_hp", "pulse_in",
		"pulse_steps", "guard_steps", "rest_ms", "xp"])
	if e.is_empty() or raw.get("id") != "reed" or not raw.get("phase") in ["ready", "duel", "rest"]:
		return {}
	if e.max_hp == 0 or e.hp > e.max_hp or e.player_hp > e.player_max_hp or e.pulse_in > e.pulse_steps:
		return {}
	e.merge({"id": "reed", "phase": raw.phase, "opponent": _as_text(raw.get("opponent"), "").left(16),
		"guarding": raw.get("guarding") is bool and raw.guarding})
	return e


## DEV-008: a character's private strongbox {x, y, items, revision}; {}
## when malformed. Items use the inventory's counter rules.
static func _parse_bank(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY or not _valid_numbers(raw, ["x", "y", "revision"]):
		return {}
	var tile := Vector2i(int(raw.x), int(raw.y))
	if not Grid.in_bounds(tile) or int(raw.revision) < 0:
		return {}
	var items := _counter_map(raw.get("items", {}))
	for key: String in items.keys():
		if items[key] == 0:
			items.erase(key)
	return {"x": tile.x, "y": tile.y, "items": items, "revision": int(raw.revision)}


## DEV-026 clothier {x, y, name, options:[{id, name, price, requires?, owned}]};
## {} when malformed. Options keep the server's order; bad rows are dropped.
static func _parse_clothier(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY or not _valid_numbers(raw, ["x", "y"]) or typeof(raw.get("name")) != TYPE_STRING:
		return {}
	var tile := Vector2i(int(raw.x), int(raw.y))
	if not Grid.in_bounds(tile) or typeof(raw.get("options")) != TYPE_ARRAY:
		return {}
	var options: Array = []
	var seen := {}
	for o: Variant in (raw.options as Array).slice(0, 16):
		if typeof(o) != TYPE_DICTIONARY or typeof(o.get("id")) != TYPE_STRING or typeof(o.get("name")) != TYPE_STRING or not _valid_numbers(o, ["price"]):
			continue
		var id: String = o.id
		if id == "" or id.length() > 16 or seen.has(id):
			continue
		seen[id] = true
		var row := {"id": id, "name": _as_text(o.name, id).left(40), "price": int(o.price), "owned": o.get("owned") == true}
		if typeof(o.get("requires")) == TYPE_STRING and (o.requires as String) != "":
			row.requires = (o.requires as String).left(32)
		options.append(row)
	if options.is_empty():
		return {}
	return {"x": tile.x, "y": tile.y, "name": _as_text(raw.name, "").left(40), "options": options}


const EXCHANGE_PHASES := ["incoming", "outgoing", "editing"]


## DEV-008 exchange between two neighbours: {token, phase, partner, revision,
## expires_tick, mine:{id,count,confirmed}, theirs:{...}}; {} when malformed.
## An empty offer is id "" with count 0. The token is only echoed back to the
## server, never shown.
static func _parse_exchange(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY or not _valid_numbers(raw, ["revision", "expires_tick"]):
		return {}
	var token: Variant = raw.get("token")
	var partner: Variant = raw.get("partner")
	if typeof(token) != TYPE_STRING or (token as String).is_empty() or (token as String).length() > 64:
		return {}
	if typeof(partner) != TYPE_STRING or not is_valid_name(partner) or not raw.get("phase") in EXCHANGE_PHASES:
		return {}
	var sides := {}
	for side: String in ["mine", "theirs"]:
		var o: Variant = raw.get(side)
		if typeof(o) != TYPE_DICTIONARY or typeof(o.get("id")) != TYPE_STRING or not _valid_numbers(o, ["count"]):
			return {}
		var id: String = o.id
		var count := int(o.count)
		if id.length() > 32 or count > 9999 or (id == "") != (count == 0):
			return {}
		sides[side] = {"id": id, "count": count, "confirmed": o.get("confirmed") == true}
	return {"token": token, "phase": raw.phase, "partner": partner, "revision": int(raw.revision),
		"expires_tick": int(raw.expires_tick), "mine": sides.mine, "theirs": sides.theirs}


static func encode_exchange_invite(player_name: String) -> String:
	return _encode({"type": "exchange_invite", "name": player_name})


## exchange_join (the invited player accepts) or exchange_cancel (either side).
static func encode_exchange_token(kind: String, token: String) -> String:
	return _encode({"type": kind, "token": token})


static func encode_exchange_offer(token: String, revision: int, id: String, count: int) -> String:
	return _encode({"type": "exchange_offer", "token": token, "revision": revision, "id": id, "count": count})


static func encode_exchange_confirm(token: String, revision: int) -> String:
	return _encode({"type": "exchange_confirm", "token": token, "revision": revision})


## A strongbox transfer of one item stack: deposit or withdraw.
static func encode_bank(kind: String, id: String, count: int, revision: int) -> String:
	return _encode({"type": kind, "id": id, "count": count, "revision": revision})


## Moves the whole satchel into the strongbox; worn gear stays worn.
static func encode_deposit_all(revision: int) -> String:
	return _encode({"type": "deposit_all", "revision": revision})


static func _counter_map(raw: Variant) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for key: Variant in raw:
		if typeof(key) != TYPE_STRING or key.length() > 32:
			continue
		var value: Variant = raw[key]
		if _is_integral(value) and int(value) >= 0:
			out[key] = int(value)
	return out


static func _is_integral(value: Variant) -> bool:
	match typeof(value):
		TYPE_INT:
			return true
		TYPE_FLOAT:
			var f: float = value
			return is_finite(f) and f == floorf(f) and absf(f) < 2147483648.0
	return false


static func _as_text(value: Variant, fallback: String) -> String:
	if typeof(value) != TYPE_STRING:
		return fallback
	var s: String = value
	return s.substr(0, 200)


static func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


static func _parse_monsters(raw: Array) -> Array:
	var out := []
	var seen := {}
	for row: Variant in raw.slice(0, MAX_ENTITIES):
		var m := _station(row, ["hp", "max_hp", "player_hp", "player_max_hp", "pulse_in",
			"pulse_steps", "guard_steps", "rest_ms", "xp", "damage", "recovery", "rare_one_in"])
		if m.is_empty() or not row.get("id") in MONSTER_IDS or seen.has(row.id):
			continue
		if not row.get("phase") in ["ready", "duel", "rest"] or m.max_hp == 0 or m.hp > m.max_hp:
			continue
		if m.player_hp > m.player_max_hp or m.pulse_steps == 0 or m.pulse_in > m.pulse_steps or m.rare_one_in == 0:
			continue
		m.merge({"id": row.id, "phase": row.phase, "opponent": _as_text(row.get("opponent"), "").left(16),
			"guarding": row.get("guarding") is bool and row.guarding,
			"common": _as_text(row.get("common"), "").left(32), "rare": _as_text(row.get("rare"), "").left(32)})
		# DEV-024 optional keys (the Veilfin); other creatures omit them.
		if row.get("locked") is bool:
			m.locked = row.locked
		if typeof(row.get("requires")) == TYPE_STRING and row.requires != "":
			m.requires = _as_text(row.requires, "").left(32)
		if row.get("rhythm") in ["swell", "rush", "toll", "echo", "aftertone", "knock1", "knock2", "knock3"]:
			m.rhythm = row.rhythm
		# DEV-031: the Cairnweaver's ward chain, 0..3 (omitted at 0).
		if _is_integral(row.get("ward_chain")) and int(row.ward_chain) >= 0 and int(row.ward_chain) <= 3:
			m.ward_chain = int(row.ward_chain)
		# DEV-034: Rainchord staff notes, 0..2 (omitted at 0); 2 means the next Spark adds 6.
		if _is_integral(row.get("rain_notes")) and int(row.rain_notes) >= 0 and int(row.rain_notes) <= 2:
			m.rain_notes = int(row.rain_notes)
		# DEV-025 held gear bonuses; absent from older servers.
		for key: String in ["charged", "guard_ready"]:
			if row.get(key) is bool:
				m[key] = row[key]
		out.append(m)
		seen[row.id] = true
	return out
