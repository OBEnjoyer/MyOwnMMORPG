class_name WorldState
extends RefCounted
## Latest authoritative snapshot from the server plus derived change events.

var has_state := false
var tick := -1
var you := ""
var players := {}    # name -> {x, y, action}
var nodes := {}      # id -> {kind, x, y, ready}
var inventory := {}  # item -> count
var xp := {}         # skill -> total xp
var quests: Array = []      # ordered quest dictionaries (server order)
var skills: Array = []      # ordered skill dictionaries
var project := {}
var workshop := {}
var recipes: Array = []
## DEV-015 gear recipes at the workbench, kept until replaced.
var gear_recipes: Array = []
var encounter := {}
var monsters := {}
## DEV-039 confirmed contacts of the current tick only (state.impacts), in
## server order, each with its list index. Omission clears; reset clears.
var impacts: Array = []
var scenery := {}
var activities := {}        # id -> {name, x, y, skill, ready}
## Shared clock and weather (state.world); {} until the server sends it.
var world := {}
## Server-confirmed friend names; has_friends once the server sends the list.
var friends: PackedStringArray = []
var has_friends := false
## Current optional event offer from the server, {} when none (DEV-022).
var event := {}
## The trader and their offers (state.merchant), kept until replaced.
var merchant := {}
## DEV-037: other traders in the same shape (state.other_merchants), kept
## until replaced; [] from servers without them.
var other_merchants: Array = []
## DEV-023 map size, the player's region and the Starwell gate (state.map),
## kept until replaced; {} from servers before the eastern expansion.
var map := {}
## DEV-008 private strongbox {x, y, items, revision}, kept until replaced;
## {} from servers without banking.
var bank := {}
## DEV-008 exchange offer {token, phase, partner, revision, expires_tick, mine,
## theirs}; {} when none is open. exchange_receipt is the token of the last
## exchange that settled since login (never shown).
var exchange := {}
var exchange_receipt := ""
## The private settlement of a trade on the current tick only
## (state.merchant_receipt: merchant, side, item, price, tick); omission clears.
var merchant_receipt := {}
## True once the server says it settles exchanges (state.exchanges_enabled).
var exchanges_enabled := false
## DEV-026 clothier {x, y, name, options}, kept until replaced; {} before it.
var clothier := {}


## Forget everything (used on reconnect so the next snapshot rebuilds the view
## without reporting fake gains or losses).
func reset() -> void:
	has_state = false
	tick = -1
	you = ""
	players.clear()
	nodes.clear()
	inventory.clear()
	xp.clear()
	project.clear()
	workshop.clear()
	recipes.clear()
	gear_recipes.clear()
	encounter.clear()
	monsters.clear()
	impacts.clear()
	scenery.clear()
	quests.clear()
	skills.clear()
	activities.clear()
	world.clear()
	event.clear()
	merchant.clear()
	other_merchants.clear()
	bank.clear()
	exchange.clear()
	exchange_receipt = ""
	merchant_receipt.clear()
	exchanges_enabled = false
	clothier.clear()
	map.clear()
	friends.clear()
	has_friends = false


## Applies a normalised state from Protocol.parse. Returns change events.
## Stale or duplicate ticks are ignored and return [].
func apply(s: Dictionary) -> Array:
	var events: Array = []
	var first := not has_state
	if not first and int(s.tick) <= tick:
		return events

	var new_players := {}
	for p: Dictionary in s.players:
		new_players[p.name] = {"x": p.x, "y": p.y, "action": p.action, "equipped": p.get("equipped", ""),
			"monster_id": p.get("monster_id", ""), "technique": p.get("technique", ""),
			"gather": p.get("gather", {}).duplicate(), "craft_id": p.get("craft_id", ""), "gear": p.get("gear", {}).duplicate(), "dye": p.get("dye", "home"), "harvest_id": p.get("harvest_id", "")}
		if p.has("running"):
			new_players[p.name].running = p.running
	var new_nodes := {}
	for n: Dictionary in s.nodes:
		new_nodes[n.id] = n.duplicate()
		new_nodes[n.id].erase("id")

	if first:
		events.append({"type": "first_state"})
	else:
		for pname: String in new_players:
			if not players.has(pname):
				events.append({"type": "player_joined", "name": pname})
		for pname: String in players:
			if not new_players.has(pname):
				events.append({"type": "player_left", "name": pname})
		for nid: String in new_nodes:
			if nodes.has(nid):
				var was: bool = nodes[nid].ready
				var now: bool = new_nodes[nid].ready
				if was and not now:
					events.append({"type": "node_depleted", "id": nid})
				elif now and not was:
					events.append({"type": "node_regrown", "id": nid})
		# A strongbox transfer moves items without earning them: report it as
		# such so the HUD does not log or chime a gathering gain.
		var banked: bool = s.has("bank") and not bank.is_empty() and s.bank.revision != bank.revision
		# A settled exchange is a trade, not a gain either. It settled when the
		# offer disappears and the receipt names its token.
		var settled: bool = not exchange.is_empty() and not s.has("exchange") and s.get("exchange_receipt", "") == exchange.token
		var kind := "inventory_banked" if banked else ("inventory_traded" if settled else "inventory_changed")
		_diff_counters(inventory, s.inventory, kind, "item", events)
		if banked:
			events.append({"type": "bank_changed", "revision": s.bank.revision})
		var me_before: Dictionary = players.get(s.you, {})
		var me_after: Dictionary = new_players.get(s.you, {})
		if not me_before.is_empty() and not me_after.is_empty() and me_before.dye != me_after.dye:
			events.append({"type": "dye_changed", "id": me_after.dye})
		if s.has("clothier") and not clothier.is_empty():
			var had := {}
			for o: Dictionary in clothier.options:
				had[o.id] = o.owned
			for o: Dictionary in s.clothier.options:
				if o.owned and had.has(o.id) and not had[o.id]:
					events.append({"type": "dye_unlocked", "id": o.id, "name": o.name})
		var next: Dictionary = s.get("exchange", {})
		if exchange.is_empty() and not next.is_empty():
			events.append({"type": "exchange_opened", "phase": next.phase, "partner": next.partner})
		elif not exchange.is_empty() and next.is_empty():
			events.append({"type": "exchange_closed", "partner": exchange.partner, "settled": settled,
				"gave": exchange.mine.duplicate(), "got": exchange.theirs.duplicate()})
		elif not exchange.is_empty() and next.token != exchange.token:
			events.append({"type": "exchange_closed", "partner": exchange.partner, "settled": false,
				"gave": exchange.mine.duplicate(), "got": exchange.theirs.duplicate()})
			events.append({"type": "exchange_opened", "phase": next.phase, "partner": next.partner})
		elif not exchange.is_empty():
			if exchange.phase != "editing" and next.phase == "editing":
				events.append({"type": "exchange_joined", "partner": next.partner})
			if exchange.theirs.id != next.theirs.id or exchange.theirs.count != next.theirs.count:
				events.append({"type": "exchange_partner_changed", "offer": next.theirs.duplicate()})
		_diff_counters(xp, s.xp, "xp_changed", "skill", events)
		if s.has("quests"):
			_diff_quests(s.quests, events)
		if s.has("skills"):
			_diff_skills(s.skills, events)
		if s.has("world") and not world.is_empty() and world.get("weather") != s.world.weather:
			events.append({"type": "weather_changed", "from": world.weather, "to": s.world.weather})
		if s.has("friends") and has_friends:
			for n: String in s.friends:
				if not friends.has(n):
					events.append({"type": "friend_added", "name": n})
			for n: String in friends:
				if not (s.friends as Array).has(n):
					events.append({"type": "friend_removed", "name": n})
		if s.has("map") and not map.is_empty():
			if s.map.region != map.region:
				events.append({"type": "region_changed", "from": map.region, "to": s.map.region})
			if s.map.has("gate") and map.has("gate") and s.map.gate.open and not map.gate.open:
				events.append({"type": "gate_opened", "id": s.map.gate.id})
			if s.map.has("south_gate") and map.has("south_gate") and s.map.south_gate.open and not map.south_gate.open:
				events.append({"type": "gate_opened", "id": s.map.south_gate.id})
			if s.map.has("hollow_gate") and map.has("hollow_gate") and s.map.hollow_gate.open and not map.hollow_gate.open:
				events.append({"type": "gate_opened", "id": s.map.hollow_gate.id})
		if s.has("activities"):
			for a: Dictionary in s.activities:
				if activities.has(a.id) and activities[a.id].ready != a.ready:
					events.append({"type": "activity_ready" if a.ready else "activity_spent", "id": a.id})

	has_state = true
	tick = int(s.tick)
	you = s.you
	players = new_players
	nodes = new_nodes
	inventory = s.inventory.duplicate()
	xp = s.xp.duplicate()
	if s.has("world"):
		world = s.world.duplicate()
	event = s.get("event", {}).duplicate()   # absent clears the offer
	if s.has("merchant"):
		merchant = s.merchant.duplicate(true)
	if s.has("other_merchants"):
		other_merchants = s.other_merchants.duplicate(true)
	if s.has("bank"):
		bank = s.bank.duplicate(true)
	exchange = s.get("exchange", {}).duplicate(true)   # absent ends the offer
	exchange_receipt = str(s.get("exchange_receipt", exchange_receipt))
	if s.has("exchanges_enabled"):
		exchanges_enabled = s.exchanges_enabled
	if s.has("clothier"):
		clothier = s.clothier.duplicate(true)
	if s.has("map"):
		map = s.map.duplicate(true)
	if s.has("friends"):
		friends = PackedStringArray(s.friends)
		has_friends = true
	if s.has("blocked"):
		scenery.clear()
		for tile: Vector2i in s.blocked:
			scenery[tile] = "scenery"
	if s.has("project"):
		project = s.project.duplicate(true)
	if s.has("workshop"):
		workshop = s.workshop.duplicate(true)
	if s.has("recipes"):
		recipes = s.recipes.duplicate(true)
	if s.has("gear_recipes"):
		gear_recipes = s.gear_recipes.duplicate(true)
	monsters.clear()
	for m: Dictionary in s.get("monsters", []):
		monsters[m.id] = m.duplicate()
	impacts = (s.get("impacts", []) as Array).duplicate(true)
	merchant_receipt = (s.get("merchant_receipt", {}) as Dictionary).duplicate()
	if s.has("encounter"):
		encounter = s.encounter.duplicate(true)
	if s.has("quests"):
		quests = s.quests.duplicate(true)
	if s.has("skills"):
		skills = s.skills.duplicate(true)
	if s.has("activities"):
		activities.clear()
		for a: Dictionary in s.activities:
			activities[a.id] = a.duplicate()
	return events


## The Starwell gate is open for this character: state.map says so, or (for a
## server without map) the gate tile is not in state.blocked.
func gate_open() -> bool:
	if map.has("gate"):
		return bool(map.gate.open)
	return not scenery.has(Grid.GATE)


## DEV-029: the Lowmere gate in the escarpment is open for this character.
## Only the server opens it (state.map.south_gate, or the tile missing from
## state.blocked on a server without map); nothing unlocks it locally.
func south_gate_open() -> bool:
	if map.has("south_gate"):
		return bool(map.south_gate.open)
	return not scenery.has(Grid.SOUTH_GATE)


## DEV-031: the mouth of Bellglass Hollow is open for this character. Only
## the server opens it (state.map.hollow_gate, or the tile missing from
## state.blocked on a server without map).
func hollow_gate_open() -> bool:
	if map.has("hollow_gate"):
		return bool(map.hollow_gate.open)
	return not scenery.has(Grid.HOLLOW_GATE)


## The player's region from the server, or from the local tile.
func region() -> String:
	if map.has("region"):
		return map.region
	var me := local_player()
	return Grid.region_of(Vector2i(me.get("x", 0), me.get("y", 0))) if not me.is_empty() else "bellwater"


func node_tiles() -> Dictionary:
	var out := {}
	for nid: String in nodes:
		out[Vector2i(nodes[nid].x, nodes[nid].y)] = nid
	return out


func local_player() -> Dictionary:
	return players.get(you, {})


## Iven's window tile, or (-1, -1) before the clothier exists.
func clothier_tile() -> Vector2i:
	return Vector2i(clothier.x, clothier.y) if not clothier.is_empty() else Vector2i(-1, -1)


## Standing idle on the clothier's tile, where colours can be bought and worn.
func at_clothier() -> bool:
	var me := local_player()
	return not clothier.is_empty() and not me.is_empty() and Vector2i(me.x, me.y) == clothier_tile() and me.get("action", "") == "idle"


## The strongbox tile, or (-1, -1) when this server has no bank.
func bank_tile() -> Vector2i:
	return Vector2i(bank.x, bank.y) if not bank.is_empty() else Vector2i(-1, -1)


## True while the local character stands idle on the strongbox tile, the
## only place the server accepts transfers.
func at_bank() -> bool:
	var me := local_player()
	return not bank.is_empty() and not me.is_empty() and Vector2i(me.x, me.y) == bank_tile() and me.get("action", "") == "idle"


func _diff_counters(old: Dictionary, new: Dictionary, event_type: String, key_name: String, events: Array) -> void:
	var keys := {}
	for k: String in old:
		keys[k] = true
	for k: String in new:
		keys[k] = true
	for k: String in keys:
		var delta: int = int(new.get(k, 0)) - int(old.get(k, 0))
		if delta != 0:
			events.append({"type": event_type, key_name: k, "delta": delta, "total": int(new.get(k, 0))})


func quest(id: String) -> Dictionary:
	for q: Dictionary in quests:
		if q.id == id:
			return q
	return {}


func activity_tiles() -> Dictionary:
	var out := {}
	for aid: String in activities:
		out[Vector2i(activities[aid].x, activities[aid].y)] = aid
	return out


## Tiles that block the movement preview: resource nodes and activity spots.
func blocked_tiles() -> Dictionary:
	var out := node_tiles()
	out.merge(activity_tiles())
	out.merge(scenery)
	for m: Dictionary in monsters.values():
		out[Vector2i(m.x, m.y)] = m.id
	if not merchant.is_empty():
		out[Vector2i(merchant.x, merchant.y)] = merchant.id
	for m: Dictionary in other_merchants:
		out[Vector2i(m.x, m.y)] = m.id
	if map.has("gate") and not map.gate.open:
		out[Vector2i(map.gate.x, map.gate.y)] = "gate"
	if map.has("south_gate") and not map.south_gate.open:
		out[Vector2i(map.south_gate.x, map.south_gate.y)] = "south_gate"
	if map.has("hollow_gate") and not map.hollow_gate.open:
		out[Vector2i(map.hollow_gate.x, map.hollow_gate.y)] = "hollow_gate"
	return out


func _diff_quests(new_quests: Array, events: Array) -> void:
	var old := {}
	for q: Dictionary in quests:
		old[q.id] = q.status
	for q: Dictionary in new_quests:
		var was: String = old.get(q.id, "")
		if was != "" and was != q.status:
			events.append({"type": "quest_status", "id": q.id, "title": q.title, "from": was, "to": q.status})


func _diff_skills(new_skills: Array, events: Array) -> void:
	var old := {}
	for s: Dictionary in skills:
		old[s.id] = s.level
	for s: Dictionary in new_skills:
		if old.has(s.id) and int(s.level) > int(old[s.id]):
			events.append({"type": "level_up", "skill": s.id, "name": s.name, "level": s.level})


## Every trader in the snapshot: Nella first, then the others (DEV-037).
func merchants() -> Array:
	var out: Array = [] if merchant.is_empty() else [merchant]
	out.append_array(other_merchants)
	return out


## The trader with this id, or {} when the snapshot has none.
func merchant_by_id(id: String) -> Dictionary:
	for m: Dictionary in merchants():
		if str(m.id) == id:
			return m
	return {}
