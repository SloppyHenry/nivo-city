extends "res://tests/test_case.gd"
## Tests für das Straßenregelwerk (`src/world/streets/rules/`,
## `docs/technik/STRASSENREGELN.md`): der echte Plan hat 0 Verstöße, Regelfunktionen
## und Knotentypen verhalten sich wie dokumentiert.

const PLAN := "res://resources/city/street_plan.json"


## Hauptprüfung: generierter Plan -> Graph erfüllt die Editor-Prüfung. Die
## Handarbeit (Overrides) darf offene Punkte haben, die zeigt der Editor.
func test_plan_has_no_rule_violations() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new(), false)
	var report := StreetChecker.check(plan)
	assert_eq(report.total(), 0, "Regelverstöße:\n%s" % report.text(10))


func test_all_rules_are_registered() -> void:
	for rule: String in [
		"nicht_angebunden",
		"fast_angebunden",
		"bauplatz",
		"arm_angle",
		"curve_radius",
		"lead_in",
		"bend_node",
		"taper",
		"stub",
		"triangulation",
		"asphalt_overlap",
		"sidewalk_overlap",
		"curb_overlap",
		"degenerate",
		"facing",
		"marking_off",
		"plaza_overlap"
	]:
		assert_true(StreetReport.RULES.has(rule), "Regel %s fehlt" % rule)


func test_corner_radius_is_symmetric_and_shrinks_with_class() -> void:
	var main_main := StreetRules.corner_radius(StreetGraph.Class.MAIN, StreetGraph.Class.MAIN)
	var grid_grid := StreetRules.corner_radius(StreetGraph.Class.GRID, StreetGraph.Class.GRID)
	assert_true(main_main > grid_grid, "große Klassen haben größere Radien")
	assert_almost_eq(
		StreetRules.corner_radius(StreetGraph.Class.MAIN, StreetGraph.Class.GRID),
		StreetRules.corner_radius(StreetGraph.Class.GRID, StreetGraph.Class.MAIN),
		0.001,
		"symmetrisch"
	)


func test_taper_length_has_minimum() -> void:
	assert_true(StreetRules.taper_length(0.5) >= StreetRules.TAPER_MIN, "Mindestlänge")
	assert_true(
		StreetRules.taper_length(10.0) >= 10.0 * StreetRules.TAPER_RATIO - 0.001, "Verhältnis"
	)


func test_short_stub_next_to_edge_is_dropped_without_loops() -> void:
	var graph := (
		StreetGraph
		. build_from_polys(
			[
				{"cls": 3, "points": [Vector3(0, 0, 0), Vector3(0, 0, 100)]},
				{"cls": 3, "points": [Vector3(-60, 0, 50), Vector3(2, 0, 50)]},
			]
		)
	)
	StreetNormalizer.drop_stubs(graph)
	StreetNormalizer.snap_near_ends(graph)
	graph.compact()
	for e: StreetGraph.Edge in graph.edges:
		assert_true(e.a != e.b, "keine Schleife")
		assert_true(StreetMesher.path_length(e.points) >= StreetRules.MIN_STUB, "kein Stumpf")
	assert_eq(graph.edges.size(), 3, "Kreuzung bleibt als T mit drei Armen")


func test_shard_rule_flags_thin_sliver_but_not_sidewalk_strip() -> void:
	var sliver := PackedVector2Array([Vector2(0, 0), Vector2(30, 0), Vector2(30, 0.4)])
	var strip := PackedVector2Array([Vector2(0, 0), Vector2(30, 0), Vector2(30, 3), Vector2(0, 3)])
	var report := StreetReport.new()
	StreetEdgeCheck._shards(
		report, [sliver], StreetRules.MIN_SHARD_WIDTH, StreetRules.MIN_SHARD_AREA
	)
	assert_eq(report.counts.get("shard", 0), 1, "Scherbe erkannt")
	var ok := StreetReport.new()
	StreetEdgeCheck._shards(ok, [strip], StreetRules.MIN_SHARD_WIDTH, StreetRules.MIN_SHARD_AREA)
	assert_eq(ok.counts.get("shard", 0), 0, "normaler Gehweg ist keine Scherbe")


func test_open_parts_removes_slivers_keeps_large_pieces() -> void:
	var sliver := PackedVector2Array([Vector2(0, 0), Vector2(40, 0), Vector2(40, 1.0)])
	var big := PackedVector2Array(
		[Vector2(0, 10), Vector2(20, 10), Vector2(20, 30), Vector2(0, 30)]
	)
	var out := StreetPolygons.open_parts([sliver, big])
	assert_eq(out.size(), 1, "nur die große Fläche bleibt")
	assert_almost_eq(StreetPolygons.area(out[0]), 400.0, 1.0, "Fläche unverändert")


func test_taper_lies_on_narrow_arm() -> void:
	var g := StreetGap.compute(Vector2(1, 0), Vector2(-1, 0), 4.0, 11.0, 5.0)
	assert_eq(g["kind"], "taper")
	assert_almost_eq(
		g["need_i"], StreetRules.taper_length(7.0), 0.01, "schmaler Arm trägt den Übergang"
	)
	assert_almost_eq(g["need_j"], 0.0, 0.01, "breiter Arm endet am Knoten")


func test_edge_step_flags_node_area_overhanging_neighbour() -> void:
	var e := StreetGraph.Edge.new()
	e.a = 0
	e.b = 1
	e.points = [Vector3(0, 0, 0), Vector3(30, 0, 0)]
	var narrow := PackedVector2Array(
		[Vector2(25, -4), Vector2(35, -4), Vector2(35, 4), Vector2(25, 4)]
	)
	var wide := PackedVector2Array(
		[Vector2(25, -9), Vector2(35, -9), Vector2(35, 9), Vector2(25, 9)]
	)
	var bad := StreetReport.new()
	StreetEdgeCheck._reach(bad, e, 0, 30.0, 8.0, narrow)
	assert_true(int(bad.counts.get("edge_step", 0)) >= 1, "Überstand erkannt")
	var ok := StreetReport.new()
	StreetEdgeCheck._reach(ok, e, 0, 30.0, 8.0, wide)
	assert_eq(ok.counts.get("edge_step", 0), 0, "passender Nachbar")


## Autobahn und Rampen (E3 S2.8): Autoklassen, Autobahn zählt als Hauptstraße.
func test_highway_classes() -> void:
	assert_true(StreetGraph.CAR_CLASSES.has(StreetGraph.Class.HIGHWAY))
	assert_true(StreetGraph.CAR_CLASSES.has(StreetGraph.Class.RAMP))
	assert_true(StreetRules.is_major(StreetGraph.Class.HIGHWAY))
	assert_false(StreetRules.is_major(StreetGraph.Class.RAMP))
	assert_eq(StreetRules.MIN_CURVE_RADIUS.size(), StreetGraph.Class.size())
	assert_eq(StreetRules.CORNER_RADIUS.size(), StreetGraph.Class.size())
	assert_eq(StreetGraph.SIDEWALK_WIDTH[StreetGraph.Class.HIGHWAY], 0.0)
