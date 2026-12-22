extends SceneTree
## Scale of the rooms: a small and a large home, a bought flat, a hallway and the stair
## doors, always from the same spots, to compare before and after a change of the sizes.
##   godot --path . --resolution 1280x720 \
##     --script tools/dev/start.gd -- res://tools/dev/innenraum/raum_massstab.gd
## Images: .gyro_tmp/shots/raum_massstab/*.png. End: "RAUM MASSSTAB ERGEBNIS".

const SHOTS := "res://.gyro_tmp/shots/raum_massstab/"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", SHOTS)
	SaveGame.root = "user://spielstaende_massstab"
	DirAccess.make_dir_recursive_absolute(SaveGame.root)
	for f: String in DirAccess.get_files_at(SaveGame.root):
		DirAccess.remove_absolute(SaveGame.root.path_join(f))
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var lauf: Node = (load("res://tools/dev/innenraum/raum_massstab_lauf.gd") as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start")
	quit()
