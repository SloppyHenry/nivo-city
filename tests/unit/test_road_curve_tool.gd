extends "res://tests/test_case.gd"
## Curve tool: a corner is rounded and ends at the pointer, a too tight curve is refused with
## a reason, a curve from a street end continues it tangentially, the next curve chains on,
## and the committed segment keeps its alignment so loading rebuilds the same line.


## One GRID street from (-50, 0) to the dead end (0, 0).
func _map() -> MapData:
	var m := MapData.new()
	m.map_name = "t"
	m.nodes = [
		{"id": 0, "x": -50.0, "z": 0.0, "y": 0.0},
		{"id": 1, "x": 0.0, "z": 0.0, "y": 0.0},
	]
	m.segments = [
		{"id": 0, "a": 0, "b": 1, "class": "GRID", "kind": "strasse", "name": "", "points": []}
	]
	return m


func _free(pos: Vector2) -> Dictionary:
	return {"pos": pos, "kind": "free", "node": -1, "seg": -1}


func test_corner_is_rounded_to_the_pointer() -> void:
	if not Alignment.active():
		return
	var c := RoadCurveTool.new()
	var m := _map()
	assert_false(c.press(m, _free(Vector2(0, 100))), "Start gesetzt")
	assert_false(c.press(m, _free(Vector2(100, 100))), "Knickpunkt gesetzt")
	var d := c.design(Vector2(100, 160), "GRID")
	var line: PackedVector2Array = d["line"]
	assert_eq(line[line.size() - 1], Vector2(100, 160), "endet am Zeiger")
	assert_eq(str(d["reason"]), "", "Radius %.1f reicht" % float(d["radius"]))
	assert_true(float(d["radius"]) > 40.0, "größter passender Bogen: %.1f" % float(d["radius"]))
	assert_true(d.has("trasse"), "mit Trasse")
	assert_true(c.press(m, _free(Vector2(100, 160))), "dritter Klick baut")


func test_too_tight_curve_names_the_reason() -> void:
	if not Alignment.active():
		return
	var c := RoadCurveTool.new()
	c.anchor = Vector2(0, 100)
	c.corner = Vector2(6, 100)
	var d := c.design(Vector2(6, 106), "BOULEVARD")
	assert_true(str(d["reason"]).begins_with("Kurve zu eng"), str(d["reason"]))
	assert_true(RoadCurveTool.min_radius("BOULEVARD") > StreetGraph.band_half(1), "Gehweg passt")


func test_street_end_continues_tangentially_and_chains() -> void:
	if not Alignment.active():
		return
	var c := RoadCurveTool.new()
	var m := _map()
	c.press(m, {"pos": Vector2.ZERO, "kind": "node", "node": 1, "seg": -1})
	assert_almost_eq(float(c.heading), 0.0, 1e-6, "Richtung der Straße")
	var d := c.design(Vector2(40, 40), "GRID")
	assert_almost_eq(float(d["radius"]), 40.0, 1e-3, "Viertelkreis")
	assert_true(c.press(m, _free(Vector2(40, 40))), "zweiter Klick baut")
	c.chain(d)
	assert_true((c.anchor as Vector2).distance_to(Vector2(40, 40)) < 1e-3, "weiter am Ende")
	assert_almost_eq(float(c.heading), PI * 0.5, 1e-6, "tangential weiter")


func test_committed_segment_keeps_its_alignment() -> void:
	if not Alignment.active():
		return
	var c := RoadCurveTool.new()
	var m := _map()
	c.press(m, {"pos": Vector2.ZERO, "kind": "node", "node": 1, "seg": -1})
	var d := c.design(Vector2(40, 40), "GRID")
	var before := RoadCurveTool.ids(m)
	RoadEdit.add_polyline(m, d["line"], "GRID")
	RoadCurveTool.keep_alignment(m, before, d)
	var seg: Dictionary = m.segments[m.segments.size() - 1]
	assert_true(seg.has(SegmentTrasse.KEY), "Trasse gespeichert")
	assert_eq(MapValidator.validate(MapCodec.to_dict(m)).size(), 0, "gültige Karte")
	var plan := MapPlan.to_plan(m, GroundHeight.new())
	var pts: Array[Vector3] = plan.roads[plan.roads.size() - 1].points
	assert_eq(pts.size(), (d["line"] as PackedVector2Array).size(), "gleiche Punkte nach dem Laden")
