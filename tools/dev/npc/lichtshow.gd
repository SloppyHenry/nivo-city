extends SceneTree
## Light show of the clubs with lamps: compares it with the music heard, measures the frame
## time with and without it and films a build-up with drop in each club.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/npc/lichtshow.gd
## Pictures: `.tmp/shots/lichtshow/`. End: "LICHTSHOW ERGEBNIS ok|FEHLER".


func _initialize() -> void:
	var run := (load("res://tools/dev/npc/lichtshow_lauf.gd") as GDScript).new() as Node
	root.add_child(run)
	(load("res://tools/dev/innenraum/innen_start.gd") as GDScript).call(&"isolate", "user://nacht/")
	change_scene_to_file("res://src/world/world.tscn")
	await run.call(&"start")
	quit()
