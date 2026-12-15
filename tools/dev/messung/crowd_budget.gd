extends SceneTree
## Measures the people budget around the player in the real city (crowd_budget_run.gd).
## Call: godot --headless --path . -s res://tools/dev/messung/crowd_budget.gd -- [hours] [seconds]


func _process(_delta: float) -> bool:
	# Load at run time (like tests/test_runner.gd), else the autoloads are missing.
	var probe: RefCounted = load("res://tools/dev/messung/crowd_budget_run.gd").new()
	probe.call(&"run", root)
	quit()
	return true
