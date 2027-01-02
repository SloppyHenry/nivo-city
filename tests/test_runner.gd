extends SceneTree
## Minimal, dependency-free test runner.
##
## Usage:  godot --headless --path . -s res://tests/test_runner.gd [-- nur=<part>] [teil=<i>/<n>]
## (nur=: only test files whose name contains <part>; teil=: only every n-th file,
## so tools/check.sh can run n processes side by side).
## Exit code 0 = all tests green, 1 = at least one failure.

const TEST_DIR := "res://tests/unit"
const LIGHTS: Array[String] = [
	"res://src/world/vehicles/car_light.gd", "res://src/world/props/street_light.gd"
]


func _initialize() -> void:
	# Expectations are German ("Gelt"); CI machines run with an English system locale.
	TranslationServer.set_locale("de")
	var passed: int = 0
	var failed: int = 0
	var t_start: int = Time.get_ticks_msec()
	var files: PackedStringArray = DirAccess.get_files_at(TEST_DIR)
	files.sort()
	var only := ""
	var part := PackedStringArray(["1", "1"])
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("nur="):
			only = a.substr(4)
		elif a.begins_with("teil="):
			part = a.substr(5).split("/")
	var index: int = -1
	for file_name: String in files:
		if not (file_name.begins_with("test_") and file_name.ends_with(".gd")):
			continue
		if not only.is_empty() and not file_name.contains(only):
			continue
		index += 1
		if index % int(part[1]) != int(part[0]) - 1:
			continue
		var script: GDScript = load(TEST_DIR.path_join(file_name))
		var suite: RefCounted = script.new()
		for test_name: String in _collect_test_names(script):
			if _run_single(suite, file_name, test_name):
				passed += 1
			else:
				failed += 1
	print("")
	_print_slowest()
	print(
		(
			"Tests: %d bestanden, %d fehlgeschlagen (%.1f s)"
			% [passed, failed, (Time.get_ticks_msec() - t_start) / 1000.0]
		)
	)
	# Loaded here: naming the class would compile it before the autoloads are there.
	(load("res://src/world/city/snow_cap_queue.gd") as GDScript).call("finish_all")
	quit(1 if failed > 0 else 0)


func _collect_test_names(script: GDScript) -> PackedStringArray:
	var names: PackedStringArray = []
	for method: Dictionary in script.get_script_method_list():
		var method_name: String = method["name"]
		if method_name.begins_with("test_") and not names.has(method_name):
			names.append(method_name)
	return names


## Duration per test in ms ("file :: test" -> ms), for the list of the slowest.
var _times: Dictionary[String, int] = {}


func _print_slowest() -> void:
	var keys: Array[String] = _times.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return _times[a] > _times[b])
	print("Langsamste Tests:")
	for k: String in keys.slice(0, 8):
		print("  %6d ms  %s" % [_times[k], k])


func _run_single(suite: RefCounted, file_name: String, test_name: String) -> bool:
	var t0: int = Time.get_ticks_msec()
	suite.call("clear_failures")
	suite.call("before_each")
	suite.call(test_name)
	suite.call("after_each")
	_lights_off()
	var failures: PackedStringArray = suite.call("get_failures")
	_times["%s :: %s" % [file_name, test_name]] = Time.get_ticks_msec() - t0
	if failures.is_empty():
		print("  OK    %s :: %s" % [file_name, test_name])
		return true
	print("  FAIL  %s :: %s" % [file_name, test_name])
	for failure: String in failures:
		print("        - %s" % failure)
	return false


## Traffic and lamps built by a test switch the light in the shaders on for everybody; the next
## test starts without it. Loaded by path for the same reason as the snow caps above.
func _lights_off() -> void:
	for path: String in LIGHTS:
		var light := load(path) as GDScript
		if light.get("enabled"):
			light.call("use", false, self)
