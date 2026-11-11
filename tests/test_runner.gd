extends SceneTree
## Minimaler, abhängigkeitsfreier Test-Runner.
##
## Aufruf:  godot --headless --path . -s res://tests/test_runner.gd
## Exit-Code 0 = alle Tests grün, 1 = mindestens ein Fehler.

const TEST_DIR := "res://tests/unit"


func _initialize() -> void:
	var passed: int = 0
	var failed: int = 0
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
	print("Tests: %d bestanden, %d fehlgeschlagen" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _collect_test_names(script: GDScript) -> PackedStringArray:
	var names: PackedStringArray = []
	for method: Dictionary in script.get_script_method_list():
		var method_name: String = method["name"]
		if method_name.begins_with("test_") and not names.has(method_name):
			names.append(method_name)
	return names


func _run_single(suite: RefCounted, file_name: String, test_name: String) -> bool:
	suite.call("clear_failures")
	suite.call("before_each")
	suite.call(test_name)
	suite.call("after_each")
	var failures: PackedStringArray = suite.call("get_failures")
	if failures.is_empty():
		print("  OK    %s :: %s" % [file_name, test_name])
		return true
	print("  FAIL  %s :: %s" % [file_name, test_name])
	for failure: String in failures:
		print("        - %s" % failure)
	return false
