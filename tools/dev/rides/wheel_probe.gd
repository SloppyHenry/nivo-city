extends SceneTree
## Tries out the big wheel in the game on a small map of its own: up the stairs, on, once round,
## off, the desk of the operator, pictures and frame times.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/rides/wheel_probe.gd [part …]
## Parts: weg, fahrt, pult, raeume, bilder, zeit (default: all). `leer`: the same map without it.
## `neontal`: the wheel of the bundled city instead (parts weg, fahrt, umgebung, bilder, zeit).
## Pictures: `.tmp/shots/riesenrad/`. End: "RIESENRAD ERGEBNIS ok|FEHLER".


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var city := args.has("neontal")
	var file := "wheel_city_run.gd" if city else "wheel_run.gd"
	var run := (load("res://tools/dev/rides/" + file) as GDScript).new() as Node
	root.add_child(run)
	(load("res://tools/dev/innenraum/innen_start.gd") as GDScript).call(
		&"isolate", "user://riesenrad/"
	)
	var bare := args.has("leer")
	var map := load("res://tools/dev/rides/wheel_map.gd") as GDScript
	map.call(&"use_city" if city else &"use", not bare)
	map.call(&"start_game", self)
	await run.call(&"start")
	quit()
