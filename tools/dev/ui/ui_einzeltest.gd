extends SceneTree
## Führt eine einzelne Testdatei aus: -- res://tests/unit/test_x.gd


func _init() -> void:
	var path := OS.get_cmdline_user_args()[0]
	var suite: Object = (load(path) as GDScript).new()
	var bad := 0
	for m: Dictionary in suite.get_method_list():
		var n := str(m["name"])
		if not n.begins_with("test_"):
			continue
		suite.call("clear_failures")
		suite.call("before_each")
		suite.call(n)
		suite.call("after_each")
		var f: PackedStringArray = suite.call("get_failures")
		print(("  FAIL " if f.size() > 0 else "  OK   ") + n + " " + str(f))
		bad += 1 if f.size() > 0 else 0
	quit(bad)
