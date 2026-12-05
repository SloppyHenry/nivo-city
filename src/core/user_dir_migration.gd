class_name UserDirMigration
extends RefCounted
## Einmalige Übernahme der Nutzerdaten aus dem Ordner eines früheren Spielnamens,
## damit Einstellungen, eigene Karten und Caches erhalten bleiben.

## Frühere Spielnamen, neuester zuerst.
const OLD_NAMES: Array[String] = ["Lowlight", "Neon Pixel City"]


## Kopiert den alten Ordner, solange der neue noch keine Einstellungen hat.
static func run() -> void:
	var new_dir: String = OS.get_user_data_dir()
	if FileAccess.file_exists(new_dir.path_join("settings.cfg")):
		return
	for old_name: String in OLD_NAMES:
		var old_dir: String = new_dir.get_base_dir().path_join(old_name)
		if DirAccess.dir_exists_absolute(old_dir):
			_copy_tree(old_dir, new_dir)
			return


static func _copy_tree(from: String, to: String) -> void:
	DirAccess.make_dir_recursive_absolute(to)
	for file: String in DirAccess.get_files_at(from):
		var target: String = to.path_join(file)
		if not FileAccess.file_exists(target):
			DirAccess.copy_absolute(from.path_join(file), target)
	for sub: String in DirAccess.get_directories_at(from):
		_copy_tree(from.path_join(sub), to.path_join(sub))
