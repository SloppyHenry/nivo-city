class_name MapSource
extends RefCounted
## Source of the city data for the game: the default plan
## (`res://resources/city/street_plan.json`) comes from the map "Neontal"
## (`res://resources/karten/neontal/karte.json`). [member active_dir] allows
## loading another map from `user://karten`. On errors Neontal is the fallback.

## The plan the map replaces.
const LEGACY_PLAN := "res://resources/city/street_plan.json"
## Bundled map Neontal.
const NEONTAL_DIR := "res://resources/karten/neontal"

## Switch: false = always the old path (e.g. for the equality test).
static var enabled: bool = true
## Folder name of the active map; "" = bundled map Neontal.
static var active_dir: String = ""
## Last error while loading [member active_dir].
static var last_error: String = ""
static var _cache: Dictionary = {}

## Name players see for the bundled city. Stored data (map files, saves, servers)
## keeps the old name "Neontal" so nothing breaks; it is mapped here for display.
const DISPLAY_NAME := "Nivo"
const LEGACY_NAME := "Neontal"


## Map name for display: the old stored name "Neontal" becomes "Nivo".
static func display_name(stored: String) -> String:
	return DISPLAY_NAME if stored == LEGACY_NAME else stored


## The map for [plan_path]; null = old path applies (other plan, switched off, error).
static func map_for(plan_path: String) -> MapData:
	if not enabled or plan_path != LEGACY_PLAN:
		return null
	var dir := active_dir if not active_dir.is_empty() else NEONTAL_DIR
	if not _cache.has(dir):
		_load(dir)
	var map := _cache[dir] as MapData
	GroundOpenings.use(map)
	return map


static func _load(dir: String) -> void:
	last_error = ""
	var map := MapStore.load_map(dir)
	if map == null:
		last_error = "; ".join(MapStore.last_errors)
		if last_error.is_empty():
			last_error = "Karte nicht ladbar: %s" % dir
		if dir != NEONTAL_DIR:
			push_warning("MapSource: %s nicht ladbar, Rückfall auf Neontal: %s" % [dir, last_error])
			map = MapStore.load_map(NEONTAL_DIR)
		if map == null:
			push_warning("MapSource: Neontal nicht ladbar: %s" % last_error)
	_cache[dir] = map


## Drop the cache (after converting, on map change or in tests).
static func reset() -> void:
	_cache.clear()
	last_error = ""


## Removed generator buildings (centers): map, otherwise the file next to the plan.
static func removed_buildings(plan_path: String) -> Array[Vector2]:
	var m := map_for(plan_path)
	if m == null:
		return BuildingOverrides.load_removed(BuildingOverrides.path_for(plan_path))
	var out: Array[Vector2] = []
	for r: Dictionary in m.buildings_removed:
		out.append(Vector2(float(r["x"]), float(r["z"])))
	return out


## Districts painted over single blocks ([member MapData.districts]).
static func districts(plan_path: String) -> Array[Dictionary]:
	var map := map_for(plan_path)
	var out: Array[Dictionary] = []
	if map != null:
		out.assign(map.districts)
	return out


## Placed buildings {key, x, z, rot}: map, otherwise the file next to the plan.
static func placed_buildings(plan_path: String) -> Array[Dictionary]:
	var m := map_for(plan_path)
	if m == null:
		return BuildingOverrides.load_entries(BuildingOverrides.path_for(plan_path))
	var out: Array[Dictionary] = []
	for e: Dictionary in m.buildings_placed:
		var entry := {"key": str(e["key"]), "x": float(e["x"]), "z": float(e["z"])}
		entry["rot"] = float(e["rot"])
		if e.has(HouseKind.FIELD):
			entry[HouseKind.FIELD] = e[HouseKind.FIELD]
		out.append(entry)
	return out


## Green {areas, objects} in the structure of [GreeneryData.load_file]; null = old path.
static func greenery(plan_path: String) -> Variant:
	var m := map_for(plan_path)
	if m == null:
		return null
	var objects: Array[Dictionary] = []
	for o: Dictionary in m.greenery_objects:
		var e := o.duplicate()
		e["key"] = TreeModels.current(str(o.get("key", "")))
		objects.append(e)
	return {"areas": m.greenery_areas, "objects": objects}


## Whether the map behind [param plan_path] has hills or water of its own.
static func has_terrain(plan_path: String) -> bool:
	var m := map_for(plan_path)
	return m != null and not m.terrain.is_empty()
