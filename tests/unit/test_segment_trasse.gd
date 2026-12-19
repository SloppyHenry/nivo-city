extends "res://tests/test_case.gd"
## Stored alignments (`trasse`): a quarter arc between two nodes is built from the elements,
## survives save and load, a bad or too short alignment leaves the polyline, the validator
## rejects nonsense, and fitting a drawn arc gives back one arc.

const R := 40.0


## Two nodes a quarter circle of radius [constant R] apart, the polyline only a straight.
func _map(trasse: Variant) -> MapData:
	var m := MapData.new()
	m.map_name = "Test"
	m.nodes = [
		{"id": 0, "x": 0.0, "z": 0.0, "y": 0.0},
		{"id": 1, "x": R, "z": R, "y": 2.0},
	]
	var seg := {
		"id": 0, "a": 0, "b": 1, "class": "GRID", "kind": "strasse", "name": "", "points": []
	}
	if trasse != null:
		seg[SegmentTrasse.KEY] = trasse
	m.segments = [seg]
	return m


func _quarter() -> Dictionary:
	return {"h": 0.0, "el": [[0.0, R * PI * 0.5, 1.0 / R, 1.0 / R]]}


func test_segment_is_built_from_its_alignment() -> void:
	if not Alignment.active():
		return
	var r := MapPlan.to_plan(_map(_quarter()), GroundHeight.new()).roads[0]
	assert_true(r.points.size() > 20, "abgetastet: %d Punkte" % r.points.size())
	var worst := 0.0
	for p: Vector3 in r.points:
		worst = maxf(worst, absf(Vector2(p.x, p.z).distance_to(Vector2(0, R)) - R))
	assert_true(worst < 0.01, "auf dem Kreis: %.4f" % worst)
	assert_almost_eq(r.points[r.points.size() - 1].x, R, 1e-4, "endet am Knoten")
	assert_almost_eq(r.points[r.points.size() - 1].y, 2.0, 1e-4, "Knotenhöhe")


func test_alignment_survives_save_and_load() -> void:
	if not Alignment.active():
		return
	var raw: Dictionary = JSON.parse_string(JSON.stringify(MapCodec.to_dict(_map(_quarter()))))
	assert_eq(MapValidator.validate(raw).size(), 0, "gültige Karte")
	assert_true(SegmentTrasse.used(raw), "Merkmal trasse erkannt")
	assert_true(SegmentTrasse.FEATURE in MapFeatures.used(raw), "in braucht")
	assert_true(SegmentTrasse.FEATURE in (raw.get("braucht", []) as Array), "geschrieben")
	assert_eq(MapFeatures.problem(raw), "", "dieses Spiel kennt trasse")
	var r := MapPlan.to_plan(MapCodec.from_dict(raw), GroundHeight.new()).roads[0]
	assert_true(r.points.size() > 20, "nach dem Laden aus der Trasse gebaut")


func test_short_or_bad_alignment_keeps_polyline() -> void:
	var short := {"h": 0.0, "el": [[0.0, 10.0, 0.0, 0.0]]}
	assert_eq(MapPlan.to_plan(_map(short), GroundHeight.new()).roads[0].points.size(), 2)
	assert_false(SegmentTrasse.used(MapCodec.to_dict(_map(null))), "ohne Schlüssel kein Merkmal")
	for bad: Variant in [[1, 2], {"h": "x", "el": []}, {"h": 0.0, "el": [[0, -1, 0, 0]]}]:
		var raw := MapCodec.to_dict(_map(bad))
		assert_true(MapValidator.validate(raw).size() > 0, "Unsinn abgelehnt: %s" % [bad])


func test_fit_of_drawn_arc_is_one_arc() -> void:
	if not Alignment.active():
		return
	var line := PackedVector2Array()
	for i: int in 25:
		var a := float(i) / 24.0 * PI * 0.5
		line.append(Vector2(R * sin(a), R - R * cos(a)))
	var f := Alignment.fit(line, 0.05)
	var els := f.slice(1)
	assert_true(els.size() >= 4 and els.size() <= 12, "1 bis 3 Elemente: %d Werte" % els.size())
	var k := 0.0
	for i: int in range(0, els.size(), 4):
		k = maxf(k, absf(els[i + 2]))
	assert_almost_eq(k, 1.0 / R, 0.1 / R, "Bogen mit Krümmung 1/R")
	var worst := 0.0
	for p: Vector2 in Alignment.sample(line[0], f[0], els, 0.5):
		worst = maxf(worst, absf(p.distance_to(Vector2(0, R)) - R))
	assert_true(worst < 0.1, "bleibt am gezeichneten Bogen: %.3f" % worst)
