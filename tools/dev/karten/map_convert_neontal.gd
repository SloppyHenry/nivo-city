extends SceneTree
## Einmal-Umwandler B1: heutiger Plan + Overrides + Gebäude-, Grün- und Prop-Dateien
## -> Karte „Neontal“ im Kartenformat v1 (`docs/technik/KARTENFORMAT.md`).
## Aufruf: godot --headless --path . -s tools/dev/karten/map_convert_neontal.gd
## Optional: `-- out:<Ordner>` (Standard `res://resources/karten/neontal`).

const OUT := "res://resources/karten/neontal"


func _initialize() -> void:
	var map := build_map()
	if map == null:
		quit(1)
		return
	var out := OUT
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("out:"):
			out = arg.substr(4)
	if not MapStore.save_map(map, out):
		push_error("Umwandler: %s" % [MapStore.last_errors])
		quit(1)
		return
	print(
		(
			"Neontal -> %s: %d Knoten, %d Segmente, %d Gebiete, %d gesetzte, %d entfernte Häuser"
			% [
				out,
				map.nodes.size(),
				map.segments.size(),
				map.areas.size(),
				map.buildings_placed.size(),
				map.buildings_removed.size()
			]
		)
	)
	quit(0)


## Baut die Karte aus den alten Dateien (immer über den alten Pfad, nie über die Karte).
static func build_map() -> MapData:
	var plan_path := MapSource.LEGACY_PLAN
	var plan := StreetPlanData.load_legacy(plan_path, GroundHeight.new(), true)
	if plan == null:
		return null
	var map := MapData.new()
	map.map_name = "Neontal"
	MapPlan.from_plan(plan, map)
	_bounds(map)
	map.building_seed = CityBuildings.SEED
	map.start_seed = StreetBuilder.SEED
	for e: Dictionary in BuildingOverrides.load_entries(BuildingOverrides.path_for(plan_path)):
		map.buildings_placed.append(e)
	for r: Vector2 in BuildingOverrides.load_removed(BuildingOverrides.path_for(plan_path)):
		map.buildings_removed.append({"x": r.x, "z": r.y})
	var green := GreeneryData.load_file(GreeneryData.path_for(plan_path))
	map.greenery_areas = green["areas"]
	map.greenery_objects = green["objects"]
	var base := plan_path.get_basename()
	map.props = _list_of(base + ".props.json", "props")
	map.districts = _list_of(base + ".districts.json", "viertel")
	return map


## Bebauter Bereich = Hülle aller Gebiete und Straßenpunkte.
static func _bounds(map: MapData) -> void:
	var box := Rect2()
	var first := true
	for a: Dictionary in map.areas:
		var r: Array = a["rect"]
		for p: Vector2 in [Vector2(r[0], r[1]), Vector2(r[2], r[3])]:
			box = Rect2(p, Vector2.ZERO) if first else box.expand(p)
			first = false
		for q: Array in a["polygon"]:
			box = box.expand(Vector2(q[0], q[1]))
	map.bounds = box
	map.size = box.size


static func _list_of(path: String, key: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not FileAccess.file_exists(path):
		return out
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if raw is Dictionary and (raw as Dictionary).get(key) is Array:
		for e: Variant in (raw as Dictionary)[key]:
			if e is Dictionary:
				out.append(e as Dictionary)
	return out
