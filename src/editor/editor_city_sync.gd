@tool
class_name EditorCitySync
extends RefCounted
## Editor-only helper for rebuilding procedural city previews and syncing
## manual building/prop/start edits between the Godot 3D viewport and `karte.json`.


## Clears and rebuilds [param city] in editor preview mode with the chosen LOD.
static func rebuild_buildings(city: CityBuildings, lod: LodSwitch) -> void:
	for c: Node in city.get_children():
		city.remove_child(c)
		c.queue_free()
	lod.clear()
	city.islands.clear()
	city.placements.clear()
	city.kit.clear()
	if city.editor_preview:
		city.build()
		lod.force(city.editor_lod == 1)


## Lists all available map directories: bundled (`res://resources/karten/`) and user (`user://karten/`).
static func map_directories() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for root: String in [MapStore.RES_ROOT, MapStore.USER_ROOT]:
		if not DirAccess.dir_exists_absolute(root):
			continue
		for folder: String in DirAccess.get_directories_at(root):
			var dir := root.path_join(folder)
			if not FileAccess.file_exists(dir.path_join(MapData.FILE)):
				continue
			var label := MapSource.display_name(folder.capitalize())
			if root == MapStore.USER_ROOT:
				label = "%s (Eigene Karte)" % folder
			out.append({"label": label, "dir": dir, "folder": folder})
	return out


## Activates [param dir] in [MapSource] and rebuilds streets, buildings and manual layer.
static func switch_map(root: Node, dir: String) -> void:
	MapSource.active_dir = "" if dir == MapSource.NEONTAL_DIR else dir
	MapSource.reset()
	var streets := find_by_class(root, StreetBuilder) as StreetBuilder
	var buildings := find_by_class(root, CityBuildings) as CityBuildings
	var manual := find_by_class(root, EditorManualLayer) as EditorManualLayer
	if streets != null:
		streets.plan_path = StreetBuilder.PLAN
		streets.rebuild()
	if buildings != null:
		buildings.rebuild_editor_preview()
	if manual != null:
		manual.map_dir = dir
		manual.load_from_map()


## Returns the active map folder path (defaults to Neontal).
static func active_map_dir(override_dir: String = "") -> String:
	if not override_dir.is_empty():
		return override_dir
	return MapSource.NEONTAL_DIR if MapSource.active_dir.is_empty() else MapSource.active_dir


## Returns the first node matching [param type_ref] inside [param root], or null.
static func find_by_class(root: Node, type_ref: Variant) -> Node:
	if root == null:
		return null
	if is_instance_of(root, type_ref):
		return root
	for child: Node in root.get_children():
		var hit := find_by_class(child, type_ref)
		if hit != null:
			return hit
	return null
