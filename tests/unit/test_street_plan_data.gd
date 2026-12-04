extends "res://tests/test_case.gd"
## Tests für StreetPlanData und GroundHeight (S1.2): Laden des Plans, Höhen
## aus Datei oder GroundHeight, Fehlerfälle.

const PLAN := "res://resources/city/street_plan.json"


## Der echte Plan lädt: Anzahlen wie im JSON, Punkte innerhalb der Weltkarte
## (±5000 m, `tools/dev/karten/weltkarte_daten.js`; Stadt ±452, A1 bis ±1 900).
func test_load_real_plan() -> void:
	# Ohne Editor-Overrides: geprüft wird die generierte Datei selbst.
	var data := StreetPlanData.load_file(PLAN, GroundHeight.new(), false)
	assert_true(data != null, "Plan lädt")
	assert_eq(data.roads.size(), 144, "144 Straßen (mit Wegen, Gassen und Ausfallstraßen)")
	assert_eq(data.tracks.size(), 12, "12 Gleise (2 Strecken, 4 Hbf, 3 Abstell-, Hafenbahn, 2 Kai)")
	assert_eq(data.plazas.size(), 11, "11 Plätze (4 Sternknoten-Plätze am Broadway, P1)")
	assert_eq(data.areas.size(), 13, "13 Gebiete (8 im Quadrat, 5 außen)")
	assert_eq(data.gates.size(), 6, "6 Gates")
	assert_true(data.cul_de_sacs.size() >= 4, "Mindestens die 4 manuellen Wendehammer")
	assert_eq(data.bridges.size(), 1, "1 Brücke")
	assert_eq(data.half_extent, 452.0, "Halbe Kante 452 m")
	for road: StreetPlanData.Poly in data.roads:
		assert_true(road.cls >= 0, "Klasse gemappt: %s" % road.name)
		assert_true(road.points.size() >= 2, "Mindestens 2 Punkte: %s" % road.name)
		for p: Vector3 in road.points:
			assert_true(absf(p.x) <= 5000.0 and absf(p.z) <= 5000.0, "Punkt innerhalb ±5000")


## Flacher Plan: jede Höhe ist 0 (aus GroundHeight).
func test_flat_plan_all_y_zero() -> void:
	var data := StreetPlanData.load_file(PLAN, GroundHeight.new())
	const RAISED: Array[String] = ["Südstraße (Brücke)", "Schleife", "Rampe"]
	for road: StreetPlanData.Poly in data.roads + data.tracks:
		for p: Vector3 in road.points:
			if road.name in RAISED:
				assert_true(p.y >= 0.0 and p.y <= 7.0, "Brücke/Rampe zwischen 0 und 7 m")
			else:
				assert_eq(p.y, 0.0, "y = 0 auf flachem Boden")


## Ein Plan mit [x, z, y] behält sein y; fehlendes y kommt vom Boden.
func test_y_from_file_or_ground() -> void:
	var json := """
{
  "meta": {"half_extent": 100.0},
  "roads": [
    {"class": "GRID", "name": "rampe", "points": [[0, 0, 5.0], [100, 0]]},
    {"class": "MAIN", "name": "flach", "points": [[0, 10], [10, 10]]}
  ]
}
"""
	var path := "user://s1_test_plan.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(json)
	f.close()
	var data := StreetPlanData.load_file(path, GroundHeight.new())
	assert_true(data != null, "Testplan lädt")
	assert_eq(data.roads[0].points[0].y, 5.0, "y aus der Datei bleibt")
	assert_eq(data.roads[0].points[1].y, 0.0, "fehlendes y = GroundHeight (0)")
	assert_eq(data.roads[1].points[0].y, 0.0, "zweites y auch 0")
	DirAccess.remove_absolute(path)


## Fehlende oder kaputte Datei -> null, kein Absturz.
func test_broken_file_returns_null() -> void:
	assert_eq(
		StreetPlanData.load_file("res://gibts_nicht.json", GroundHeight.new()),
		null,
		"fehlt -> null"
	)
	var path := "user://s1_kaputt.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{kein json")
	f.close()
	assert_eq(StreetPlanData.load_file(path, GroundHeight.new()), null, "kaputt -> null")
	DirAccess.remove_absolute(path)


## GroundHeight ist flach und ignoriert die Koordinaten.
func test_ground_height_is_flat() -> void:
	var g := GroundHeight.new()
	assert_eq(g.height_at(0.0, 0.0), 0.0, "Mitte 0")
	assert_eq(g.height_at(-452.0, 452.0), 0.0, "Rand 0")
