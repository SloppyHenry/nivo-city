class_name PlanCache
extends RefCounted
## Disk cache for the city's planning result (`user://cache/`).
## The key is a hash of [constant CACHE_VERSION], map content,
## plan files and GLB sizes. Whoever changes the planning or meshing bumps
## CACHE_VERSION ([code]test_cache_equal[/code] catches it otherwise).
## An unreadable or mismatching cache is deleted, never a crash.

## Format version of the file; bump when the structure changes.
const FORMAT := 1
const DIR := "user://cache"
const MAGIC := "NPC1"
## Bump on every change to planners, street mesher, graph or lamp layout.
const CACHE_VERSION := 78
const MODELS := "res://assets/models"

static var _models := ""


## Key for [plan_path] with the currently active map.
static func key_for(plan_path: String) -> String:
	var parts: PackedStringArray = [
		str(FORMAT), str(CACHE_VERSION), plan_path, MapSource.active_dir
	]
	var map_file := (
		MapSource.NEONTAL_DIR if MapSource.active_dir.is_empty() else MapSource.active_dir
	)
	parts.append(FileAccess.get_sha256(map_file.path_join(MapData.FILE)))
	for f: String in _files(plan_path.get_base_dir(), [".json"]):
		if f.begins_with(plan_path.get_basename()):
			parts.append(f + FileAccess.get_sha256(f))
	parts.append(_models_part())
	# The dedicated server plans from this file instead of the (missing) GLBs.
	parts.append(FileAccess.get_sha256(BuildingMeta.FILE))
	parts.append(FileAccess.get_sha256(PlanRects.FILE))
	return "\n".join(parts).sha256_text()


## Stored result for [key]; empty if missing, mismatching or damaged.
static func read(map_name: String, key: String, kind: String = "city") -> Dictionary:
	var path := _path(map_name, kind)
	if not FileAccess.file_exists(path):
		return {}
	var bytes := FileAccess.get_file_as_bytes(path)
	var raw: Variant = bytes_to_var(bytes) if bytes.size() > 8 else null
	if (
		raw is Dictionary
		and raw.get("magic") == MAGIC
		and raw.get("key") == key
		and raw.get("data") is Dictionary
	):
		return raw["data"]
	DirAccess.remove_absolute(path)  # broken or outdated
	return {}


## Saves [data] atomically (.tmp first, then rename); false on error.
static func write(map_name: String, key: String, data: Dictionary, kind: String = "city") -> bool:
	DirAccess.make_dir_recursive_absolute(DIR)
	var path := _path(map_name, kind)
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(var_to_bytes({"magic": MAGIC, "key": key, "data": data}))
	f.close()
	return DirAccess.rename_absolute(tmp, path) == OK


## GLB names and sizes; once per process (the directory walk costs ~0.5 s).
static func _models_part() -> String:
	if _models.is_empty():
		var rows := PackedStringArray()
		for f: String in _files(MODELS, [".glb"]):
			rows.append("%s:%d" % [f, _length(f)])
		_models = "\n".join(rows)
	return _models


static func _path(map_name: String, kind: String) -> String:
	# Map folder in the name: maps with the same name (Neontal copy) don't overwrite each other.
	var where := MapSource.active_dir.md5_text().left(8)
	return DIR.path_join("%s_%s_%s.cache" % [kind, map_name.validate_filename(), where])


## Name of the active map for the file name (empty = Neontal).
static func active_map() -> String:
	var n := MapSource.active_dir.get_file()
	return "neontal" if n.is_empty() else n


static func _length(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	return 0 if f == null else f.get_length()


## Files with one of the extensions under [dir], recursive, sorted.
static func _files(dir: String, exts: Array[String]) -> PackedStringArray:
	var out := PackedStringArray()
	for f: String in DirAccess.get_files_at(dir):
		for e: String in exts:
			if f.ends_with(e):
				out.append(dir.path_join(f))
	for d: String in DirAccess.get_directories_at(dir):
		if BuildingAssets.is_figure_group(d):
			continue
		out.append_array(_files(dir.path_join(d), exts))
	out.sort()
	return out
