extends SceneTree
## Cross-project test. Use only with a new, isolated test village.
## Exercises the game's networking, parser and model at normal wall time.

var net := [NetClient.new(), NetClient.new()]
var models := [WorldState.new(), WorldState.new()]
var url: String
var stage := "joining"
var deadline: int
var start_ms: int
var resume_tile: Vector2i
var attempts := [0, 0]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].begins_with("ws://127.0.0.1:"):
		_finish(1, "supply an isolated loopback village URL")
		return
	url = args[0]
	start_ms = Time.get_ticks_msec()
	deadline = start_ms + 25000
	for i in range(2):
		var socket: NetClient = net[i]
		root.add_child(socket)
		socket.state_received.connect(models[i].apply)
		socket.server_error.connect(_error)
		socket.status_changed.connect(_status.bind(i))
		socket.start(url, ["Lark", "Sage"][i])


func _status(status: String, detail: String, i: int) -> void:
	if status == "open":
		attempts[i] += 1
	if status == "waiting":
		_finish(1, detail)


func _error(code: String, message: String) -> void:
	_finish(1, code + " " + message)


func _finish(code: int, message: String) -> void:
	for socket: NetClient in net:
		socket.shutdown()
	if code == 0:
		print("PASS ", message)
	else:
		printerr("FAIL ", stage, " ", message)
	quit(code)


func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > deadline:
		_finish(1, "timeout")
		return false
	var a: WorldState = models[0]
	var b: WorldState = models[1]
	match stage:
		"joining":
			if a.players.size() == 2 and b.players.size() == 2:
				if a.inventory.wood != 0 or b.inventory.ore != 0:
					_finish(1, "expected new characters")
					return false
				net[0].send_move(Vector2i(16, 8))
				stage = "crossing"
		"crossing":
			if a.local_player().x == 16 and b.players.Lark.x == 16:
				net[0].send_gather("t1")
				net[1].send_gather("r1")
				stage = "working"
		"working":
			if a.inventory.wood == 1 and b.inventory.ore == 1:
				if a.inventory.ore != 0 or b.inventory.wood != 0 or a.xp.woodcutting != 10 or b.xp.mining != 10:
					_finish(1, "wrong owner or reward")
					return false
				if a.nodes.t1.ready or b.nodes.t1.ready or a.nodes.r1.ready or b.nodes.r1.ready:
					return false
				var me: Dictionary = a.local_player()
				resume_tile = Vector2i(me.x, me.y)
				net[0].shutdown()
				a.reset()
				stage = "leaving"
		"leaving":
			if b.players.size() == 1:
				net[0].start(url, "Lark")
				stage = "rejoining"
		"rejoining":
			if a.players.size() == 2 and b.players.size() == 2:
				var me: Dictionary = a.local_player()
				if Vector2i(me.x, me.y) != resume_tile or a.inventory.wood != 1 or a.xp.woodcutting != 10 or attempts != [2, 1]:
					_finish(1, "reconnect state differs")
				else:
					_finish(0, "two clients, bridge, shared cooldowns, private rewards and reconnect")
	return false
