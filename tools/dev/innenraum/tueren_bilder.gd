extends SceneTree
## Doors, frames and elevators inside: a home, a bought flat, hallways, stairwell, cabin and
## the hall of the post office, for a look after changing the door models.
##   godot --path . --resolution 1280x720 \
##     --script tools/dev/start.gd -- res://tools/dev/innenraum/tueren_bilder.gd
## Images: .gyro_tmp/shots/tueren_bilder/*.png. End: "TUEREN BILDER ERGEBNIS".

const SHOTS := "res://.gyro_tmp/shots/tueren_bilder/"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", SHOTS)
	SaveGame.root = "user://spielstaende_tueren"
	DirAccess.make_dir_recursive_absolute(SaveGame.root)
	for f: String in DirAccess.get_files_at(SaveGame.root):
		DirAccess.remove_absolute(SaveGame.root.path_join(f))
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var lauf: Node = (load("res://tools/dev/innenraum/tueren_bilder_lauf.gd") as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start")
	quit()
