extends "res://tests/test_case.gd"
## Street profiles: grade limit on steep terrain, fixed ends, one height per junction,
## stored profiles (`profil`) through save and load, splitting, height adjustment.


## Steep mountain (≈ 95 % grade, up to 60 m) around (0, 0).
func _mountain() -> HeightField:
	var f := HeightField.create(Rect2(-400, -400, 800, 800))
	for iz: int in f.rows:
		for ix: int in f.cols:
			var c := f.center_of(ix, iz)
			f.heights[f.idx(ix, iz)] = maxf(60.0 - c.length() * 0.95, 0.0)
	return f


func _poly(pts: Array[Vector3], cls: int = 3) -> StreetPlanData.Poly:
	var p := StreetPlanData.Poly.new()
	p.cls = cls
	p.points = pts
	return p


func _follow(f: HeightField) -> TerrainFollow:
	var follow := TerrainFollow.new()
	follow.set_field(f)
	return follow


func test_profile_keeps_grade_limit_on_mountain() -> void:
	if not TerrainFollow.native():
		return
	var plan := StreetPlanData.new()
	plan.roads = [
		_poly([Vector3(-250, 0, 0), Vector3(0, 0, 0)]),
		_poly([Vector3(0, 0, 0), Vector3(250, 0, 10)]),
		_poly([Vector3(0, 0, 0), Vector3(0, 0, 250)], 5),
	]
	_follow(_mountain()).apply(plan)
	assert_eq(TerrainFollow.warnings(plan).size(), 0, "keine Straße über ihrem Limit")
	var top := 0.0
	for r: StreetPlanData.Poly in plan.roads:
		for p: Vector3 in r.points:
			top = maxf(top, p.y)
	assert_true(top > 3.0 and top < 50.0, "steigt mit, schneidet den Gipfel: %.1f" % top)


func test_junction_has_one_height() -> void:
	if not TerrainFollow.native():
		return
	var plan := StreetPlanData.new()
	var c := Vector3(20, 0, 0)
	for d: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1)]:
		plan.roads.append(_poly([c, c + d * 150.0]))
	_follow(_mountain()).apply(plan)
	var y0 := plan.roads[0].points[0].y
	for r: StreetPlanData.Poly in plan.roads:
		assert_almost_eq(r.points[0].y, y0, 0.0001, "ein Knoten, eine Höhe")
		var near := _y_at(r.points, 8.0)
		assert_almost_eq(near, y0, 0.03, "Arm läuft eben auf die Kreuzung zu")


func _y_at(pts: Array[Vector3], s: float) -> float:
	var acc := 0.0
	for i: int in pts.size() - 1:
		var d := Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z).length()
		if acc + d >= s:
			return lerpf(pts[i].y, pts[i + 1].y, (s - acc) / d)
		acc += d
	return pts[pts.size() - 1].y


func test_fixed_line_stays_and_pins_neighbor() -> void:
	if not TerrainFollow.native():
		return
	var plan := StreetPlanData.new()
	var bridge := _poly([Vector3(-200, 9, 0), Vector3(-150, 9.5, 0)])
	bridge.fixed = true
	plan.roads = [bridge, _poly([Vector3(-150, 0, 0), Vector3(-50, 0, 0)])]
	_follow(_mountain()).apply(plan)
	assert_eq(plan.roads[0].points[1].y, 9.5, "gespeichertes Profil bleibt")
	assert_almost_eq(plan.roads[1].points[0].y, 9.5, 0.0001, "Nachbar startet am Knoten")


func _map() -> MapData:
	var m := MapData.new()
	m.map_name = "Test"
	m.nodes = [
		{"id": 0, "x": 0.0, "z": 0.0, "y": 0.0},
		{"id": 1, "x": 100.0, "z": 0.0, "y": 0.0},
	]
	m.segments = [
		{
			"id": 0,
			"a": 0,
			"b": 1,
			"class": "GRID",
			"kind": "strasse",
			"name": "",
			"points": [[50.0, 0.0, 0.0]]
		}
	]
	return m


func test_profile_survives_save_and_load() -> void:
	var m := _map()
	var plan := MapPlan.to_plan(m, GroundHeight.new())
	assert_false(plan.roads[0].fixed, "ohne profil: berechnet")
	plan.roads[0].points = [Vector3(0, 1, 0), Vector3(30, 2.5, 0), Vector3(100, 5, 0)]
	SegmentProfile.store(m, plan)
	var text := JSON.stringify(MapCodec.to_dict(m))
	var raw: Dictionary = JSON.parse_string(text)
	assert_eq(MapValidator.validate(raw).size(), 0, "gültige Karte")
	var back := MapPlan.to_plan(MapCodec.from_dict(raw), GroundHeight.new())
	var r := back.roads[0]
	assert_true(r.fixed, "gespeichertes Profil")
	assert_almost_eq(r.points[0].y, 1.0, 0.001, "Anfang")
	assert_almost_eq(r.points[r.points.size() - 1].y, 5.0, 0.001, "Ende")
	assert_almost_eq(_y_at(r.points, 30.0), 2.5, 0.001, "Stützpunkt")
	assert_almost_eq(float(raw["knoten"][1]["y"]), 5.0, 0.001, "Knotenhöhe in der Datei")


func test_bad_profile_falls_back_to_computed() -> void:
	var m := _map()
	m.segments[0]["profil"] = [[0.0, 1.0], [60.0, 2.0]]
	assert_false(MapPlan.to_plan(m, GroundHeight.new()).roads[0].fixed, "Länge passt nicht")
	m.segments[0]["profil"] = [[0.0, 1.0], ["x", 2.0]]
	var raw := MapCodec.to_dict(m)
	assert_true(MapValidator.validate(raw).size() > 0, "Unsinn wird abgelehnt")


func test_split_keeps_profile_heights() -> void:
	var m := _map()
	m.segments[0]["profil"] = [[0.0, 0.0], [100.0, 10.0]]
	var n := RoadEdit.split_at(m, 0, Vector2(25, 0))
	assert_almost_eq(float(RoadEdit.node_by_id(m, n)["y"]), 2.5, 0.001, "Knoten auf Profilhöhe")
	var plan := MapPlan.to_plan(m, GroundHeight.new())
	for r: StreetPlanData.Poly in plan.roads:
		assert_true(r.fixed, "beide Teile behalten ihr Profil")
		for p: Vector3 in r.points:
			assert_almost_eq(p.y, p.x * 0.1, 0.001, "gleiche Höhen wie vorher")


func test_generate_keeps_only_hand_profiles() -> void:
	var m := _map()
	m.segments[0]["profil"] = [[0.0, 0.0], [100.0, 10.0]]
	m.segments.append(m.segments[0].duplicate(true))
	m.segments[1][SegmentProfile.HAND] = true
	SegmentProfile.clear_auto(m)
	assert_false(m.segments[0].has("profil"), "berechnetes Profil weg")
	assert_true(m.segments[1].has("profil"), "von Hand gesetztes bleibt")


func _lift(offset: float) -> RoadLift:
	var lift := RoadLift.new()
	lift.editor = RoadEditor.new()
	lift.editor.plan = StreetPlanData.new()
	lift.offset = offset
	return lift


func test_lift_raises_end_and_checks_grade() -> void:
	var d := {"line": PackedVector2Array([Vector2(0, 0), Vector2(100, 0)]), "cls": "GRID"}
	var ok := _lift(4.0).profile(d)
	assert_true(ok["hand"], "gehoben = von Hand")
	var abs_pts: Array[Vector3] = ok["abs"]
	assert_almost_eq(abs_pts[abs_pts.size() - 1].y, 4.0, 0.001, "Ende 4 m hoch")
	assert_true(float(ok["grade"]) <= float(ok["limit"]) + 0.001, "im Limit")
	var steep := _lift(20.0).profile(d)
	assert_true(float(steep["grade"]) > float(steep["limit"]), "20 m auf 100 m zu steil")
	var flat := _lift(0.0).profile(d)
	assert_false(flat["hand"], "auf dem Gelände bleibt berechnet")


func test_lifted_street_is_stored_with_hand_profile() -> void:
	var m := _map()
	var lift := _lift(3.0)
	lift.editor.plan = MapPlan.to_plan(m, GroundHeight.new())
	var d := {"line": PackedVector2Array([Vector2(100, 0), Vector2(100, 80)]), "cls": "GRID"}
	var res := RoadLift.build(
		m, [lift.profile(d)], {"houses": [], "kit": [], "props": [], "green": []}
	)
	var seg := RoadEdit.segment_by_id(m, int(res["seg"]) if res.has("seg") else 1)
	assert_true(seg.get(SegmentProfile.HAND, false), "Handprofil gespeichert")
	var prof: Array = seg["profil"]
	assert_almost_eq(float(prof[prof.size() - 1][1]), 3.0, 0.001, "Ende 3 m über Gelände")
	assert_almost_eq(float(prof[0][1]), 0.0, 0.001, "Anfang auf der bestehenden Straße")
