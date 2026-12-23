extends SceneTree
## Endurance run of the buildings with bays in the real server city, without a window: calls
## at random places one after the other; counts the runs that reach the scene and come home
## and prints what stands around a car that does not get on. All cars count as watched, so
## none is helped by a jump out of sight.
##   godot --headless --path . -s res://tools/dev/messung/station_soak.gd [-- rufe=30]


func _process(_delta: float) -> bool:
	var calls := 30
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("rufe="):
			calls = int(arg.trim_prefix("rufe="))
	# At run time, else the autoloads are missing (like tests/test_runner.gd).
	var script: GDScript = load("res://tools/dev/messung/station_soak_run.gd")
	if script != null and script.can_instantiate():
		script.new().call(&"run", root, calls)
	quit()
	return true
