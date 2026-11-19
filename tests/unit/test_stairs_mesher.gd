extends "res://tests/test_case.gd"
## Tests für StairsMesher und die Klasse STAIRS (Kronhöhe).


func test_stairs_class_parsed() -> void:
	assert_eq(StreetPlanData.CLASS_NAMES["STAIRS"], StreetGraph.Class.STAIRS, "Klasse STAIRS")
	assert_true(StreetGraph.road_half(StreetGraph.Class.STAIRS) > 1.0, "Treppe hat Breite")


## 3 m Höhe auf 6 m: Stufen steigen in Schritten von RISE, oben wie geplant.
func test_steps_rise_in_quanta() -> void:
	var surf := StreetMesher.Surface.new()
	var glow := StreetMesher.Surface.new()
	var pts: Array[Vector3] = [Vector3(0, 100, 0), Vector3(6, 103, 0)]
	StairsMesher.stairs(surf, glow, pts, 1.5)
	var top := -INF
	for v: Vector3 in surf.verts:
		top = maxf(top, v.y)
		var q := (v.y - 100.0 - StairsMesher.LIFT) / StairsMesher.RISE
		assert_true(absf(q - roundf(q)) < 1e-3, "Höhe auf Stufenraster: %.3f" % v.y)
	assert_true(absf(top - 103.0) < StairsMesher.RISE, "oben angekommen: %.2f" % top)
	assert_true(glow.verts.size() > 40, "Neonkanten an den Stufen")


## Flacher Abschnitt ergibt Podest: keine Setzstufe, keine Kante.
func test_flat_part_is_landing() -> void:
	var surf := StreetMesher.Surface.new()
	var glow := StreetMesher.Surface.new()
	var pts: Array[Vector3] = [Vector3(0, 5, 0), Vector3(3, 5, 0)]
	StairsMesher.stairs(surf, glow, pts, 1.5)
	assert_eq(glow.verts.size(), 0, "eben: keine Kanten")
	assert_eq(surf.verts.size(), 4 * 10, "nur Auftritte")
