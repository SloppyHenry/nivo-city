extends SceneTree
## Writes the city as planned to .tmp/site_dump.json: houses, blocks and streets in world xz.
## For working out by hand (outside the game) where a building fits.
##   godot --headless --path . -s res://tools/dev/karten/site_dump.gd [-- karte=<folder>]


func _process(_delta: float) -> bool:
	# Load at run time (like tests/test_runner.gd), else the autoloads are missing.
	var script: GDScript = load("res://tools/dev/karten/site_dump_run.gd")
	if script == null or not script.can_instantiate():
		quit(1)
		return true
	script.new().call(&"write", OS.get_cmdline_user_args())
	quit()
	return true
