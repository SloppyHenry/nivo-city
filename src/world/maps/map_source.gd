class_name MapSource
extends RefCounted
## Quelle der Stadtdaten für das Spiel: Der Standardplan
## (`res://resources/city/street_plan.json`) kommt ab B1 aus der Karte „Neontal“
## (`res://resources/karten/neontal/karte.json`). Fehlt oder misslingt sie, gilt der alte
## Pfad (Plan + Overrides + Editor-Dateien) als Rückfall, bis B8.

## Der Plan, den die Karte ersetzt.
const LEGACY_PLAN := "res://resources/city/street_plan.json"
## Mitgelieferte Karte Neontal.
const NEONTAL_DIR := "res://resources/karten/neontal"

## Schalter: false = immer der alte Pfad (z. B. für den Gleichheitstest).
static var enabled: bool = true
static var _cached: MapData = null
static var _tried: bool = false


## Die Karte zu [plan_path]; null = alter Pfad gilt (anderer Plan, abgeschaltet, Fehler).
static func map_for(plan_path: String) -> MapData:
	if not enabled or plan_path != LEGACY_PLAN:
		return null
	if not _tried:
		_tried = true
		_cached = MapStore.load_map(NEONTAL_DIR)
		if _cached == null:
			push_warning(
				(
					"MapSource: Neontal nicht ladbar, Rückfall auf street_plan.json: %s"
					% [MapStore.last_errors]
				)
			)
	return _cached


## Cache verwerfen (nach dem Umwandeln oder in Tests).
static func reset() -> void:
	_cached = null
	_tried = false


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
