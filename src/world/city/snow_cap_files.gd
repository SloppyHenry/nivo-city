class_name SnowCapFiles
extends RefCounted
## Finished snow caps of the building models on disk, next to [BuildingMeshCache] and with the
## same names. Reading a big house back from the graphics card stops the game for up to 300 ms;
## with the file the caps come from a worker thread when snow falls.

const DIR := "user://cache/schnee"
## Raise when [method SnowCaps.build_arrays] changes.
const VERSION := 1
const END := ".caps%d" % VERSION
## Where the caps of a mesh lie (meta of the near mesh).
const META := &"snow_file"
## Models baked at a time: each holds a copy of its mesh.
const MOST_TASKS := 6

static var _tasks: PackedInt64Array = []


## Notes at [param near] where its caps belong; [param cache] is its file in [BuildingMeshCache].
static func tag(near: ArrayMesh, cache: String) -> void:
	if near != null:
		near.set_meta(META, DIR.path_join(cache.get_file().get_basename() + END))


static func path_of(mesh: Mesh) -> String:
	return str(mesh.get_meta(META, ""))


## Mesh arrays of the caps in [param path], empty if the model carries no snow; null without a
## usable file. Runs on worker threads.
static func read(path: String) -> Variant:
	if path.is_empty() or not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return null
	var arrays: Variant = f.get_var()
	return arrays if arrays is Array else null


## Stores [param arrays] in [param path]. Runs on worker threads.
static func write(path: String, arrays: Array) -> void:
	if path.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(DIR)
	var tmp := path + ".tmp"
	var f := FileAccess.open_compressed(tmp, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return
	f.store_var(arrays)
	f.close()
	DirAccess.rename_absolute(tmp, path)


## Builds and stores the caps of the new model [param near] in the background.
static func bake(near: ArrayMesh, mode: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	while _tasks.size() >= MOST_TASKS:
		WorkerThreadPool.wait_for_task_completion(_tasks[0])
		_tasks.remove_at(0)
	var path := path_of(near)
	var surfaces: Array = []
	for s: int in near.get_surface_count():
		surfaces.append(near.surface_get_arrays(s))
	_tasks.append(
		WorkerThreadPool.add_task(
			func() -> void: write(path, SnowCaps.build_arrays(surfaces, mode))
		)
	)


## Deletes caps whose model is no longer in [BuildingMeshCache]; number of deleted files.
static func sweep() -> int:
	if not DirAccess.dir_exists_absolute(DIR):
		return 0
	var removed := 0
	for f: String in DirAccess.get_files_at(DIR):
		var model := BuildingMeshCache.DIR.path_join(f.trim_suffix(END) + ".res")
		if not f.ends_with(END) or not FileAccess.file_exists(model):
			removed += int(DirAccess.remove_absolute(DIR.path_join(f)) == OK)
	return removed
