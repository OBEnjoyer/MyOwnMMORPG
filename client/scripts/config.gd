class_name ClientConfig
extends RefCounted
## Command-line options, passed after `--`:
##   --title                open the local world and character selector
##   --name=Fern            player name (letter, then letters/digits/_ ; 1-16)
##   --url=ws://host:port/ws server address (ws:// or wss://)
##   --screenshot=path.png  save one frame after --screenshot-delay seconds, then quit
##   --screenshot-delay=6   seconds before the capture (default 6)
##   --quit-after=30        quit after N seconds (smoke runs)
##   --auto=gather:t1,wait:3,move:9:9,accept:frame,fish:pool   QA intents after the
##                          first state (gather:<id>, move:<x>:<y>, stop, wait:<s>)
##   --report=path.json     write final client-side state to JSON on quit (QA)
##   --camera=x,z,yaw,pitch,distance  fixed QA camera (CameraRig)
##   --sky=minute,weather   QA preview of a time (0-1439) and weather; overrides
##                          server time for captures only
##   --quality=high         graphics preset low|medium|high|ultra for this run
##                          (otherwise the level saved in user://graphics.cfg)
##
## There is no command-line route to account sign-in, endpoint or trust store.
## Account mode exists only for the editor QA harness, which sets account_url,
## account_host and account_ca in code (validated again by AccountGate).
## Warnings never repeat the text of an argument: it could be a mistyped secret.

const DEFAULT_URL := "ws://127.0.0.1:8787/ws"
const DEFAULT_NAME := "Fern"

var show_title := false
var player_name := DEFAULT_NAME
var url := DEFAULT_URL
var screenshot_path := ""
var screenshot_delay := 6.0
var quit_after := 0.0
var auto_steps: PackedStringArray = []
var report_path := ""
var warnings: PackedStringArray = []
var account_url := ""
var account_host := ""
var account_ca := ""


static func from_args(args: PackedStringArray) -> ClientConfig:
	var cfg := ClientConfig.new()
	cfg.show_title = args.is_empty()
	for raw: String in args:
		if not raw.begins_with("--"):
			cfg.warnings.append("Ignored an argument without --; its text is not shown")   # it could be a secret typed by mistake
			continue
		var eq := raw.find("=")
		var key := raw.substr(2) if eq < 0 else raw.substr(2, eq - 2)
		var value := "" if eq < 0 else raw.substr(eq + 1)
		match key:
			"title":
				cfg.show_title = true
			"name":
				if Protocol.is_valid_name(value):
					cfg.player_name = value
				else:
					cfg.warnings.append("Invalid --name; using %s" % DEFAULT_NAME)
			"url":
				if value.begins_with("ws://") or value.begins_with("wss://"):
					cfg.url = value
				else:
					cfg.warnings.append("Invalid --url; using %s" % DEFAULT_URL)
			"screenshot":
				cfg.screenshot_path = value
			"screenshot-delay":
				if value.is_valid_float():
					cfg.screenshot_delay = clampf(value.to_float(), 0.5, 120.0)
			"auto":
				for step in value.split(",", false):
					if _valid_step(step):
						cfg.auto_steps.append(step)
					else:
						cfg.warnings.append("Ignored an invalid --auto step")
			"report":
				cfg.report_path = value
			"quit-after":
				if value.is_valid_float():
					cfg.quit_after = clampf(value.to_float(), 0.0, 3600.0)
			"camera":
				pass   # read by CameraRig for QA captures
			"quality":
				if not Quality.valid(value):
					cfg.warnings.append("Unknown --quality; use low, medium, high or ultra")
			"account", "account-host", "account-ca":
				cfg.warnings.append("Account sign-in cannot be enabled from the command line; ignored")
			"password", "pass", "pw":
				cfg.warnings.append("Passwords are never accepted on the command line; ignored")
			"sky":
				pass   # --sky=minute,weather QA preview, read by Atmosphere
			_:
				cfg.warnings.append("Ignored an unknown option")
	return cfg


static func _valid_step(step: String) -> bool:
	var parts := step.split(":")
	match parts[0]:
		"stop", "journal":
			return parts.size() == 1
		"gather", "accept", "complete", "fish", "forage":
			return parts.size() == 2 and parts[1] != ""
		"wait":
			return parts.size() == 2 and parts[1].is_valid_float()
		"move":
			return parts.size() == 3 and parts[1].is_valid_int() and parts[2].is_valid_int()
	return false
