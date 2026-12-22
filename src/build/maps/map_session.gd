class_name MapSession
extends RefCounted
## Session of the open map in build mode: ID, change state and
## all paths between map menu, saving and the game. Pure logic plus router.

## The change state changed (status line in the dock).
signal changed

## Map currently being edited.
var map: MapData
## Folder name under `user://karten`; "" = the bundled Neontal map.
var map_id: String = ""
## The map was changed since the last save.
var dirty: bool = false
## Why the last [method new_map] failed (empty after success).
var last_errors: Array[String] = []


func _init(active_map: MapData) -> void:
	map = active_map
	_adopt_active_dir()


## Takes the ID from [member MapSource.active_dir] (after a scene change).
func _adopt_active_dir() -> void:
	var dir := MapSource.active_dir
	if dir.is_empty():
		return
	var prefix := MapLibrary.root + "/"
	if not dir.begins_with(prefix):
		return
	var parts := dir.trim_prefix(prefix).split("/")
	if not parts.is_empty() and MapStore.is_valid_name(parts[0]):
		map_id = parts[0]


## Display name of the map (for status line and input fields).
func display_name() -> String:
	return "" if map == null else map.map_name


## Called from [signal BuildHistory.changed]; marks unsaved changes.
func mark_dirty() -> void:
	if dirty:
		return
	dirty = true
	changed.emit()


## Saves the map under its ID, including the preview image. False without an ID.
func save() -> bool:
	if map == null or map_id.is_empty():
		return false
	var dir := MapLibrary.user_dir(map_id)
	if dir.is_empty() or not MapStore.save_map(map, dir):
		return false
	MapPreview.save(map, dir)
	_set_saved()
	return true


## Stores the map under a new display name; returns the new ID or "".
func save_as(display_name: String) -> String:
	if map == null or display_name.is_empty():
		return ""
	var id := MapLibrary.save_as(map, display_name)
	if id.is_empty():
		return ""
	map_id = id
	MapPreview.save(map, MapLibrary.user_dir(id))
	_set_saved()
	return id


## Creates map [kind], saves it and (except in tests) reloads the world. On failure the
## open map stays as it was and [member last_errors] says why.
func new_map(
	kind: StringName, size_km: int, seed: int, display_name: String, reload: bool = true
) -> String:
	last_errors = []
	var created := MapTemplates.create(kind, size_km, seed, display_name)
	var id := MapLibrary.save_as(created, display_name)
	if id.is_empty():
		last_errors.assign(MapStore.last_errors)
		if last_errors.is_empty():
			last_errors.append("Ordner unter %s nicht beschreibbar" % MapLibrary.root)
		return ""
	map = created
	map_id = id
	MapPreview.save(created, MapLibrary.user_dir(map_id))
	_set_saved()
	if reload:
		to_game(MapLibrary.user_dir(map_id))
	return map_id


## Map [param id] was deleted: if it is the open one it has no folder any more. Without this
## the next autosave would bring the folder back without its `karte.json`.
func forget(id: String) -> void:
	if id.is_empty() or id != map_id:
		return
	map_id = ""
	dirty = true
	changed.emit()


## Loads saved map [id] into game and build mode; "" = Neontal.
func load_into_game(id: String) -> void:
	var dir := "" if id.is_empty() else MapLibrary.user_dir(id)
	if not id.is_empty() and dir.is_empty():
		return
	to_game(dir)


## Loads a newer autosave of the same map (entry in the map menu).
func load_autosave(id: String) -> void:
	var dir := MapLibrary.user_dir(id)
	if not dir.is_empty():
		to_game(dir.path_join("autosave"))


## Switches the whole world to [dir] and restarts the build scene.
func to_game(dir: String) -> void:
	MapSource.active_dir = dir
	MapSource.reset()
	# In unit tests without a running scene there is no fade for the scene change.
	if SceneRouter.is_inside_tree() and SceneRouter.get_tree().current_scene != null:
		SceneRouter.go_to(SceneRouter.BUILD_WORLD)


func _set_saved() -> void:
	if not dirty:
		return
	dirty = false
	changed.emit()
