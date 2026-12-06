extends SceneTree
## Loads (compiles) every .gd and .tscn file under res://src and res://tests.
## Call: godot --headless --path . -s res://tools/parse_all.gd
## Exit code 1 as soon as a file can't be loaded.

const ROOTS: PackedStringArray = ["res://src", "res://tests"]


func _initialize() -> void:
	var errors: int = 0
	var checked: int = 0
	for root: String in ROOTS:
		for path: String in _collect(root):
			checked += 1
			var resource: Resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
			if resource == null:
				errors += 1
				print("  PARSE-FEHLER  %s" % path)
	print("Geprüft: %d Dateien, Fehler: %d" % [checked, errors])
	quit(1 if errors > 0 else 0)


func _collect(dir_path: String) -> PackedStringArray:
	var result: PackedStringArray = []
	for file_name: String in DirAccess.get_files_at(dir_path):
		if file_name.ends_with(".gd") or file_name.ends_with(".tscn"):
			result.append(dir_path.path_join(file_name))
	for sub: String in DirAccess.get_directories_at(dir_path):
		result.append_array(_collect(dir_path.path_join(sub)))
	return result
