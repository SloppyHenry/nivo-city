class_name PlanCache
extends RefCounted
## Disk cache for the city's planning result (`user://cache/`).
## The city's key ([method key_for]) is a hash of [constant CACHE_VERSION], map content and
## plan files; the models it asked for are checked separately ([ModelUse]). Streets have
## their own key ([method street_key]): houses, plants and their models do not touch them.
## Whoever changes the planning or meshing bumps CACHE_VERSION
## ([code]test_cache_equal[/code] catches it otherwise).
## An unreadable or mismatching cache is deleted, never a crash.

## Format version of the file; bump when the structure changes.
const FORMAT := 1
const DIR := "user://cache"
const MAGIC := "NPC1"
## Bump on every change to planners, street mesher, graph or lamp layout.
const CACHE_VERSION := 105
## Modelled bridge and tunnel parts: the street mesher leaves out what they show.
const STREET_KITS := "res://resources/models"
## Map fields no street, lamp or track depends on. A new field counts until it is listed here.
const NOT_STREETS: Array[String] = [
	"version",
	"braucht",
	"name",
	"startwert",
	"spieler_start",
	"starts",
	"gebaeude",
	"gruen",
	"props",
	"viertel",
	"orte",
	"zonen",
]

## Source folders whose content decides what a plan looks like.
const CODE_DIRS: Array[String] = ["res://src/world", "res://src/core", "res://native/bin"]

## Stamp of the code, see [method code_stamp]; empty until asked.
static var _stamp := ""
## Hash of the street part per sha256 of a map file.
static var _street_parts: Dictionary[String, String] = {}


## City key for [plan_path] with the currently active map.
static func key_for(plan_path: String) -> String:
	return _key(plan_path, FileAccess.get_sha256(_map_file()))


## Key of streets, lamps and tracks: only the map fields they are made of.
static func street_key(plan_path: String) -> String:
	var parts: PackedStringArray = [_key(plan_path, _street_part(_map_file()))]
	for f: String in _files(STREET_KITS, [".glb"]):
		parts.append("%s:%d" % [f, _length(f)])
	return "\n".join(parts).sha256_text()


static func _key(plan_path: String, map_part: String) -> String:
	var parts: PackedStringArray = [
		str(FORMAT), str(CACHE_VERSION), plan_path, MapSource.active_dir, map_part
	]
	parts.append(code_stamp())
	for f: String in _files(plan_path.get_base_dir(), [".json"]):
		if f.begins_with(plan_path.get_basename()):
			parts.append(f + FileAccess.get_sha256(f))
	return "\n".join(parts).sha256_text()


## Run from the project, a cache must not outlive the code that made it: branches share the
## user folder and may carry the same [constant CACHE_VERSION]. Exported games keep the version.
static func code_stamp() -> String:
	if not OS.has_feature("editor"):
		return ""
	if _stamp.is_empty():
		var parts := PackedStringArray()
		for dir: String in CODE_DIRS:
			for f: String in _files(dir, [".gd", ".so", ".dylib", ".dll"]):
				parts.append(f + FileAccess.get_sha256(f))
		_stamp = "\n".join(parts).sha256_text()
	return _stamp


static func _map_file() -> String:
	var dir := MapSource.NEONTAL_DIR if MapSource.active_dir.is_empty() else MapSource.active_dir
	return dir.path_join(MapData.FILE)


## Hash of the map [param file] without [constant NOT_STREETS].
static func _street_part(file: String) -> String:
	var sha := FileAccess.get_sha256(file)
	if not _street_parts.has(sha):
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
		if not raw is Dictionary:
			return sha
		var map := raw as Dictionary
		for field: String in NOT_STREETS:
			map.erase(field)
		_street_parts[sha] = JSON.stringify(map, "", true, true).sha256_text()
	return _street_parts[sha]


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
