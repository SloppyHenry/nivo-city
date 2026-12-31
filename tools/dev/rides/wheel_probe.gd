extends SceneTree
## Tries out the big wheel in the game on a small map of its own: up the stairs, on, once round,
## off, the desk of the operator, pictures and frame times.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/rides/wheel_probe.gd [part …]
## Parts: weg, fahrt, pult, raeume, bilder, zeit (default: all). `leer`: the same map without it.
## Pictures: `.tmp/shots/riesenrad/`. End: "RIESENRAD ERGEBNIS ok|FEHLER".


func _initialize() -> void:
	var run := (load("res://tools/dev/rides/wheel_run.gd") as GDScript).new() as Node
	root.add_child(run)
	(load("res://tools/dev/innenraum/innen_start.gd") as GDScript).call(
		&"isolate", "user://riesenrad/"
	)
	var bare := OS.get_cmdline_user_args().has("leer")
	(load("res://tools/dev/rides/wheel_map.gd") as GDScript).call(&"use", not bare)
	change_scene_to_file("res://src/world/world.tscn")
	await run.call(&"start")
	quit()
