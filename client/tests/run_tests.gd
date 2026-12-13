extends SceneTree
## Headless client test runner.
##   godot --headless --path client --script res://tests/run_tests.gd
## Exit code 0 when every test passes. Any engine or script error raised while
## a test runs (which would silently abort that test) counts as a failure.

const SUITES := [
	"res://tests/test_protocol.gd",
	"res://tests/test_grid.gd",
	"res://tests/test_world_state.gd",
	"res://tests/test_config.gd",
	"res://tests/test_progression.gd",
	"res://tests/test_net_client.gd",
	"res://tests/test_shared_world.gd",
	"res://tests/test_account.gd",
	"res://tests/test_world.gd",
	"res://tests/test_scene.gd",
	"res://tests/test_hud_layout.gd",
	"res://tests/test_hud_chat.gd",
	"res://tests/test_hud_counters.gd",
]


class ErrorCounter:
	extends Logger
	var count := 0
	var last := ""
	var allowed: PackedStringArray = []   # substrings a test expects (reset per test)
	var expected_seen := 0

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == Logger.ERROR_TYPE_WARNING:
			return
		for pattern: String in allowed:
			if rationale.contains(pattern) or code.contains(pattern):
				expected_seen += 1
				return
		count += 1
		last = "%s (%s:%d %s)" % [rationale if rationale != "" else code, file.get_file(), line, function]

	func _log_message(_message: String, _error: bool) -> void:
		pass


var passed := 0
var failed := 0
var _current := ""
var _failures: PackedStringArray = []
var _errors := ErrorCounter.new()


func _initialize() -> void:
	OS.add_logger(_errors)
	_run.call_deferred()


func _run() -> void:
	var only := OS.get_environment("CLIENT_TEST_FILTER")
	for path: String in SUITES:
		if only != "" and not path.contains(only):
			continue
		_current = path
		if not check(ResourceLoader.exists(path), "suite missing"):
			continue
		var script: Script = load(path)
		if not check(script != null and script.can_instantiate(), "suite failed to compile"):
			continue
		var suite: Object = script.new()
		suite.set("t", self)
		for m: Dictionary in suite.get_method_list():
			var mname: String = m.name
			if not mname.begins_with("test_"):
				continue
			_current = "%s::%s" % [path.get_file().get_basename(), mname]
			var before := failed
			var errors_before := _errors.count
			await suite.call(mname)
			_errors.allowed = PackedStringArray()
			if _errors.count > errors_before:
				check(false, "engine/script error during test: %s" % _errors.last)
			if failed == before:
				passed += 1
				print("  ok   ", _current)
		if suite is Node:
			(suite as Node).queue_free()
	print("\n%d passed, %d failed" % [passed, failed])
	for f in _failures:
		print("  FAIL ", f)
	OS.remove_logger(_errors)
	quit(1 if failed > 0 else 0)


## Lets the running test declare engine errors it provokes on purpose (for
## example a refused TLS handshake). Returns how many such errors were seen.
func allow_errors(patterns: Array) -> int:
	_errors.allowed = PackedStringArray(patterns)
	return _errors.expected_seen


func check(cond: bool, what: String) -> bool:
	if not cond:
		failed += 1
		_failures.append("%s: %s" % [_current, what])
		print("  FAIL ", _current, ": ", what)
	return cond


func eq(actual: Variant, expected: Variant, what: String) -> bool:
	return check(typeof(actual) == typeof(expected) and actual == expected, "%s (expected %s, got %s)" % [what, var_to_str(expected), var_to_str(actual)])
