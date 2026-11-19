extends SceneTree
## Minimaler, abhängigkeitsfreier Test-Runner.
##
## Aufruf:  godot --headless --path . -s res://tests/test_runner.gd
## Exit-Code 0 = alle Tests grün, 1 = mindestens ein Fehler.

const TEST_DIR := "res://tests/unit"


func _initialize() -> void:
	var passed: int = 0
	var failed: int = 0
	var t_start: int = Time.get_ticks_msec()
	var files: PackedStringArray = DirAccess.get_files_at(TEST_DIR)
	files.sort()
	for file_name: String in files:
		if not (file_name.begins_with("test_") and file_name.ends_with(".gd")):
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
	quit(1 if failed > 0 else 0)


func _collect_test_names(script: GDScript) -> PackedStringArray:
	var names: PackedStringArray = []
	for method: Dictionary in script.get_script_method_list():
		var method_name: String = method["name"]
		if method_name.begins_with("test_") and not names.has(method_name):
			names.append(method_name)
	return names


## Laufzeit je Test in ms ("datei :: test" -> ms), für die Liste der langsamsten.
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
	var failures: PackedStringArray = suite.call("get_failures")
	_times["%s :: %s" % [file_name, test_name]] = Time.get_ticks_msec() - t0
	if failures.is_empty():
		print("  OK    %s :: %s" % [file_name, test_name])
		return true
	print("  FAIL  %s :: %s" % [file_name, test_name])
	for failure: String in failures:
		print("        - %s" % failure)
	return false
