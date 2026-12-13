extends SceneTree
## Isolated transport check, no account fields. The root is generated
## per invocation by the Go test and never added to the system store.


func _initialize() -> void:
	var url := OS.get_environment("BELLWATER_QA_WSS")
	var ca := X509Certificate.new()
	if not url.begins_with("wss://127.0.0.1:") or not url.ends_with("/ws") or ca.load(OS.get_environment("BELLWATER_QA_CA")) != OK:
		quit(1)
		return
	var client := WebSocketPeer.new()
	var tls := TLSOptions.client(ca, "127.0.0.1")
	if client.connect_to_url(url, tls) != OK:
		quit(1)
		return
	var sent := false
	var until := Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < until:
		await process_frame
		client.poll()
		if client.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			break
		if client.get_ready_state() != WebSocketPeer.STATE_OPEN:
			continue
		if not sent:
			if client.send_text(JSON.stringify({"type":"availability"})) != OK:
				break
			sent = true
		if client.get_available_packet_count() > 0:
			var packet: Variant = JSON.parse_string(client.get_packet().get_string_from_utf8())
			if packet is Dictionary and packet.get("type") == "availability" and packet.get("mode") == "account" and packet.get("auth_available") == true and packet.get("worlds") == [{"id":"bellwater_1","name":"Bellwater 1"}]:
				client.close()
				print("PASS verified loopback availability")
				quit(0)
				return
			break
	quit(1)
