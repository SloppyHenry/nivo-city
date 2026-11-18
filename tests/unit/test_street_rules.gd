extends "res://tests/test_case.gd"
## Tests für das Straßenregelwerk (`src/world/streets/rules/`,
## `docs/STRASSENREGELN.md`): der echte Plan hat 0 Verstöße, Regelfunktionen
## und Knotentypen verhalten sich wie dokumentiert.

const PLAN := "res://resources/city/street_plan.json"


## Hauptprüfung: Plan -> Graph -> Meshes erfüllt alle Regeln.
func test_plan_has_no_rule_violations() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new())
	var report := StreetChecker.check(plan)
	assert_eq(report.total(), 0, "Regelverstöße:\n%s" % report.text(10))


func test_all_rules_are_registered() -> void:
	for rule: String in [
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
