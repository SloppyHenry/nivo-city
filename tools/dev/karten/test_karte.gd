class_name TestKarte
extends RefCounted
## Test helper: input tests save into their own directory instead of the player's library.


## Redirect the library to a test directory and name the open map below it.
static func setup(bm: Node, suffix: String) -> void:
	MapLibrary.root = "user://karten_%s_test" % suffix
	bm.get("roads").session.map_id = "testkarte"


## Folder of the test map.
static func dir() -> String:
	return MapLibrary.user_dir("testkarte")


## Delete the test map and test directory (including subfolders like autosave).
static func cleanup() -> void:
	_remove_tree(MapLibrary.root)


static func _remove_tree(path: String) -> void:
	for sub: String in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(sub))
	for f: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)
