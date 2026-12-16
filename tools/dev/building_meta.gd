extends SceneTree
## Writes res://resources/world/building_meta.json ([BuildingMeta]) from all model GLBs.
## Run after changing building models; `test_building_meta.gd` fails until then.
## Call: godot --headless --path . -s res://tools/dev/building_meta.gd


func _process(_delta: float) -> bool:
	# Load at run time (like tests/test_runner.gd), else the autoloads are missing.
	var script: GDScript = load("res://tools/dev/building_meta_run.gd")
	if script == null or not script.can_instantiate():
		quit(1)  # script error (see above); do not try again every frame
		return true
	var n: int = script.new().call(&"write")
	print("BUILDING_META Modelle=%d" % n)
	quit(0 if n > 0 else 1)
	return true
