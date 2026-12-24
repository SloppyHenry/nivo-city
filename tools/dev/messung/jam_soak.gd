extends SceneTree
## Endurance run for cars that block each other, in the real server city without a window. All
## cars count as watched, so none is helped by a jump out of sight. Prints every car that
## stands for longer than a minute with what is around it, and at the end how many there were.
##   godot --headless --path . -s res://tools/dev/messung/jam_soak.gd [-- minuten=20]


func _process(_delta: float) -> bool:
	var minutes := 20
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("minuten="):
			minutes = int(arg.trim_prefix("minuten="))
	# At run time, else the autoloads are missing (like tests/test_runner.gd).
	var script: GDScript = load("res://tools/dev/messung/jam_soak_run.gd")
	if script != null and script.can_instantiate():
		script.new().call(&"run", root, minutes)
	quit()
	return true
