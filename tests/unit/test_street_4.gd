extends "res://tests/test_case.gd"
## Tests rund um street (zusammengelegt aus 3 Dateien).

# --- street_plan_data ----------------------------------------------
# Tests for StreetPlanData and GroundHeight: loading the plan, heights
# from file or GroundHeight, error cases.

const PLAN := "res://resources/city/street_plan.json"


## The real plan loads: counts as in the JSON, points within the world map
## (±5000 m, `tools/dev/karten/weltkarte_daten.js`; city ±452, A1 up to ±1,900).
func test_load_real_plan() -> void:
	# Without editor overrides: the generated file itself is checked.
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


## Flat plan: every height is 0 (from GroundHeight).
func test_flat_plan_all_y_zero() -> void:
	var data := StreetPlanData.load_file(PLAN, GroundHeight.new())
	const RAISED: Array[String] = ["Südstraße (Brücke)", "Schleife", "Rampe"]
	for road: StreetPlanData.Poly in data.roads + data.tracks:
		for p: Vector3 in road.points:
			if road.name in RAISED:
				assert_true(p.y >= 0.0 and p.y <= 7.0, "Brücke/Rampe zwischen 0 und 7 m")
			else:
				assert_eq(p.y, 0.0, "y = 0 auf flachem Boden")


## A plan with [x, z, y] keeps its y; a missing y comes from the ground.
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


## Missing or broken file -> null, no crash.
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


## GroundHeight is flat and ignores the coordinates.
func test_ground_height_is_flat() -> void:
	var g := GroundHeight.new()
	assert_eq(g.height_at(0.0, 0.0), 0.0, "Mitte 0")
	assert_eq(g.height_at(-452.0, 452.0), 0.0, "Rand 0")


# --- street_plazas -------------------------------------------------
# Tests for StreetPlazas: paving doesn't cover any continuing edge,
# GRID alleys end at the edge of the Broadway ellipses, seven plazas paved.


func test_paved_never_covers_car_edges() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	var pset := StreetPlazas.build(graph, plan)
	var asphalt := StreetMesher.build(graph, plan).asphalt
	printerr("S2.3 tri_counts: ", pset.tri_counts)
	# 99 since the kink nodes (2026-11-21, round plaza 4 triangles fewer).
	assert_true(pset.paved.tris > 90, "Pflaster vorhanden: %d" % pset.paved.tris)
	var v := pset.paved.verts
	var idx := pset.paved.indices
	for t in range(0, idx.size(), 3):
		var a := Vector2(v[idx[t]].x, v[idx[t]].z)
		var b := Vector2(v[idx[t + 1]].x, v[idx[t + 1]].z)
		var c := Vector2(v[idx[t + 2]].x, v[idx[t + 2]].z)
		for p: Vector2 in [(a + b + c) / 3.0, (a + b) * 0.5, (b + c) * 0.5, (c + a) * 0.5]:
			for e: StreetGraph.Edge in graph.edges:
				assert_true(
					# Rounded junction corners leave a strip of the straight roadway to the paving.
					(
						_lateral(p, e) >= StreetGraph.road_half(e.cls) - 0.05
						or not _covers(asphalt, p)
					),
					"Pflaster auf Fahrbahn bei %s" % str(p)
				)


func _covers(surf: StreetMesher.Surface, p: Vector2) -> bool:
	for t: int in range(0, surf.indices.size(), 3):
		var tri := PackedVector2Array()
		for k: int in 3:
			var v := surf.verts[surf.indices[t + k]]
			tri.append(Vector2(v.x, v.z))
		if Geometry2D.point_is_inside_triangle(p, tri[0], tri[1], tri[2]):
			return true
	return false


func test_grid_ends_at_broadway_plaza() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	for p: StreetPlanData.Plaza in plan.plazas:
		if p.kind != "bw":
			continue
		for e: StreetGraph.Edge in graph.edges:
			if e.cls != StreetGraph.Class.GRID:
				continue
			for pt: Vector3 in e.points:
				assert_false(
					StreetPlazas.in_ellipse(p, Vector2(pt.x, pt.z), 0.98),
					"GRID-Punkt %s in %s" % [str(pt), p.name]
				)


func test_clip_roads_splits_polyline() -> void:
	var plan := StreetPlanData.new()
	var pl := StreetPlanData.Plaza.new()
	pl.kind = "bw"
	pl.rx = 10.0
	pl.ry = 5.0
	plan.plazas.append(pl)
	var polys := [
		{
			"cls": StreetGraph.Class.GRID,
			"points": [Vector3(-30, 0, 0), Vector3(30, 0, 0)] as Array[Vector3]
		}
	]
	var out := StreetPlazas.clip_roads(polys, plan)
	assert_eq(out.size(), 2, "zwei Stuecke")
	assert_true(absf(out[0]["points"][1].x + 10.0) < 0.01, "endet bei -10")
	assert_true(absf(out[1]["points"][0].x - 10.0) < 0.01, "beginnt bei 10")


## Lateral distance to the edge's ribbon; points outside the segment length count as far away.
func _lateral(p: Vector2, e: StreetGraph.Edge) -> float:
	var best := INF
	for j in e.points.size() - 1:
		var a := Vector2(e.points[j].x, e.points[j].z)
		var seg := Vector2(e.points[j + 1].x, e.points[j + 1].z) - a
		var len2 := seg.length_squared()
		if len2 < 1e-9:
			continue
		var t := (p - a).dot(seg) / len2
		var eps := 0.05 / sqrt(len2)
		if t > eps and t < 1.0 - eps:
			best = minf(best, absf((p - a).cross(seg.normalized())))
	return best


# --- street_stops --------------------------------------------------
# Stops marked in the map editor: data round trip, the kerb side, bus shelters and taxi stands.


func _street_map() -> MapData:
	var m := MapTemplates.create(&"hauptachsen", 1, 7, "Haltekarte")
	m.stops.clear()
	return m


func test_side_follows_the_click() -> void:
	# Street along +x: a click at +z is on the right of driving towards +x.
	var right := StreetStops.make("taxi", Vector2(10, 0), Vector2(1, 0), Vector2(12, 5))
	assert_almost_eq(float(right["rot"]), 90.0, 0.01)
	var left := StreetStops.make("bus", Vector2(10, 0), Vector2(1, 0), Vector2(12, -5))
	assert_almost_eq(float(left["rot"]), -90.0, 0.01)
	assert_eq(str(left["art"]), "bus")
	var d := StreetStops.direction(left)
	assert_almost_eq(d.x, -1.0, 0.001)


func test_roundtrip_validator_and_history() -> void:
	var m := _street_map()
	var before := MapState.capture(m)
	m.stops.append({"art": "taxi", "x": 5.0, "z": 0.0, "rot": 90.0})
	var d := MapCodec.to_dict(m)
	assert_true(MapValidator.validate(d).is_empty(), str(MapValidator.validate(d)))
	assert_eq(MapCodec.from_dict(d).stops.size(), 1)
	var bad := d.duplicate(true)
	bad["haltepunkte"] = [{"art": "rakete", "x": 0.0, "z": 0.0, "rot": 0.0}]
	assert_false(MapValidator.validate(bad).is_empty(), "unknown kinds are refused")
	MapState.restore(m, before)
	assert_true(m.stops.is_empty(), "undo takes the stop away")


func test_marked_stops_reach_graph_and_taxi_stands() -> void:
	var m := _street_map()
	var s := MapGeometry.nearest_street(m, Vector2(40, 30))
	var on: Vector2 = s["pos"]
	m.stops.append(StreetStops.make("taxi", on, s["dir"], on + Vector2(3, 3)))
	m.stops.append(StreetStops.make("bus", on, s["dir"], on - Vector2(3, 3)))
	var plan := MapPlan.to_plan(m, null)
	var graph := StreetGraph.build(plan)
	assert_eq(graph.stops.size(), 2)
	assert_true(StreetStops.has_bus(graph))
	var specs := StreetStops.bus_specs(graph, 1.5, 0.0)
	assert_eq(specs.size(), 1, "one shelter")
	var at := Vector2(specs[0].position.x, specs[0].position.z)
	assert_true(at.distance_to(on) > 3.0, "on the sidewalk, not the road")
	var net := MobilNet.of(graph)
	if net == null:
		return  # without the native library
	var stands := net.taxi_stands()
	assert_eq(stands.size(), 1, "the marked stand replaces the automatic ones")
	var first: Dictionary = (stands[0] as Dictionary)["plaetze"][0]
	assert_true(Vector2(float(first["x"]), float(first["z"])).distance_to(on) < 20.0)


func test_random_bus_stops_give_way_to_marked_ones() -> void:
	var m := _street_map()
	var plan := MapPlan.to_plan(m, null)
	var graph := StreetGraph.build(plan)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var none: Array[Vector3] = []
	var random := _count_bus(GraphFurniturePlanner.plan(graph, none, rng))
	var s := MapGeometry.nearest_street(m, Vector2(40, 30))
	graph.stops = [StreetStops.make("bus", s["pos"], s["dir"], Vector2(40, 30))]
	rng.seed = 3
	var marked := _count_bus(GraphFurniturePlanner.plan(graph, none, rng))
	assert_eq(marked, 1, "only the marked stop (random ones were %d)" % random)


func test_tool_sets_and_removes_without_camera_is_inert() -> void:
	var t := StopTool.new()
	t.map = _street_map()
	t.active = true
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = true
	assert_false(t.input(mb))
	assert_true(t.map.stops.is_empty())


func _count_bus(specs: Array[StreetFurniturePlanner.FurnitureSpec]) -> int:
	var n := 0
	for s: StreetFurniturePlanner.FurnitureSpec in specs:
		n += int(s.prop == StreetStops.BUS_PROP)
	return n
