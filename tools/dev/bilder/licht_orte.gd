extends SceneTree
## Lighting pictures at fixed places of the city, one per quarter, a flat and two clubs, in
## clear weather, rain and snow. The same pictures before and after a change; see
## `licht_orte_lauf.gd` for the arguments. Needs a window.
##   godot --path . --resolution 1280x720 --script tools/dev/start.gd -- \
##     res://tools/dev/bilder/licht_orte.gd tag=vorher
## Pictures: `.tmp/shots/licht/<tag>_<place>_<weather>.png`. End: "LICHT ENDE".


func _initialize() -> void:
	var run := (load("res://tools/dev/bilder/licht_orte_lauf.gd") as GDScript).new() as Node
	root.add_child(run)
	(load("res://tools/dev/innenraum/innen_start.gd") as GDScript).call(&"isolate", "user://licht/")
	change_scene_to_file("res://src/world/world.tscn")
	await run.call(&"start")
	quit()
