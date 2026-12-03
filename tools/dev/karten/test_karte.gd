class_name TestKarte
extends RefCounted
## Testhilfe: Eingabetests speichern in ein eigenes Verzeichnis statt in die Bibliothek des Spielers.


## Bibliothek auf ein Testverzeichnis umlenken und die offene Karte darunter benennen.
static func setup(bm: Node, suffix: String) -> void:
	MapLibrary.root = "user://karten_%s_test" % suffix
	bm.get("roads").session.map_id = "testkarte"


## Ordner der Testkarte.
static func dir() -> String:
	return MapLibrary.user_dir("testkarte")


## Testkarte und Testverzeichnis (samt Unterordnern wie autosave) löschen.
static func cleanup() -> void:
	_remove_tree(MapLibrary.root)


static func _remove_tree(path: String) -> void:
	for sub: String in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(sub))
	for f: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)
