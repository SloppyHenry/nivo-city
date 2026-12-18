extends SceneTree
## Street seams of the dumped editor plan ([P7PlanDump], written by the neontal run),
## without the build mode: numbers and worst places in seconds.
##   godot --path . --script tools/dev/abnahme/p7_quick.gd [-- top@x,z,h …]
## "top@x,z,h": picture from h m above (window needed); "alt": old clipped meshing.


func _initialize() -> void:
	_go()


func _go() -> void:
	await process_frame
	await process_frame
	if OS.get_cmdline_user_args().has("alt"):
		var sweep: Script = load("res://src/world/streets/street_sweep.gd")
		sweep.set("enabled", false)
	var runner: RefCounted = load("res://tools/dev/abnahme/p7_quick_run.gd").new()
	await runner.call("run", self)
	quit()
