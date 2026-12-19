extends SceneTree
## Endurance run of the lane traffic without a window (lane_soak_run.gd).
## Call: godot --headless --path . -s res://tools/dev/messung/lane_soak.gd -- [seconds] [cars]


func _process(_delta: float) -> bool:
	# Load at run time (like tests/test_runner.gd), else the autoloads are missing.
	var args := OS.get_cmdline_user_args()
	var seconds := int(args[0]) if args.size() > 0 else 300
	var cars := int(args[1]) if args.size() > 1 else 60
	var soak: RefCounted = load("res://tools/dev/messung/lane_soak_run.gd").new()
	soak.call(&"run", root, seconds, cars)
	quit()
	return true
