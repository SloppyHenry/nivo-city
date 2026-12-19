extends "res://tests/test_case.gd"
## Bridges and tunnels: construction kind from profile and terrain, water clearance,
## grade-separated crossings in profile network and street graph, forced kind through
## save and load, height adjustment of the start and crossing rules while building.


## Mountain (60 m, ≈ 95 % grade) around (0, 0) on otherwise flat land.
func _mountain() -> HeightField:
	var f := HeightField.create(Rect2(-400, -400, 800, 800))
	for iz: int in f.rows:
		for ix: int in f.cols:
			var c := f.center_of(ix, iz)
			f.heights[f.idx(ix, iz)] = maxf(60.0 - c.length() * 0.95, 0.0)
	return f


## Flat land at 10 m with a river (water level 8 m) along x = 0.
func _river() -> HeightField:
	var f := HeightField.create(Rect2(-400, -400, 800, 800))
	f.heights.fill(10.0)
	f.waters.add_river(PackedFloat32Array([0, -400, 24, 2, 8, 0, 400, 24, 2, 8]))
	return f


func _poly(pts: Array[Vector3], cls: int = 3, fixed := false) -> StreetPlanData.Poly:
	var p := StreetPlanData.Poly.new()
	p.cls = cls
	p.points = pts
	p.fixed = fixed
	return p


func _apply(plan: StreetPlanData, f: HeightField) -> void:
	var follow := TerrainFollow.new()
	follow.set_field(f)
	follow.apply(plan)


func test_high_stretch_is_bridge_deep_is_tunnel() -> void:
	if not StreetKind.native():
		return
	var plan := StreetPlanData.new()
	var high: Array[Vector3] = [
		Vector3(200, 0, 300), Vector3(260, 8, 300), Vector3(340, 8, 300), Vector3(390, 0, 300)
	]
	var deep: Array[Vector3] = [Vector3(-300, 0, 0), Vector3(300, 0, 0)]
	plan.roads = [_poly(high, 3, true), _poly(deep, 3, true)]
	_apply(plan, _mountain())
	assert_true(StreetKind.length_of(plan.roads[0].kinds, StreetKind.BRIDGE) > 40.0, "Brücke")
	assert_eq(StreetKind.length_of(plan.roads[0].kinds, StreetKind.TUNNEL), 0.0, "kein Tunnel")
	var t := StreetKind.length_of(plan.roads[1].kinds, StreetKind.TUNNEL)
	assert_true(t > 40.0 and t < 120.0, "Tunnel durch den Berg: %.0f m" % t)
	assert_eq(TunnelPortal.of_line(plan.roads[1], _mountain()).size(), 2, "zwei Portale")
	assert_eq(StreetKind.at(plan.roads[1].kinds, 5.0), StreetKind.GROUND, "Anfang am Boden")


func test_street_over_river_becomes_bridge_with_clearance() -> void:
	if not StreetKind.native():
		return
	var plan := StreetPlanData.new()
	plan.roads = [_poly([Vector3(-250, 0, 50), Vector3(250, 0, 50)])]
	var f := _river()
	_apply(plan, f)
	var r := plan.roads[0]
	var mid := _y_at(r.points, 250.0)
	assert_true(mid >= 8.0 + 5.0 - 0.01, "Lichtraum über dem Spiegel: %.2f" % mid)
	assert_eq(StreetKind.at(r.kinds, 250.0), StreetKind.BRIDGE, "über dem Fluss Brücke")
	var c := ConformedHeight.create(plan, f)
	assert_almost_eq(c.height_at(0.0, 50.0), f.height_at(0.0, 50.0), 0.2, "kein Damm im Fluss")


func test_forced_bridge_crosses_without_junction() -> void:
	if not StreetKind.native():
		return
	var gaps: Array[float] = []
	for kind: int in [StreetKind.BRIDGE, 0]:
		var plan := StreetPlanData.new()
		var bridge := _poly([Vector3(-150, 0, 40), Vector3(150, 0, 40)])
		bridge.forced = kind
		plan.roads = [bridge, _poly([Vector3(0, 0, -150), Vector3(0, 0, 150)])]
		_apply(plan, _mountain())
		gaps.append(absf(_y_at(plan.roads[0].points, 150.0) - _y_at(plan.roads[1].points, 190.0)))
	assert_true(gaps[0] > 0.5, "Brücke: eigene Höhe, kein Knoten (%.2f m)" % gaps[0])
	assert_almost_eq(gaps[1], 0.0, 0.05, "ebenerdig: eine Höhe")


func test_graph_has_no_node_under_a_bridge() -> void:
	var plan := StreetPlanData.new()
	var over: Array[Vector3] = [
		Vector3(-150, 0, 0), Vector3(-80, 8, 0), Vector3(80, 8, 0), Vector3(150, 0, 0)
	]
	plan.roads = [_poly(over, 3, true), _poly([Vector3(0, 0, -150), Vector3(0, 0, 150)])]
	var g := StreetGraph.build(plan)
	for n: int in g.nodes.size():
		assert_true(g.degree_of(n) < 3, "kein Knoten an der Querung")
	var flat := StreetPlanData.new()
	flat.roads = [
		_poly([Vector3(-150, 0, 0), Vector3(150, 0, 0)]),
		_poly([Vector3(0, 0, -150), Vector3(0, 0, 150)])
	]
	var g2 := StreetGraph.build(flat)
	var four := false
	for n: int in g2.nodes.size():
		four = four or g2.degree_of(n) == 4
	assert_true(four, "ebenerdig: Kreuzung mit vier Armen")


func test_forced_kind_survives_save_and_load() -> void:
	var m := MapData.new()
	m.map_name = "Test"
	m.nodes = [{"id": 0, "x": 0.0, "z": 0.0, "y": 0.0}, {"id": 1, "x": 100.0, "z": 0.0, "y": 0.0}]
	m.segments = [
		{"id": 0, "a": 0, "b": 1, "class": "GRID", "kind": "strasse", "name": "", "points": []}
	]
	StreetKind.set_forced(m.segments[0], StreetKind.TUNNEL)
	var raw: Dictionary = JSON.parse_string(JSON.stringify(MapCodec.to_dict(m)))
	assert_eq(MapValidator.validate(raw).size(), 0, "gültige Karte")
	var plan := MapPlan.to_plan(MapCodec.from_dict(raw), GroundHeight.new())
	assert_eq(plan.roads[0].forced, StreetKind.TUNNEL, "Tunnel geladen")
	var again := MapData.new()
	MapPlan.from_plan(plan, again)
	assert_eq(str(again.segments[0].get(StreetKind.KEY, "")), "tunnel", "wieder geschrieben")
	StreetKind.set_forced(m.segments[0], 0)
	assert_false(m.segments[0].has(StreetKind.KEY), "Automatisch ohne Schlüssel")
	raw["segmente"][0]["bauart"] = "rutsche"
	assert_true(MapValidator.validate(raw).size() > 0, "Unsinn wird abgelehnt")


func _lift() -> RoadLift:
	var lift := RoadLift.new()
	lift.editor = RoadEditor.new()
	lift.editor.plan = StreetPlanData.new()
	return lift


func test_lift_sets_start_and_forced_kind() -> void:
	var lift := _lift()
	lift.step(1, true)
	lift.step(1, true)
	lift.forced = StreetKind.BRIDGE
	var d := {"line": PackedVector2Array([Vector2(0, 0), Vector2(200, 0)]), "cls": "GRID"}
	var out := lift.profile(d)
	var pts: Array[Vector3] = out["abs"]
	assert_almost_eq(pts[0].y, 2.0, 0.001, "Start 2 m hoch")
	assert_true(out["hand"] and out["store"], "wird gespeichert")
	assert_eq(int(out["forced"]), StreetKind.BRIDGE, "als Brücke")


func test_crossing_gap_rules() -> void:
	if not StreetKind.native():
		return
	var lift := _lift()
	lift.editor.plan.roads = [_poly([Vector3(100, 0, -100), Vector3(100, 0, 100)])]
	var d := {"line": PackedVector2Array([Vector2(0, 0), Vector2(200, 0)]), "cls": "GRID"}
	var at_grade := lift.profile(d)
	assert_eq(int(at_grade["pins"]), 1, "ebenerdig: Kreuzung")
	lift.forced = StreetKind.BRIDGE
	var low := lift.profile(d)
	assert_false(str(low["reason"]).is_empty(), "Brücke zu niedrig: Grund im Label")
	var pts: Array[Vector3] = [
		Vector3(0, 0, 0), Vector3(60, 6, 0), Vector3(140, 6, 0), Vector3(200, 0, 0)
	]
	var c := RoadCrossings.resolve(lift.editor.plan, pts, StreetKind.BRIDGE, Callable())
	assert_eq(int(c["over"]), 1, "6 m drüber: kreuzungsfrei")
	assert_true(str(c["reason"]).is_empty(), "gültig")


func _y_at(pts: Array[Vector3], s: float) -> float:
	var acc := 0.0
	for i: int in pts.size() - 1:
		var d := Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z).length()
		if acc + d >= s:
			return lerpf(pts[i].y, pts[i + 1].y, (s - acc) / d)
		acc += d
	return pts[pts.size() - 1].y


func test_houses_may_stay_over_a_tunnel_but_not_at_the_mouth() -> void:
	var pts: Array[Vector3] = [Vector3(0, 0, 0), Vector3(300, 0, 0)]
	var d := {
		"line": PackedVector2Array([Vector2(0, 0), Vector2(300, 0)]),
		"cls": "GRID",
		"abs": pts,
		"kinds": PackedFloat32Array([0, 50, 1, 50, 250, 3, 250, 300, 1]),
	}
	var zones := RoadBlockers.zones([d])
	var over_tunnel := false
	var mouth := false
	for z: PackedVector2Array in zones:
		over_tunnel = over_tunnel or Geometry2D.is_point_in_polygon(Vector2(150, 0), z)
		mouth = mouth or Geometry2D.is_point_in_polygon(Vector2(55, 0), z)
	assert_false(over_tunnel, "über dem Tunnel bleibt Platz für Häuser")
	assert_true(mouth, "am Tunnelmund nicht")


func test_portal_model_by_width_and_style() -> void:
	var p := TunnelPortalModel.path(8.0, "beton", false)
	assert_true(p.ends_with("portal_beton_8.glb"), p)
	assert_true(
		TunnelPortalModel.path(5.0, "naturstein", false).ends_with("_6.glb"), "nächstbreiteres"
	)
	assert_true(TunnelPortalModel.path(30.0, "beton", false).ends_with("_24.glb"), "breitestes")
	assert_true(TunnelPortalModel.path(4.5, "beton", true).ends_with("_4_5_winter.glb"), "Winter")
	assert_eq(TunnelPortalModel.path(8.0, "glas", false), "", "ohne Modell leer")
	assert_almost_eq(TunnelPortalModel.depth(p), 2.0, 0.01, "Röhre ab dem Anschluss")
	assert_true(TunnelPortalModel.open_half(p, 0.0) > 4.0, "Öffnung aus der Laibung")


func test_portal_style_survives_save_and_load() -> void:
	var seg := {
		"id": 0, "a": 0, "b": 1, "class": "GRID", "kind": "strasse", "name": "", "points": []
	}
	TunnelPortal.set_style(seg, TunnelPortal.STONE)
	assert_eq(str(seg[TunnelPortal.KEY]), "naturstein")
	assert_eq(TunnelPortal.style_of(seg), TunnelPortal.STONE)
	assert_eq(StreetKind.key_errors(seg).size(), 0, "gültig")
	seg[TunnelPortal.KEY] = "holz"
	assert_eq(StreetKind.key_errors(seg).size(), 1, "Unsinn abgelehnt")
	TunnelPortal.set_style(seg, TunnelPortal.AUTO)
	assert_false(seg.has(TunnelPortal.KEY), "Auto ohne Schlüssel")
