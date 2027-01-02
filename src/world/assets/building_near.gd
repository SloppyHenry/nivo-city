class_name BuildingNear
extends RefCounted
## Near and mid meshes of the building models in memory. They have files of their own next to
## [BuildingMeshCache], so a model far away costs neither memory nor loading time; [NearStages]
## has them loaded in the background before they show and lets them go afterwards.

const DIR := "user://cache/modelle_nah"

## Model key -> [BuildingNearMeshes], and -> its file ("" = not stored, stays in memory).
static var _held := {}
static var _files := {}
static var _loading := {}


## File of the near meshes that belong to [param cache] ([BuildingMeshCache]).
static func file_of(cache: String) -> String:
	return DIR.path_join(cache.get_file())


## Registers model [param key]; [param meshes] null: still on disk only.
static func put(key: String, meshes: BuildingNearMeshes, file: String) -> void:
	_files[key] = file
	if meshes != null:
		_held[key] = _dressed(key, meshes)


## Meshes of [param key], loaded right now if need be; null for models without any.
static func of(key: String) -> BuildingNearMeshes:
	if _held.has(key):
		return _held[key]
	var file: String = _files.get(key, "")
	if file.is_empty():
		return null
	var res: Resource = null
	if _loading.erase(key):
		res = ResourceLoader.load_threaded_get(file)
	else:
		res = ResourceLoader.load(file, "", ResourceLoader.CACHE_MODE_IGNORE)
	var meshes := res as BuildingNearMeshes
	if meshes == null or meshes.near == null:
		DirAccess.remove_absolute(file)
		return BuildingAssets.rebuild(key)
	SurfaceMerger.share_material(meshes.near)
	SurfaceMerger.share_material(meshes.mid)
	SnowCapFiles.tag(meshes.near, file)
	_held[key] = _dressed(key, meshes)
	return meshes


static func _dressed(key: String, meshes: BuildingNearMeshes) -> BuildingNearMeshes:
	CityLook.worn(key, meshes.near)
	CityLook.worn(key, meshes.mid)
	return meshes


## true if [method of] answers without waiting; otherwise loading starts in the background.
static func is_ready(key: String) -> bool:
	var file: String = _files.get(key, "")
	if _held.has(key) or file.is_empty():
		return true
	if not _loading.has(key):
		_loading[key] = true
		var error := ResourceLoader.load_threaded_request(
			file, "", false, ResourceLoader.CACHE_MODE_IGNORE
		)
		if error != OK:
			_loading.erase(key)
			return true
	return ResourceLoader.load_threaded_get_status(file) != ResourceLoader.THREAD_LOAD_IN_PROGRESS


## Nobody shows [param key] close up any more: frees what can be loaded again.
static func let_go(key: String) -> void:
	if not _held.has(key) or str(_files.get(key, "")).is_empty():
		return
	SnowCapQueue.forget_mesh((_held[key] as BuildingNearMeshes).near)
	_held.erase(key)


static func clear() -> void:
	for key: String in _loading:
		ResourceLoader.load_threaded_get(_files[key])
	_loading.clear()
	_held.clear()
	_files.clear()


static func write(cache: String, meshes: BuildingNearMeshes) -> bool:
	DirAccess.make_dir_recursive_absolute(DIR)
	var file := file_of(cache)
	var tmp := file.get_basename() + ".tmp.res"
	if ResourceSaver.save(meshes, tmp) != OK:
		return false
	SnowCapFiles.tag(meshes.near, file)
	return DirAccess.rename_absolute(tmp, file) == OK


## Deletes files whose model is no longer in [BuildingMeshCache]; number of deleted files.
## Files younger than [param min_age] seconds stay: [method write] runs before the model's entry
## is stored, so another process may be about to add it.
static func sweep(min_age: int = BuildingMeshCache.TMP_SECONDS) -> int:
	if not DirAccess.dir_exists_absolute(DIR):
		return 0
	var removed := 0
	var now := int(Time.get_unix_time_from_system())
	for f: String in DirAccess.get_files_at(DIR):
		if FileAccess.file_exists(BuildingMeshCache.DIR.path_join(f)):
			continue
		var file := DIR.path_join(f)
		if now - int(FileAccess.get_modified_time(file)) >= min_age:
			removed += int(DirAccess.remove_absolute(file) == OK)
	return removed
