extends SceneTree
## The big wheel in the map editor, with the house tool as a player uses it: ghost, place, too
## close, turn, demolish, undo, save.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/rides/wheel_editor.gd
## Pictures: `.tmp/shots/sh_rad_*.png`. End: "SH ERGEBNIS n/m".


func _initialize() -> void:
	var free := load("res://tools/dev/innenraum/innen_start.gd") as GDScript
	free.call(&"isolate", "user://riesenrad/")
	GameContext.play_only = false
	(load("res://tools/dev/rides/wheel_map.gd") as GDScript).call(&"use", false)
	change_scene_to_file("res://src/build/build_world.tscn")
	while current_scene == null or current_scene.get_node_or_null("BuildMode") == null:
		await process_frame
	process_frame.connect(func() -> void: free.call(&"free_run"))
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var run := (load("res://tools/dev/rides/wheel_editor_run.gd") as GDScript).new() as RefCounted
	quit(await run.call(&"run", self))
