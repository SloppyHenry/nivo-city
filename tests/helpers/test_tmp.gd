class_name TestTmp
extends RefCounted
## Test directory for maps: tests never write into the player's real library.

const ROOT := "user://karten_test"


## Deletes [constant ROOT] with everything below it.
static func clean() -> void:
	_remove_tree(ROOT)


static func _remove_tree(path: String) -> void:
	for sub: String in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(sub))
	for f: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)
