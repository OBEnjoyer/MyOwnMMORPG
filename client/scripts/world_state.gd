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


## Applies a normalised state from Protocol.parse. Returns change events.
## Stale or duplicate ticks are ignored and return [].
func apply(s: Dictionary) -> Array:
	var events: Array = []
	var first := not has_state
	if not first and int(s.tick) <= tick:
		return events

	var new_players := {}
	for p: Dictionary in s.players:
		new_players[p.name] = {"x": p.x, "y": p.y, "action": p.action}
	var new_nodes := {}
	for n: Dictionary in s.nodes:
		new_nodes[n.id] = {"kind": n.kind, "x": n.x, "y": n.y, "ready": n.ready}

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
		_diff_counters(inventory, s.inventory, "inventory_changed", "item", events)
		_diff_counters(xp, s.xp, "xp_changed", "skill", events)

	has_state = true
	tick = int(s.tick)
	you = s.you
	players = new_players
	nodes = new_nodes
	inventory = s.inventory.duplicate()
	xp = s.xp.duplicate()
	return events


func node_tiles() -> Dictionary:
	var out := {}
	for nid: String in nodes:
		out[Vector2i(nodes[nid].x, nodes[nid].y)] = nid
	return out


func local_player() -> Dictionary:
	return players.get(you, {})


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
