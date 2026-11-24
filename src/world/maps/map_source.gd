class_name MapSource
extends RefCounted
## Quelle der Stadtdaten für das Spiel: Der Standardplan
## (`res://resources/city/street_plan.json`) kommt ab B1 aus der Karte „Neontal“
## (`res://resources/karten/neontal/karte.json`). [member active_dir] erlaubt ab B6-B,
## eine andere Karte aus `user://karten` zu laden. Bei Fehlern gilt Neontal als Rückfall.

## Der Plan, den die Karte ersetzt.
const LEGACY_PLAN := "res://resources/city/street_plan.json"
## Mitgelieferte Karte Neontal.
const NEONTAL_DIR := "res://resources/karten/neontal"

## Schalter: false = immer der alte Pfad (z. B. für den Gleichheitstest).
static var enabled: bool = true
## Ordnername der aktiven Karte; "" = mitgelieferte Karte Neontal.
static var active_dir: String = ""
## Letzter Fehler beim Laden von [member active_dir].
static var last_error: String = ""
static var _cache: Dictionary = {}


## Die Karte zu [plan_path]; null = alter Pfad gilt (anderer Plan, abgeschaltet, Fehler).
static func map_for(plan_path: String) -> MapData:
	if not enabled or plan_path != LEGACY_PLAN:
		return null
	var dir := active_dir if not active_dir.is_empty() else NEONTAL_DIR
	if not _cache.has(dir):
		_load(dir)
	return _cache[dir] as MapData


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


## Cache verwerfen (nach dem Umwandeln, bei Kartenwechsel oder in Tests).
static func reset() -> void:
	_cache.clear()
	last_error = ""


## Entfernte Generator-Gebäude (Mittelpunkte): Karte, sonst Datei neben dem Plan.
static func removed_buildings(plan_path: String) -> Array[Vector2]:
	var m := map_for(plan_path)
	if m == null:
		return BuildingOverrides.load_removed(BuildingOverrides.path_for(plan_path))
	var out: Array[Vector2] = []
	for r: Dictionary in m.buildings_removed:
		out.append(Vector2(float(r["x"]), float(r["z"])))
	return out


## Gesetzte Gebäude {key, x, z, rot}: Karte, sonst Datei neben dem Plan.
static func placed_buildings(plan_path: String) -> Array[Dictionary]:
	var m := map_for(plan_path)
	if m == null:
		return BuildingOverrides.load_entries(BuildingOverrides.path_for(plan_path))
	var out: Array[Dictionary] = []
	for e: Dictionary in m.buildings_placed:
		out.append(
			{"key": str(e["key"]), "x": float(e["x"]), "z": float(e["z"]), "rot": float(e["rot"])}
		)
	return out


## Grün {areas, objects} im Aufbau von [GreeneryData.load_file]; null = alter Pfad.
static func greenery(plan_path: String) -> Variant:
	var m := map_for(plan_path)
	if m == null:
		return null
	return {"areas": m.greenery_areas, "objects": m.greenery_objects}
