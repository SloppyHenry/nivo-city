extends SceneTree
## Looks at both cinemas on a copy of the map: pictures of the rooms, a walk to a seat with a
## film in the hall, a car through the drive-in to a bay, frame times.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/kino/kino_probe.gd [part …]
## Parts: lumo, film, hof (default: all); leinwand: only the running film on every screen.
## For the film the browser program must be installed
## ([CinemaBrowser]). Pictures: `.tmp/shots/kino/`. End: "KINO ERGEBNIS ok|FEHLER".


func _initialize() -> void:
	var part := "leinwand" if "leinwand" in OS.get_cmdline_user_args() else "probe"
	var run := (load("res://tools/dev/kino/kino_%s_lauf.gd" % part) as GDScript).new() as Node
	root.add_child(run)
	(load("res://tools/dev/innenraum/innen_start.gd") as GDScript).call(&"isolate", "user://kino/")
	(load("res://tools/dev/kino/kino_karte.gd") as GDScript).call(&"use")
	change_scene_to_file("res://src/world/world.tscn")
	await run.call(&"start")
	quit()
