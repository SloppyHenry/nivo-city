extends SceneTree
## The DJ desk of the techno club: takes the place, sets light and sound by keys and card through
## the server, and leaves again.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/npc/pult.gd
## Pictures: `.tmp/shots/pult/`. End: "PULT ERGEBNIS ok|FEHLER".


func _initialize() -> void:
	var run := (load("res://tools/dev/npc/pult_lauf.gd") as GDScript).new() as Node
	root.add_child(run)
	(load("res://tools/dev/innenraum/innen_start.gd") as GDScript).call(&"isolate", "user://nacht/")
	change_scene_to_file("res://src/world/world.tscn")
	await run.call(&"start")
	quit()
