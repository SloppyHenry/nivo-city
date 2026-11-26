class_name TestTmp
extends RefCounted
## Testverzeichnis für Karten: Tests schreiben nie in die echte Bibliothek des Spielers.

const ROOT := "user://karten_test"


## Löscht [constant ROOT] samt allem darunter.
static func clean() -> void:
	_remove_tree(ROOT)


static func _remove_tree(path: String) -> void:
	for sub: String in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(sub))
	for f: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)
