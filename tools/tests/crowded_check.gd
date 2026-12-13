extends SceneTree
## Parse a full server-generated frame with the production decoder.
## The Go test supplies one disposable file containing synthetic characters.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or DisplayServer.get_name() != "headless":
		quit(1)
		return
	var text := FileAccess.get_file_as_string(args[0])
	var message := Protocol.parse(text)
	if not message.ok or message.type != "state":
		printerr("Crowd decode failed ", message.get("reason"))
		quit(1)
		return
	var state := WorldState.new()
	state.apply(message.state)
	var working := 0
	for player: Dictionary in state.players.values():
		if player.action == "gather" and not player.get("gather", {}).is_empty():
			working += 1
	var raw: Dictionary = JSON.parse_string(text)
	var fights := state.monsters.size()
	if state.you != "VillagerLong0000" or state.players.size() != 16 or state.friends.size() != 50 \
			or state.quests.size() != raw.quests.size() or state.skills.size() != raw.skills.size() \
			or fights != raw.monsters.size() or state.impacts.size() != 2 * fights or working + fights != 16:
		printerr("Lost crowd data ", [state.players.size(), state.friends.size(), state.quests.size(), state.skills.size(), fights, state.impacts.size(), working])
		quit(1)
		return
	# Same JSON padded with valid whitespace at the exact byte boundary.
	var padded := text + " ".repeat(Protocol.MAX_MESSAGE_BYTES - text.to_utf8_buffer().size())
	if not Protocol.parse(padded).ok or Protocol.parse(padded + " ").get("reason") != "oversized":
		printerr("Wrong UTF-8 frame limit")
		quit(1)
		return
	print("PASS crowded frame")
	quit(0)
