class_name ClientConfig
extends RefCounted
## Command-line options, passed after `--`:
##   --name=Fern            player name (letter, then letters/digits/_ ; 1-16)
##   --url=ws://host:port/ws server address (ws:// or wss://)
##   --screenshot=path.png  save one frame after --screenshot-delay seconds, then quit
##   --screenshot-delay=6   seconds before the capture (default 6)
##   --quit-after=30        quit after N seconds (smoke runs)

const DEFAULT_URL := "ws://127.0.0.1:8787/ws"
const DEFAULT_NAME := "Fern"

var player_name := DEFAULT_NAME
var url := DEFAULT_URL
var screenshot_path := ""
var screenshot_delay := 6.0
var quit_after := 0.0
var warnings: PackedStringArray = []


static func from_args(args: PackedStringArray) -> ClientConfig:
	var cfg := ClientConfig.new()
	for raw: String in args:
		if not raw.begins_with("--"):
			cfg.warnings.append("Ignored argument '%s'" % raw)
			continue
		var eq := raw.find("=")
		var key := raw.substr(2) if eq < 0 else raw.substr(2, eq - 2)
		var value := "" if eq < 0 else raw.substr(eq + 1)
		match key:
			"name":
				if Protocol.is_valid_name(value):
					cfg.player_name = value
				else:
					cfg.warnings.append("Invalid name '%s'; using %s" % [value, DEFAULT_NAME])
			"url":
				if value.begins_with("ws://") or value.begins_with("wss://"):
					cfg.url = value
				else:
					cfg.warnings.append("Invalid url '%s'; using %s" % [value, DEFAULT_URL])
			"screenshot":
				cfg.screenshot_path = value
			"screenshot-delay":
				if value.is_valid_float():
					cfg.screenshot_delay = clampf(value.to_float(), 0.5, 120.0)
			"quit-after":
				if value.is_valid_float():
					cfg.quit_after = clampf(value.to_float(), 0.0, 3600.0)
			_:
				cfg.warnings.append("Unknown option '--%s'" % key)
	return cfg
