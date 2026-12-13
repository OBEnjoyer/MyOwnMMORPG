extends RefCounted

var t


func test_defaults() -> void:
	var c := ClientConfig.from_args(PackedStringArray())
	t.eq(c.player_name, "Fern", "default name")
	t.eq(c.url, "ws://127.0.0.1:8787/ws", "default url")
	t.eq(c.warnings.size(), 0, "no warnings")


func test_overrides_and_validation() -> void:
	var c := ClientConfig.from_args(PackedStringArray(["--name=Oak_2", "--url=ws://127.0.0.1:8791/ws", "--screenshot=cap.png", "--screenshot-delay=3"]))
	t.eq(c.player_name, "Oak_2", "name")
	t.eq(c.url, "ws://127.0.0.1:8791/ws", "url")
	t.eq(c.screenshot_path, "cap.png", "screenshot")
	t.eq(c.screenshot_delay, 3.0, "delay")
	var bad := ClientConfig.from_args(PackedStringArray(["--name=1bad", "--url=http://x", "--wat"]))
	t.eq(bad.player_name, "Fern", "invalid name falls back")
	t.eq(bad.url, ClientConfig.DEFAULT_URL, "invalid url falls back")
	t.eq(bad.warnings.size(), 3, "three warnings")


func test_auto_steps() -> void:
	var c := ClientConfig.from_args(PackedStringArray(["--auto=gather:t1,wait:2.5,move:9:9,stop,move:x:1,warp", "--report=r.json"]))
	t.eq(Array(c.auto_steps), ["gather:t1", "wait:2.5", "move:9:9", "stop"], "valid steps kept in order")
	t.eq(c.warnings.size(), 2, "invalid steps warned")
	t.eq(c.report_path, "r.json", "report path")
