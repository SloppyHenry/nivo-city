extends SceneTree
## Pictures of every pub, bar and club on the map at night, from outside and inside, with the
## number of people shown and the frame time; ends with one evening of a player: sit down,
## get up, dance, drink.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/npc/nacht_haeuser.gd [name …]
## Pictures: `.tmp/shots/nacht/`. End: "NACHT ERGEBNIS ok|FEHLER".


func _initialize() -> void:
	var run := (load("res://tools/dev/npc/nacht_haeuser_lauf.gd") as GDScript).new() as Node
	root.add_child(run)
	(load("res://tools/dev/innenraum/innen_start.gd") as GDScript).call(&"isolate", "user://nacht/")
	change_scene_to_file("res://src/world/world.tscn")
	await run.call(&"start")
	quit()
