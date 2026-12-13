class_name Protocol
extends RefCounted
## Encodes client intents and validates server messages for protocol v1.
## The server is authoritative: parsing only normalises and rejects malformed
## data, it never invents state.

const VERSION := 1
const ACTIONS := ["idle", "walk", "gather"]
const NODE_KINDS := ["tree", "rock"]
const MAX_MESSAGE_BYTES := 65536
const MAX_ENTITIES := 512

static var _name_re: RegEx


static func is_valid_name(player_name: String) -> bool:
	if _name_re == null:
		_name_re = RegEx.new()
		_name_re.compile("^[A-Za-z][A-Za-z0-9_]{0,15}$")
	return _name_re.search(player_name) != null


static func encode_hello(player_name: String) -> String:
	return _encode({"type": "hello", "name": player_name})


static func encode_move(tile: Vector2i) -> String:
	return _encode({"type": "move", "x": int(tile.x), "y": int(tile.y)})


static func encode_gather(node_id: String) -> String:
	return _encode({"type": "gather", "id": node_id})


static func encode_stop() -> String:
	return _encode({"type": "stop"})


## Keeps "type" first on the wire (insertion order, no key sorting).
static func _encode(msg: Dictionary) -> String:
	return JSON.stringify(msg, "", false)


## Returns {ok: true, type: "state", state: {...}} or {ok: true, type: "error", ...}
## or {ok: false, reason: String}.
static func parse(text: String) -> Dictionary:
	if text.to_utf8_buffer().size() > MAX_MESSAGE_BYTES:
		return _fail("oversized")
	var json := JSON.new()
	if json.parse(text) != OK:
		return _fail("malformed")
	var data: Variant = json.data
	if typeof(data) != TYPE_DICTIONARY:
		return _fail("not_object")
	var msg: Dictionary = data
	var kind: Variant = msg.get("type", "")
	if typeof(kind) != TYPE_STRING:
		return _fail("bad_type")
	match kind:
		"state":
			return _parse_state(msg)
		"error":
			return {
				"ok": true,
				"type": "error",
				"code": _as_text(msg.get("code", "unknown"), "unknown"),
				"message": _as_text(msg.get("message", ""), ""),
			}
	return _fail("unknown_type")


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
		players.append({"name": pname, "x": tile.x, "y": tile.y, "action": action})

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

	return {
		"ok": true,
		"type": "state",
		"state": {
			"v": VERSION,
			"tick": int(msg.get("tick")),
			"you": you,
			"players": players,
			"nodes": nodes,
			"inventory": _counter_map(msg.get("inventory", {})),
			"xp": _counter_map(msg.get("xp", {})),
		},
	}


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
