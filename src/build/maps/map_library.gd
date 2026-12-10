class_name MapLibrary
extends RefCounted
## Map library: lists and manages folders under `user://karten/`.
## Pure logic; all paths are built through [MapStore.user_dir], never from raw input.

const PREVIEW := "vorschau.png"
## Library root; tests can use their own directory.
static var root: String = MapStore.USER_ROOT


## All player maps; broken maps appear with `ok = false` and an error text.
static func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not _valid_root() or not DirAccess.dir_exists_absolute(root):
		return out
	for folder: String in DirAccess.get_directories_at(root):
		if MapStore.is_valid_name(folder):
			out.append(_entry(folder))
	return out


static func _entry(id: String) -> Dictionary:
	var dir := user_dir(id)
	var file := dir.path_join(MapData.FILE)
	var stamp := 0
	if FileAccess.file_exists(file):
		stamp = int(FileAccess.get_modified_time(file))
	var entry := {
		"id": id,
		"name": id,
		"has_preview": FileAccess.file_exists(dir.path_join(PREVIEW)),
		"modified": stamp,
		"ok": true,
		"error": "",
	}
	var map := MapStore.load_map(dir)
	if map == null:
		entry["ok"] = false
		entry["error"] = "; ".join(MapStore.last_errors)
		return entry
	if not map.map_name.is_empty():
		entry["name"] = MapSource.display_name(map.map_name)
	if FileAccess.file_exists(dir.path_join(MapDownload.MARKER)):
		entry["name"] = "%s (vom Server)" % entry["name"]
	entry["info"] = info_for(map)
	return entry


## Short map data for selection lists: size in m, streets, houses.
static func info_for(map: MapData) -> Dictionary:
	return {
		"size": map.bounds.size,
		"streets": map.segments.size(),
		"houses": map.buildings_placed.size(),
	}


## Valid, unused ID from a display name (umlauts resolved, max. 40 characters).
static func make_id(display_name: String) -> String:
	var base := _slug(display_name)
	if base.is_empty():
		base = "karte"
	var candidate := base
	var n := 2
	while DirAccess.dir_exists_absolute(user_dir(candidate)):
		candidate = _with_suffix(base, n)
		n += 1
	return candidate


static func _slug(display_name: String) -> String:
	var s := display_name.to_lower()
	s = s.replace("ä", "ae").replace("ö", "oe").replace("ü", "ue").replace("ß", "ss")
	s = s.replace("á", "a").replace("é", "e").replace("è", "e")
	var out := ""
	var gap := false
	for ch: String in s:
		if "abcdefghijklmnopqrstuvwxyz0123456789_-".contains(ch):
			out += ch
			gap = false
		elif not gap:
			out += "_"
			gap = true
	out = _trim(out)
	return _trim(out.substr(0, 40))


static func _trim(s: String) -> String:
	var a := 0
	var b := s.length()
	while a < b and "-_".contains(s[a]):
		a += 1
	while b > a and "-_".contains(s[b - 1]):
		b -= 1
	return s.substr(a, b - a)


static func _with_suffix(base: String, n: int) -> String:
	var suffix := "_%d" % n
	return base.substr(0, maxi(1, 40 - suffix.length())) + suffix


## Safe map folder in the configured root directory; "" for an invalid name.
static func user_dir(id: String) -> String:
	if not _valid_root() or not MapStore.is_valid_name(id):
		return ""
	return root.path_join(id)


static func _valid_root() -> bool:
	return (
		MapStore.is_valid_name(root.trim_prefix("user://"))
		and root.begins_with("user://")
		and not root.contains("..")
	)


## Changes only the display name; the folder stays unchanged.
static func rename(id: String, new_display_name: String) -> bool:
	var dir := user_dir(id)
	if dir.is_empty() or new_display_name.is_empty():
		return false
	var map := MapStore.load_map(dir)
	if map == null:
		return false
	map.map_name = new_display_name
	return MapStore.save_map(map, dir)


## Deletes a map folder with its contents; only direct children of `user://karten`.
static func delete_map(id: String) -> bool:
	var dir := user_dir(id)
	if dir.is_empty() or not dir.begins_with(root + "/"):
		return false
	return _remove_dir(dir)


static func _remove_dir(dir: String) -> bool:
	if not DirAccess.dir_exists_absolute(dir):
		return false
	for file: String in DirAccess.get_files_at(dir):
		if (
			file.is_empty()
			or file == "."
			or file == ".."
			or file.contains("/")
			or file.contains("\\")
		):
			return false
		if DirAccess.remove_absolute(dir.path_join(file)) != OK:
			return false
	return DirAccess.remove_absolute(dir) == OK


## Saves the map under a new ID ("Save as"); "" on error.
static func duplicate_map(id: String, new_display_name: String) -> String:
	var src := user_dir(id)
	if src.is_empty() or new_display_name.is_empty():
		return ""
	var map := MapStore.load_map(src)
	if map == null:
		return ""
	var new_id := make_id(new_display_name)
	var dst := user_dir(new_id)
	if DirAccess.make_dir_recursive_absolute(dst) != OK:
		return ""
	for file: String in DirAccess.get_files_at(src):
		if not _copy_file(src.path_join(file), dst.path_join(file)):
			_remove_dir(dst)
			return ""
	map.map_name = new_display_name
	if not MapStore.save_map(map, dst):
		_remove_dir(dst)
		return ""
	return new_id


static func _copy_file(src: String, dst: String) -> bool:
	var from := FileAccess.open(src, FileAccess.READ)
	if from == null:
		return false
	var to := FileAccess.open(dst, FileAccess.WRITE)
	if to == null:
		from.close()
		return false
	while from.get_position() < from.get_length():
		to.store_buffer(from.get_buffer(65536))
	from.close()
	to.close()
	return true


## Stores [map] under a new display name; sets [member MapData.map_name].
static func save_as(map: MapData, display_name: String) -> String:
	if map == null or display_name.is_empty():
		return ""
	map.map_name = display_name
	var id := make_id(display_name)
	return id if MapStore.save_map(map, user_dir(id)) else ""
