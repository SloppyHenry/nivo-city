extends SceneTree
## Writes the seats of the concert arena from its GLB for [BuildingPlaces]. Run after a new
## model: godot --headless --path . --script tools/dev/start.gd -- res://tools/dev/arena_plaetze.gd


func _initialize() -> void:
	var reader: GDScript = load("res://tools/dev/building_meta_run.gd")
	var text := str((reader.call(&"places", Arena.MODEL) as Dictionary).get("plaetze", ""))
	var file := FileAccess.open(BuildingPlaces.OWN_FILES[Arena.MODEL], FileAccess.WRITE)
	file.store_string(text + "\n")
	file.close()
	print("ARENA PLAETZE %d" % BuildingPlaces.decode_seats(text).size())
	quit()
