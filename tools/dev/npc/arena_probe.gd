extends SceneTree
## Puts a concert arena on a free, level spot of the map and looks at it: walks from the
## forecourt to the floor, up to the gallery, takes pictures and frame times. Needs the model
## `assets/models/arena/konzertarena.glb`; a prop on the map wins over the free spot.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/npc/arena_probe.gd
## Pictures: `.tmp/shots/arena/`. End: "ARENA ERGEBNIS ok|FEHLER".


func _initialize() -> void:
	var run := (load("res://tools/dev/npc/arena_probe_lauf.gd") as GDScript).new() as Node
	root.add_child(run)
	(load("res://tools/dev/innenraum/innen_start.gd") as GDScript).call(&"isolate", "user://arena/")
	change_scene_to_file("res://src/world/world.tscn")
	await run.call(&"start")
	quit()
