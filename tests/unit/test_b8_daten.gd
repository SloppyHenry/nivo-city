extends "res://tests/test_case.gd"
## B8: Alles, was der Browser-Editor in `street_plan.*.json` gepflegt hat, steckt in der Karte
## Neontal. Die alten Dateien sind lokal (nicht im Git); fehlt eine, gilt ihre Prüfung als
## erledigt, weil die eingefrorene v1-Basis den Stand festhält.

const BASE := "res://resources/city/street_plan."
const V1_DIR := "res://tools/dev/data/neontal_v1"
## Abstand in m, bis zu dem eine Straßenstelle als vorhanden gilt.
const NEAR := 6.0
## So viel Netz (m) im Kern darf v2 gegenüber v1 fehlen (B7: lose Stücke geheilt).
const HEALED_MAX := 250.0
const CORE := 452.0


func after_each() -> void:
	MapSource.enabled = true
	MapSource.active_dir = ""
	MapSource.reset()


func _maps() -> Array[MapData]:
	return [MapStore.load_map(MapSource.NEONTAL_DIR), MapStore.load_map(V1_DIR)]


func _old(kind: String, key: String) -> Array:
	var path := BASE + kind + ".json"
	if not FileAccess.file_exists(path):
		return []
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(raw is Dictionary, path + " ist kein JSON-Objekt")
	if not raw is Dictionary:
		return []
	return (raw as Dictionary).get(key, [])


## true, wenn [list] einen Eintrag mit allen Werten von [want] hat (Zahlen auf 1 cm).
static func _has(list: Array, want: Dictionary) -> bool:
	for have: Dictionary in list:
		var same := true
		for k: String in want:
			var a: Variant = want[k]
			var b: Variant = have.get(k)
			if a is float or a is int:
				same = same and b != null and absf(float(a) - float(b)) < 0.01
			else:
				same = same and a == b
		if same:
			return true
	return false


func _assert_kept(old: Array, have: Array, what: String) -> void:
	for e: Dictionary in old:
		assert_true(_has(have, e), "%s fehlt in der Karte: %s" % [what, e])


func test_buildings_kept() -> void:
	for m: MapData in _maps():
		_assert_kept(_old("buildings", "placements"), m.buildings_placed, "Haus")
		_assert_kept(_old("buildings", "removed"), m.buildings_removed, "Entferntes Haus")


func test_greenery_props_districts_kept() -> void:
	for m: MapData in _maps():
		_assert_kept(_old("greenery", "objects"), m.greenery_objects, "Pflanze")
		_assert_kept(_old("greenery", "areas"), m.greenery_areas, "Pflanzfläche")
		_assert_kept(_old("props", "props"), m.props, "Licht/Schild")
		_assert_kept(_old("districts", "viertel"), m.districts, "Viertel")


## Spielorte hat der Browser-Editor nie gespeichert; taucht die Datei auf, muss sie übernommen
## werden.
func test_no_unmigrated_spots() -> void:
	assert_eq(_old("spots", "spots").size(), 0, "street_plan.spots.json hat Einträge")


## Die Straßen-Änderungen (Overrides) stecken Punkt für Punkt in der v1-Basis.
func test_override_streets_in_base() -> void:
	if not FileAccess.file_exists(BASE + "overrides.json"):
		return
	var old := StreetPlanData.load_legacy(MapSource.LEGACY_PLAN, GroundHeight.new(), true)
	var base := MapPlan.to_plan(MapStore.load_map(V1_DIR), GroundHeight.new())
	for pair: Array in [
		[old.roads, base.roads], [base.roads, old.roads], [old.tracks, base.tracks]
	]:
		assert_true(_missing(pair[0], pair[1], 1.0e9) < 1.0, "Netz weicht von der Basis ab")


## Die ausgelieferte Karte (v2) behält das Netz der Basis im Kern.
func test_core_streets_in_shipped_map() -> void:
	var maps := _maps()
	var ground := GroundHeight.new()
	var v2 := MapPlan.to_plan(maps[0], ground)
	var v1 := MapPlan.to_plan(maps[1], ground)
	var lost := _missing(v1.roads, v2.roads, CORE)
	assert_true(lost <= HEALED_MAX, "im Kern fehlen %.0f m Straße" % lost)


## Länge (m) der Linien [from] innerhalb ±[core], die weiter als [constant NEAR] von [to] liegt.
static func _missing(from: Array, to: Array, core: float) -> float:
	var cells := {}
	for p: StreetPlanData.Poly in to:
		for i: int in p.points.size() - 1:
			_samples(p.points[i], p.points[i + 1], 2.0, func(q: Vector2) -> void: _mark(cells, q))
	var lost := [0.0]
	for p: StreetPlanData.Poly in from:
		for i: int in p.points.size() - 1:
			_samples(
				p.points[i],
				p.points[i + 1],
				2.0,
				func(q: Vector2) -> void:
					if absf(q.x) <= core and absf(q.y) <= core and not _found(cells, q):
						lost[0] += 2.0
			)
	return lost[0]


static func _samples(a: Vector3, b: Vector3, step: float, cb: Callable) -> void:
	var p := Vector2(a.x, a.z)
	var q := Vector2(b.x, b.z)
	var n := maxi(1, ceili(p.distance_to(q) / step))
	for k: int in n:
		cb.call(p.lerp(q, (float(k) + 0.5) / float(n)))


static func _mark(cells: Dictionary, q: Vector2) -> void:
	var c := Vector2i((q / NEAR).floor())
	if not cells.has(c):
		cells[c] = PackedVector2Array()
	var list: PackedVector2Array = cells[c]
	list.append(q)
	cells[c] = list


static func _found(cells: Dictionary, q: Vector2) -> bool:
	var c := Vector2i((q / NEAR).floor())
	for dx: int in range(-1, 2):
		for dz: int in range(-1, 2):
			for p: Vector2 in cells.get(c + Vector2i(dx, dz), PackedVector2Array()):
				if p.distance_to(q) <= NEAR:
					return true
	return false
