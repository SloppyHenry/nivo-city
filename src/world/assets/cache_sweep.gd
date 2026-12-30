class_name CacheSweep
extends RefCounted
## Cleans up `user://cache`: plan and street caches of maps that no longer
## exist, leftovers of aborted writes, the old mesh folder
## (`meshes`, before [constant BuildingMeshCache.DIR]) and the old tile cache.
## Runs once per program start in the background ([method start]).

const DIR := "user://cache"
const OLD_DIRS: Array[String] = ["meshes", "tiles"]

static var _started := false


## Starts the cleanup once per process on a worker thread.
static func start() -> void:
	if _started:
		return
	_started = true
	var keep := known_places()
	WorkerThreadPool.add_task(func() -> void: sweep(DIR, keep), false, "CacheSweep")


## Location IDs (as in [method PlanCache._path]) of all existing maps.
static func known_places() -> Dictionary:
	var keep := {"".md5_text().left(8): true, MenuCity.CITY.md5_text().left(8): true}
	for d: String in DirAccess.get_directories_at(MapStore.RES_ROOT):
		keep[MapStore.RES_ROOT.path_join(d).md5_text().left(8)] = true
	for entry: Dictionary in MapLibrary.list():
		keep[MapLibrary.user_dir(String(entry["id"])).md5_text().left(8)] = true
	return keep


## Deletes everything outdated in [param dir]; returns the number of deleted files.
static func sweep(dir: String, keep: Dictionary) -> int:
	var removed := 0
	for f: String in DirAccess.get_files_at(dir):
		if stale_file(f, keep) and DirAccess.remove_absolute(dir.path_join(f)) == OK:
			removed += 1
	for old: String in OLD_DIRS:
		removed += remove_tree(dir.path_join(old))
	return removed + sweep_models()


## Cleans up the building models: outdated entries first, then the near meshes and snow caps
## that belonged to them; number of deleted files.
static func sweep_models() -> int:
	return BuildingMeshCache.sweep() + SnowCapFiles.sweep() + BuildingNear.sweep()


## true for `.tmp` leftovers, files without a location ID and those of foreign locations.
static func stale_file(name: String, keep: Dictionary) -> bool:
	if name.ends_with(".tmp"):
		return true
	if not name.ends_with(".cache"):
		return false
	var stem := name.get_basename()
	var place := stem.get_slice("_", stem.get_slice_count("_") - 1)
	if place.length() != 8 or not place.is_valid_hex_number():
		return true
	return not keep.has(place)


## Deletes [param dir] with its contents; number of deleted files.
static func remove_tree(dir: String) -> int:
	if not DirAccess.dir_exists_absolute(dir):
		return 0
	var n := 0
	for f: String in DirAccess.get_files_at(dir):
		if DirAccess.remove_absolute(dir.path_join(f)) == OK:
			n += 1
	for d: String in DirAccess.get_directories_at(dir):
		n += remove_tree(dir.path_join(d))
	DirAccess.remove_absolute(dir)
	return n
