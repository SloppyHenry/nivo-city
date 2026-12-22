extends SceneTree
## Writes the catalog of the map server (`native/map_mcp/data/catalog.json`).
##   godot --headless --path . -s tools/map_mcp/export_catalog.gd

const EXPORT := "res://tools/map_mcp/catalog_export.gd"


func _initialize() -> void:
	_run.call_deferred()


## Loads the game classes only now: they need the autoloads.
func _run() -> void:
	await process_frame
	var export: GDScript = load(EXPORT)
	var path: String = export.get("OUT")
	var data: Dictionary = export.call("build")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("catalog not writable: %s" % path)
		quit(1)
		return
	f.store_string(JSON.stringify(data, "\t", true) + "\n")
	f.close()
	print("MAP MCP catalog written: ", path)
	quit(0)
