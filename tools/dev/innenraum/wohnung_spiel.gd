extends SceneTree
## Apartments behind the doors in the real game: rides to a floor of a tower and a
## generated house, photographs the doors, walks into an apartment, looks out of the
## window and back into the hallway.
##   godot --path . --resolution 1280x720 --script tools/dev/innenraum/wohnung_spiel.gd
## Images: user://wohnung_spiel/*.png. End: "WOHNUNG SPIEL ERGEBNIS".

const SHOTS := "user://wohnung_spiel/"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", SHOTS)
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var lauf: Node = (load("res://tools/dev/innenraum/wohnung_spiel_lauf.gd") as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start")
	quit()
