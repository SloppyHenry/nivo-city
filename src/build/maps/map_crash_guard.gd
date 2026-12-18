class_name MapCrashGuard
extends RefCounted
## Notices an editor that wasn't closed cleanly: on opening a marker file names the
## autosave folder, a clean close removes it. If the marker is still there on the next
## start and its autosave is newer than the marker, loading that autosave is offered.

const MARKER := "user://karten/.editor_offen.json"


## Marks the editor as open with autosave folder [param autosave_dir].
static func open(autosave_dir: String, marker: String = MARKER) -> void:
	DirAccess.make_dir_recursive_absolute(marker.get_base_dir())
	var f := FileAccess.open(marker, FileAccess.WRITE)
	if f != null:
		var now := int(Time.get_unix_time_from_system())
		f.store_string(JSON.stringify({"autosave": autosave_dir, "zeit": now}))


## Clean close: the marker goes.
static func close(marker: String = MARKER) -> void:
	if FileAccess.file_exists(marker):
		DirAccess.remove_absolute(marker)


## Autosave folder to offer after a crash; "" if the last close was clean or nothing
## was saved since the editor opened.
static func pending(marker: String = MARKER) -> String:
	if not FileAccess.file_exists(marker):
		return ""
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(marker))
	if not raw is Dictionary:
		return ""
	var dir := str((raw as Dictionary).get("autosave", ""))
	var file := dir.path_join(MapData.FILE)
	if dir.is_empty() or not FileAccess.file_exists(file):
		return ""
	var since := int((raw as Dictionary).get("zeit", 0))
	return dir if FileAccess.get_modified_time(file) >= since else ""
