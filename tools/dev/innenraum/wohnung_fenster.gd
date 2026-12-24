extends SceneTree
## Windows of apartments in the real game: the facade in front of an apartment, then its
## rooms with the same windows, always from the same spots to compare two versions.
##   godot --path . --resolution 1280x720 \
##     --script tools/dev/start.gd -- res://tools/dev/innenraum/wohnung_fenster.gd
## Images: .gyro_tmp/shots/wohnung_fenster/*.png. End: "WOHNUNG FENSTER ERGEBNIS".

const SHOTS := "res://.gyro_tmp/shots/wohnung_fenster/"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", SHOTS)
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var lauf: Node = (load("res://tools/dev/innenraum/wohnung_fenster_lauf.gd") as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start")
	quit()
