extends SceneTree
## Writes the height of every building model (height of its bounding box, in m)
## to `native/rust/src/mobil/hoehen.json` for the 3D city map of NivOS
## (docs/concepts/PHASE4_MOBIL.md). Run it after new models: those missing from the table are
## measured when a map loads ([ModelHeights]), which reads the whole model from disk:
## godot --headless --path . \
##     --script tools/dev/start.gd -- res://tools/dev/karten/modell_hoehen.gd

const META := "res://resources/world/building_meta.json"
const OUT := "res://native/rust/src/mobil/hoehen.json"


func _initialize() -> void:
	await process_frame
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(META))
	var keys: Array = (meta["models"] as Dictionary).keys()
	var out := {}
	for key: String in keys:
		var height := ModelHeights.measure(key)
		if not is_nan(height):
			out[key] = height
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "\t", true) + "\n")
	print("Höhen: %d Modelle" % out.size())
	quit()
