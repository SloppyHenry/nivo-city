extends SceneTree
## People and traffic in the real game: where people walk and at which height, dodge
## movements with frightened faces, punch and shove by the player, a parked car.
##   godot --path . --resolution 1280x720 --script tools/dev/npc/npc_spiel.gd
## Images: res://.tmp/shots/npc/*.png. End: "NPC ERGEBNIS ok|FEHLER (n)".


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", "user://npc_spiel/")
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var lauf: Node = (load("res://tools/dev/npc/npc_spiel_lauf.gd") as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start")
	quit()
