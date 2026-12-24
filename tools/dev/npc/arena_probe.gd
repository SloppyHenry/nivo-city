extends SceneTree
## Looks at the concert arena of the map, or at one put up for the test: walks from the
## forecourt to the floor, takes pictures and frame times. Needs the model
## `assets/models/arena/konzertarena.glb`.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/npc/arena_probe.gd
## With `menue` at the end it starts like the main menu (build_world.tscn), on the terrain of the
## map; then only the ground, a few pictures and the walk, no frame times.
## `bilder` leaves out the frame times, `moebel` takes only the pictures of furniture and seats
## and sits down.
## Pictures: `.tmp/shots/arena/`. End: "ARENA ERGEBNIS ok|FEHLER".


func _initialize() -> void:
	var run := (load("res://tools/dev/npc/arena_probe_lauf.gd") as GDScript).new() as Node
	root.add_child(run)
	(load("res://tools/dev/innenraum/innen_start.gd") as GDScript).call(&"isolate", "user://arena/")
	run.call(&"add_to_map")
	var menu := OS.get_cmdline_user_args().has("menue")
	run.set(&"menu", menu)
	change_scene_to_file(
		"res://src/build/build_world.tscn" if menu else "res://src/world/world.tscn"
	)
	await run.call(&"start")
	quit()
