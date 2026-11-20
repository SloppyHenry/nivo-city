extends "res://tests/test_case.gd"
## Tests für den Straßeneditor: Overrides (Import) und Export ins Editor-JSON.

const PLAN := "res://resources/city/street_plan.json"
const TMP_PLAN := "user://editor_test_plan.json"


func after_each() -> void:
	DirAccess.remove_absolute(TMP_PLAN)
	DirAccess.remove_absolute(StreetOverrides.path_for(TMP_PLAN))


## Kleiner Plan: Gerade x 0..100 (GRID), Querstraßen bei x = 40 und x = 60.
func _plan() -> StreetPlanData:
	var data := StreetPlanData.new()
	data.half_extent = 100.0
	data.roads.append(_road(StreetGraph.Class.GRID, [Vector2(0, 0), Vector2(100, 0)]))
	data.roads.append(_road(StreetGraph.Class.GRID, [Vector2(40, -50), Vector2(40, 50)]))
	data.roads.append(_road(StreetGraph.Class.GRID, [Vector2(60, -50), Vector2(60, 50)]))
	return data


func _road(cls: int, pts: Array[Vector2]) -> StreetPlanData.Poly:
	var p := StreetPlanData.Poly.new()
	p.cls = cls
	for q: Vector2 in pts:
		p.points.append(Vector3(q.x, 0.0, q.y))
	return p


func test_path_for() -> void:
	assert_eq(
		StreetOverrides.path_for("res://a/street_plan.json"), "res://a/street_plan.overrides.json"
	)


## Löschen schneidet genau zwischen den Kreuzungen; Querstraßen bleiben ganz.
func test_remove_cuts_between_crossings() -> void:
	var data := _plan()
	var op := {"op": "remove", "class": "GRID", "points": [[40, 0], [60, 0]]}
	var log_lines := StreetOverrides.apply(data, {"ops": [op]}, GroundHeight.new())
	assert_eq(data.roads.size(), 4, "Gerade in zwei Teile, zwei Querstraßen: %s" % str(log_lines))
	var ends: Array[float] = []
	for r: StreetPlanData.Poly in data.roads:
		if absf(r.points[0].z) < 0.01 and absf(r.points[r.points.size() - 1].z) < 0.01:
			ends.append(r.points[0].x)
			ends.append(r.points[r.points.size() - 1].x)
	ends.sort()
	assert_eq(ends.size(), 4, "Zwei Reste der Geraden")
	assert_almost_eq(ends[1], 40.0, 0.01, "Rest endet an der Kreuzung x=40")
	assert_almost_eq(ends[2], 60.0, 0.01, "Rest beginnt an der Kreuzung x=60")


## Löschen mit falscher Klasse trifft nichts und meldet eine Warnung.
func test_remove_wrong_class_warns() -> void:
	var data := _plan()
	var op := {"op": "remove", "class": "MAIN", "points": [[40, 0], [60, 0]]}
	var log_lines := StreetOverrides.apply(data, {"ops": [op]}, GroundHeight.new())
	assert_eq(data.roads.size(), 3, "Nichts geändert")
	assert_true(log_lines[0].contains("Warnung"), log_lines[0])


## Verschieben: Endpunkt springt, Durchläufer bekommt einen eingefügten Punkt.
func test_move_vertex_and_pass_through() -> void:
	var data := _plan()
	var ops := [
		{"op": "move", "from": [100, 0], "to": [100, 10]},
		{"op": "move", "from": [40, 20], "to": [45, 20]},
	]
	StreetOverrides.apply(data, {"ops": ops}, GroundHeight.new())
	assert_eq(data.roads[0].points[1], Vector3(100, 0, 10), "Endpunkt verschoben")
	assert_eq(data.roads[1].points.size(), 3, "Punkt in die Querstraße eingefügt")
	assert_eq(data.roads[1].points[1], Vector3(45, 0, 20), "eingefügter Punkt am Ziel")


## Hinzufügen: Klasse aus dem Namen, Höhe aus GroundHeight; Reihenfolge zählt.
func test_add_then_remove_in_order() -> void:
	var data := _plan()
	var ops := [
		{"op": "add", "class": "COLLECTOR", "name": "Neu", "points": [[0, 30], [100, 30]]},
		{"op": "remove", "class": "COLLECTOR", "points": [[40, 30], [60, 30]]},
		{"op": "quatsch"},
	]
	var log_lines := StreetOverrides.apply(data, {"ops": ops}, GroundHeight.new())
	var collectors := 0
	for r: StreetPlanData.Poly in data.roads:
		if r.cls == StreetGraph.Class.COLLECTOR:
			collectors += 1
			assert_eq(r.name, "Neu", "Name bleibt")
	assert_eq(collectors, 2, "Neue Straße angelegt und danach geteilt")
	assert_true(log_lines[2].contains("unbekannte Operation"), log_lines[2])


## load_file liest `<plan>.overrides.json` und lässt sie mit false weg.
func test_load_file_applies_overrides() -> void:
	_write(
		TMP_PLAN,
		{"meta": {"half_extent": 100}, "roads": [{"class": "GRID", "points": [[0, 0], [100, 0]]}]}
	)
	_write(
		StreetOverrides.path_for(TMP_PLAN),
		{"version": 1, "ops": [{"op": "add", "class": "MAIN", "points": [[0, 10], [100, 10]]}]}
	)
	var with := StreetPlanData.load_file(TMP_PLAN, GroundHeight.new())
	var without := StreetPlanData.load_file(TMP_PLAN, GroundHeight.new(), false)
	assert_eq(with.roads.size(), 2, "Override angewendet")
	assert_eq(without.roads.size(), 1, "ohne Overrides")


## Export: Klassen, Graph mit Klassennamen, Zahl der angewendeten Operationen.
func test_export_dict() -> void:
	var data := _plan()
	var overrides := {"ops": [{"op": "move", "from": [100, 0], "to": [100, 5]}]}
	var log_lines := StreetOverrides.apply(data, overrides, GroundHeight.new())
	var graph := StreetGraph.build_from_polys(_polys(data))
	var doc := StreetEditorExport.to_dict(data, graph, StreetReport.new(), overrides, log_lines)
	assert_eq(doc["applied_ops"], 1, "eine Operation")
	assert_eq(doc["classes"].size(), StreetGraph.ROAD_WIDTH.size(), "alle Klassen")
	assert_eq(doc["classes"][3]["name"], "GRID", "Klassenname")
	var g: Dictionary = doc["graph"]
	assert_eq(g["edges"].size(), graph.edges.size(), "alle Kanten")
	assert_eq(g["edges"][0]["class"], "GRID", "Kantenklasse als Name")
	assert_true(JSON.stringify(doc).length() > 100, "serialisierbar")


## Echter Plan: eine Rasterkante zwischen zwei Kreuzungen löschen -> sie fehlt im neuen Graphen.
func test_real_plan_remove_edge() -> void:
	var ground := GroundHeight.new()
	var plan := StreetPlanData.load_file(PLAN, ground, false)
	var graph := StreetGraph.build(plan)
	var target: StreetGraph.Edge = null
	for e: StreetGraph.Edge in graph.edges:
		if (
			e.cls == StreetGraph.Class.GRID
			and graph.degree_of(e.a) == 4
			and graph.degree_of(e.b) == 4
		):
			target = e
			break
	assert_true(target != null, "Rasterkante zwischen zwei Kreuzungen gefunden")
	if target == null:
		return
	var mid := _mid(target.points)
	var op := {"op": "remove", "class": "GRID", "points": StreetEditorExport.flat(target.points)}
	StreetOverrides.apply(plan, {"ops": [op]}, ground)
	var after := StreetGraph.build(plan)
	for e: StreetGraph.Edge in after.edges:
		if e.cls == StreetGraph.Class.GRID:
			assert_true(
				StreetGraph.polyline_distance(mid, e.points) > 2.0, "Kante weg bei %s" % mid
			)


func _mid(pts: Array[Vector3]) -> Vector2:
	var a := pts[0]
	var b := pts[pts.size() - 1]
	return Vector2((a.x + b.x) * 0.5, (a.z + b.z) * 0.5)


func _polys(data: StreetPlanData) -> Array:
	var out: Array = []
	for r: StreetPlanData.Poly in data.roads:
		out.append({"cls": r.cls, "points": r.points})
	return out


func _write(path: String, doc: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(doc))
	f.close()


## Wegearten: Gleis landet in tracks, Parkweg ohne Klasse wird FOOTPATH, Gleis-Löschen trifft nur Gleise.
func test_kinds_track_and_park_path() -> void:
	var data := _plan()
	var ops := [
		{"op": "add", "kind": "gleis", "points": [[0, 20], [100, 20]]},
		{"op": "add", "kind": "parkweg", "points": [[0, 40], [100, 40]]},
		{"op": "remove", "kind": "gleis", "points": [[40, 20], [60, 20]]},
	]
	var log_lines := StreetOverrides.apply(data, {"ops": ops}, GroundHeight.new())
	assert_eq(data.tracks.size(), 2, "Gleis angelegt und geteilt: %s" % str(log_lines))
	assert_eq(data.tracks[0].cls, -1, "Gleis ohne Straßenklasse")
	assert_eq(data.roads.size(), 4, "Straßen unberührt plus Parkweg")
	assert_eq(data.roads[3].cls, StreetGraph.Class.FOOTPATH, "Parkweg = FOOTPATH")


## Kreisel und Einbahn sind vorgemerkt und ändern den Plan nicht.
func test_reserved_roundabout_and_oneway() -> void:
	var data := _plan()
	var ops := [
		{"op": "roundabout", "center": [50, 0], "radius": 15, "class": "GRID"},
		{
			"op": "add",
			"class": "GRID",
			"type": "einbahn",
			"oneway": "forward",
			"points": [[0, 30], [100, 30]]
		},
	]
	var log_lines := StreetOverrides.apply(data, {"ops": ops}, GroundHeight.new())
	assert_true(log_lines[0].contains("vorgemerkt"), log_lines[0])
	assert_true(log_lines[1].contains("Einbahn vorgemerkt"), log_lines[1])
	assert_eq(data.roads.size(), 4, "nur die Einbahn-Linie dazu")
	var doc := StreetEditorExport.to_dict(
		data, StreetGraph.new(), StreetReport.new(), {}, log_lines
	)
	assert_eq(doc["kinds"].size(), 3, "strasse, gleis, parkweg")
	assert_eq(doc["plan"]["tracks"].size(), 0, "keine Gleise im Testplan")
