extends SceneTree
## Frame time at fixed places of the city at half past eleven: in front of every pub, bar
## and club, at the ship and at a few places without one. Runs on any state of the map, so two
## states can be compared.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/npc/nacht_bildrate.gd
## Lines "RATE <place> <median ms> <p95 ms> <draw calls> <primitives> <load>".


func _initialize() -> void:
	# Applying the window mode can run this while the autoloads are still set up.
	await create_timer(0.2).timeout
	var run := (load("res://tools/dev/npc/nacht_bildrate_lauf.gd") as GDScript).new() as Node
	root.add_child(run)
	(load("res://tools/dev/innenraum/innen_start.gd") as GDScript).call(&"isolate", "user://nacht/")
	change_scene_to_file("res://src/world/world.tscn")
	await run.call(&"measure")
	quit()
