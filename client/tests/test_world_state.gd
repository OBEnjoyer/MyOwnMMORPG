extends RefCounted

var t


func _state(tick: int, players: Array, nodes: Array, inv := {"wood": 0, "ore": 0}, xp := {"woodcutting": 0, "mining": 0}) -> Dictionary:
	return {"v": 1, "tick": tick, "you": "Fern", "players": players, "nodes": nodes, "inventory": inv, "xp": xp}


func _p(pname: String, x: int, y: int, action := "idle") -> Dictionary:
	return {"name": pname, "x": x, "y": y, "action": action}


func _n(nid: String, ready: bool) -> Dictionary:
	return {"id": nid, "kind": "tree", "x": 7, "y": 7, "ready": ready}


func test_first_state_has_no_deltas() -> void:
	var ws := WorldState.new()
	var ev := ws.apply(_state(5, [_p("Fern", 10, 8)], [_n("t1", true)], {"wood": 3}, {"woodcutting": 30}))
	t.eq(ev.size(), 1, "only first_state")
	t.eq(ev[0].type, "first_state", "first_state event")
	t.eq(ws.local_player().x, 10, "local player")
	t.eq(ws.node_tiles()[Vector2i(7, 7)], "t1", "node tile index")


func test_events_and_stale_ticks() -> void:
	var ws := WorldState.new()
	ws.apply(_state(1, [_p("Fern", 10, 8)], [_n("t1", true)]))
	var ev := ws.apply(_state(2, [_p("Fern", 8, 7, "gather"), _p("Oak", 9, 9)], [_n("t1", false)], {"wood": 1, "ore": 0}, {"woodcutting": 10, "mining": 0}))
	var types := ev.map(func(e: Dictionary) -> String: return e.type)
	t.check(types.has("player_joined"), "join")
	t.check(types.has("node_depleted"), "depleted")
	var inv: Array = ev.filter(func(e: Dictionary) -> bool: return e.type == "inventory_changed")
	t.eq(inv.size(), 1, "one inventory change")
	t.eq(inv[0].item, "wood", "wood changed")
	t.eq(inv[0].delta, 1, "+1 wood")
	var xp: Array = ev.filter(func(e: Dictionary) -> bool: return e.type == "xp_changed")
	t.eq(xp[0].delta, 10, "+10 xp")
	t.eq(ws.apply(_state(2, [], [])).size(), 0, "duplicate tick ignored")
	t.eq(ws.apply(_state(1, [], [])).size(), 0, "older tick ignored")
	t.eq(ws.players.size(), 2, "stale state did not apply")
	ev = ws.apply(_state(3, [_p("Fern", 8, 7)], [_n("t1", true)], {"wood": 1, "ore": 0}, {"woodcutting": 10, "mining": 0}))
	types = ev.map(func(e: Dictionary) -> String: return e.type)
	t.check(types.has("player_left") and types.has("node_regrown"), "leave and regrow")


func test_reset_for_reconnect() -> void:
	var ws := WorldState.new()
	ws.apply(_state(50, [_p("Fern", 10, 8)], [], {"wood": 4}))
	ws.reset()
	var ev := ws.apply(_state(1, [_p("Fern", 10, 8)], [], {"wood": 4}))
	t.eq(ev.size(), 1, "server restart tick 1 accepted after reset, no fake gains")
	t.eq(ws.inventory.wood, 4, "inventory restored from server")
