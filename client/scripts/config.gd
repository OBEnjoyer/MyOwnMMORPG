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
##   --account=wss://host:port/ws  account sign-in screen (Bellwater 1). Only wss;
##                          names and passwords are typed on every launch, never
##                          passed here, saved or sent before the certificate checks out
##   --account-host=name    certificate name to verify (default: the URL's host)
##   --account-ca=path.crt  trusted certificate chain for a QA harness (PEM)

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
			"auto":
				for step in value.split(",", false):
					if _valid_step(step):
						cfg.auto_steps.append(step)
					else:
						cfg.warnings.append("Ignored auto step '%s'" % step)
			"report":
				cfg.report_path = value
			"quit-after":
				if value.is_valid_float():
					cfg.quit_after = clampf(value.to_float(), 0.0, 3600.0)
			"camera":
				pass   # read by CameraRig for QA captures
			"quality":
				if not Quality.valid(value):
					cfg.warnings.append("Unknown quality '%s'; use low, medium, high or ultra" % value)
			"account":
				if value.to_lower().begins_with("wss://"):
					cfg.account_url = value
				else:
					cfg.warnings.append("Accounts need a wss:// address; account sign-in is off")
			"account-host":
				cfg.account_host = value
			"account-ca":
				cfg.account_ca = value
			"password", "pass", "pw":
				cfg.warnings.append("Passwords are never accepted on the command line; ignored")
			"sky":
				pass   # --sky=minute,weather QA preview, read by Atmosphere
			_:
				cfg.warnings.append("Unknown option '--%s'" % key)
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
