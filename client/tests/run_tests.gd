extends SceneTree
## Headless client test runner.
##   godot --headless --path client --script res://tests/run_tests.gd
## Exit code 0 when every test passes.

const SUITES := [
	"res://tests/test_protocol.gd",
	"res://tests/test_grid.gd",
	"res://tests/test_world_state.gd",
	"res://tests/test_config.gd",
	"res://tests/test_net_client.gd",
	"res://tests/test_scene.gd",
]

var passed := 0
var failed := 0
var _current := ""
var _failures: PackedStringArray = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var only := OS.get_environment("CLIENT_TEST_FILTER")
	for path: String in SUITES:
		if only != "" and not path.contains(only):
			continue
		_current = path
		if not check(ResourceLoader.exists(path), "suite missing"):
			continue
		var suite: Object = load(path).new()
		suite.set("t", self)
		for m: Dictionary in suite.get_method_list():
			var mname: String = m.name
			if not mname.begins_with("test_"):
				continue
			_current = "%s::%s" % [path.get_file().get_basename(), mname]
			var before := failed
			await suite.call(mname)
			if failed == before:
				passed += 1
				print("  ok   ", _current)
		if suite is Node:
			(suite as Node).queue_free()
	print("\n%d passed, %d failed" % [passed, failed])
	for f in _failures:
		print("  FAIL ", f)
	quit(1 if failed > 0 else 0)


func check(cond: bool, what: String) -> bool:
	if not cond:
		failed += 1
		_failures.append("%s: %s" % [_current, what])
		print("  FAIL ", _current, ": ", what)
	return cond


func eq(actual: Variant, expected: Variant, what: String) -> bool:
	return check(typeof(actual) == typeof(expected) and actual == expected, "%s (expected %s, got %s)" % [what, var_to_str(expected), var_to_str(actual)])
