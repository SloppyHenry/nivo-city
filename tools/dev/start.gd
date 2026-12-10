extends SceneTree
## Starts a dev tool (a script extending SceneTree) after the autoloads exist.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/messung/perf_driver.gd raw
## With `--script` Godot compiles the given script, and every class it names, before
## the autoloads `EventBus`, `Settings` and `SceneRouter` are registered as globals.
## Game classes that use them then fail with "Identifier not found" and
## "Failed to compile depended scripts" (the tool often still runs, as they are
## compiled again on first use). This starter loads the tool only after the first
## frame and puts it in its own place. The tool's own arguments follow its path.


func _initialize() -> void:
	_swap.call_deferred()


func _swap() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not ResourceLoader.exists(args[0]):
		printerr("start.gd: first user argument must be a tool script (res://…)")
		quit(1)
		return
	set_script(load(args[0]))
	if has_method(&"_initialize"):
		call(&"_initialize")
