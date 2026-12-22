extends SceneTree
## Pictures and measurements of snow and rain in the running game: ruts (fresh, driven once
## and often, filling up again), the ground behind a bus, a lobby, a bridge and the view
## from above, plus GPU and CPU times in both weathers.
##   godot --path . --resolution 1600x900 --script tools/dev/schnee/schnee_bilder.gd \
##     -- tag=nachher [nur=spuren,bus,lobby,bruecke,messen]
## Images: .tmp/schnee/<tag>_*.png (not committed). End: "SCHNEE fertig".


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", "user://schnee/")
	Engine.set_meta(&"weather_forced", "schnee")
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var lauf: Node = (load("res://tools/dev/schnee/schnee_lauf.gd") as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start")
	quit()
