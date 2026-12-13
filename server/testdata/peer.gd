extends SceneTree
## Protocol smoke test against a fresh village. Run via TestGodotPeer.

var peers := [WebSocketPeer.new(), WebSocketPeer.new()]
var sent := [false, false]
var joined := [false, false]
var finished := [false, false]
var started := false
var deadline: int


func _initialize() -> void:
	deadline = Time.get_ticks_msec() + 12000
	for peer: WebSocketPeer in peers:
		if peer.connect_to_url(OS.get_cmdline_user_args()[0]) != OK:
			_fail("could not open socket")
			return


func _fail(reason: String) -> void:
	printerr(reason)
	quit(1)


func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > deadline:
		_fail("timed out waiting for harvest")
		return false
	for i in range(2):
		var peer: WebSocketPeer = peers[i]
		peer.poll()
		match peer.get_ready_state():
			WebSocketPeer.STATE_CLOSED:
				_fail("WebSocket closed before harvest")
				return false
			WebSocketPeer.STATE_OPEN:
				if not sent[i]:
					peer.send_text(JSON.stringify({"type": "hello", "name": ["Pip", "Gale"][i]}))
					sent[i] = true
				while peer.get_available_packet_count() > 0:
					var state: Dictionary = JSON.parse_string(peer.get_packet().get_string_from_utf8())
					if state.type != "state" or state.v != 1:
						_fail("unexpected state " + str(state))
						return false
					if state.nodes.size() != 12 or state.activities.size() != 8 or state.quests.size() != 11 or state.quests[10].id != "millrace" or state.quests[9].id != "measure" or state.quests[8].id != "overtone" or state.quests[7].id != "coldlight" or state.monsters.size() != 5 or not state.monsters[4].locked or not state.monsters[3].locked or not state.monsters[2].locked:
						_fail("unexpected resource or quest catalog")
						return false
					if state.map.width != 56 or state.map.height != 29 or state.map.gate.open or state.map.south_gate.open or state.map.south_gate.quest != "soundings" or state.blocked.size() != 210 or state.map.hollow_gate.open:
						_fail("unexpected map or starting access")
						return false
					joined[i] = state.players.size() == 2
					var item: String = ["wood", "ore"][i]
					var skill: String = ["woodcutting", "mining"][i]
					finished[i] = state.inventory[item] == 1 and state.xp[skill] == 10
	if not started and joined.all(func(value): return value):
		started = true
		for i in range(2):
			peers[i].send_text(JSON.stringify({"type": "gather", "id": ["t1", "r1"][i]}))
	if finished.all(func(value): return value):
		for peer: WebSocketPeer in peers:
			peer.close()
		print("PASS two Godot peers, shared village, wood and ore, 10 XP each")
		quit(0)
	return false
