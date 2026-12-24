extends "res://tests/test_case.gd"
## Tests rund um street (zusammengelegt aus 2 Dateien).

# --- street_graph --------------------------------------------------
# Tests for StreetGraph and GraphGeometry: intersection, node merging,
# connectivity, grades. Test first, then the implementation counts.

const PLAN := "res://resources/city/street_plan.json"


## The generated plan (without manual work, which may have dead ends
## and loose parts; the check reports those): all car edges in one component, no
## footpaths and no residential streets/lanes in the car graph.
func test_real_plan_car_edges_connected() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new(), false)
	var graph := StreetGraph.build(plan)
	assert_true(graph.edges.size() > 50, "Genug Kanten: %d" % graph.edges.size())
	for e: StreetGraph.Edge in graph.edges:
		assert_true(StreetGraph.GRAPH_CLASSES.has(e.cls), "Nur Graph-Klassen im Graphen")
	var seen := {}
	var queue: Array[int] = [0]
	seen[0] = true
	while not queue.is_empty():
		var n: int = queue.pop_back()
		for m: int in graph.neighbors(n):
			if not seen.has(m):
				seen[m] = true
				queue.append(m)
	assert_eq(seen.size(), graph.nodes.size(), "Alle Car-Knoten in einer Komponente")


## Broadway junctions have degree 4 (no six-way junctions at old grid junctions).
func test_broadway_crossings_have_degree_4() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	for n: int in graph.nodes.size():
		if not graph.node_classes[n].has(StreetGraph.Class.MAIN):
			continue
		var deg := graph.degree_of(n)
		# T (3) or + (4): stubs and short edges at the Broadway are dropped by rule.
		if deg > 2:
			assert_true(
				deg == 3 or deg == 4, "Broadway-Knoten Grad 3/4 bei %s" % str(graph.nodes[n])
			)


## Degree-1 nodes lie only at gates, turnarounds (distance < 2 m) or at the
## city edge (streets end outside at the edge until connections come). Generated
## plan without manual work: dead ends are allowed in the editor.
func test_degree_1_only_at_gates_culs_or_edge() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new(), false)
	var graph := StreetGraph.build(plan)
	var anchors: Array[Vector2] = []
	for g: StreetPlanData.Point in plan.gates:
		anchors.append(Vector2(g.point.x, g.point.z))
	for c: StreetPlanData.Point in plan.cul_de_sacs:
		anchors.append(Vector2(c.point.x, c.point.z))
	var polys: Array = []
	for r: StreetPlanData.Poly in plan.roads:
		polys.append({"cls": r.cls, "points": r.points})
	anchors.append_array(StreetPlazas.rim_points(StreetPlazas.clip_roads(polys, plan), plan))
	var plazas: Array[Vector2] = []
	for pl: StreetPlanData.Plaza in plan.plazas:
		plazas.append(Vector2(pl.center.x, pl.center.z))
	var count := 0
	for n: int in graph.nodes.size():
		if graph.degree_of(n) != 1:
			continue
		count += 1
		var p := Vector2(graph.nodes[n].x, graph.nodes[n].z)
		var near := false
		for a: Vector2 in anchors:
			if p.distance_to(a) < 2.0:
				near = true
		var at_plaza := false
		for a: Vector2 in plazas:
			if p.distance_to(a) < 25.0:
				at_plaza = true
		var at_edge := absf(p.x) >= plan.half_extent - 3.0 or absf(p.y) >= plan.half_extent - 3.0
		assert_true(
			near or at_edge or at_plaza, "Grad-1 nur an Gate/Wendehammer/Rand/Platz: %s" % str(p)
		)
	assert_true(count > 0, "Es gibt Endknoten")


## Flat plan: no grade violations in any class.
func test_flat_plan_has_no_grade_violations() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	for cls: int in StreetGraph.Class.size():
		if cls == StreetGraph.Class.FOOTPATH:
			continue
		assert_eq(graph.grade_violations(cls).size(), 0, "Keine Verstöße in Klasse %d" % cls)


## Synthetic: two crossing lines give 4 edges and a degree-4 node.
func test_crossing_splits_into_four_edges() -> void:
	var graph := (
		StreetGraph
		. build_from_polys(
			[
				{
					"cls": StreetGraph.Class.GRID,
					"points": [Vector3(-100, 0, 0), Vector3(100, 0, 0)]
				},
				{
					"cls": StreetGraph.Class.MAIN,
					"points": [Vector3(0, 0, -100), Vector3(0, 0, 100)]
				},
			]
		)
	)
	assert_eq(graph.edges.size(), 4, "Vier Kanten nach dem Schnitt")
	assert_eq(graph.nodes.size(), 5, "Mitte + vier Enden")
	var mid := -1
	for n: int in graph.nodes.size():
		if graph.nodes[n].length() < 1.0:
			mid = n
	assert_true(mid >= 0, "Mittlerer Knoten gefunden")
	assert_eq(graph.degree_of(mid), 4, "Kreuzung hat Grad 4")
	assert_eq(graph.edges_of(StreetGraph.Class.MAIN).size(), 2, "Zwei MAIN-Kanten")
	var e := graph.nearest_edge(Vector2(50.0, 0.4))
	assert_eq(graph.edges[e].cls, StreetGraph.Class.GRID, "nearest_edge findet GRID")


## Node merging: two ends 0.5 m apart end up on one node.
func test_close_endpoints_merge() -> void:
	var graph := (
		StreetGraph
		. build_from_polys(
			[
				{"cls": StreetGraph.Class.GRID, "points": [Vector3(0, 0, 0), Vector3(0, 0, 100)]},
				{
					"cls": StreetGraph.Class.GRID,
					"points": [Vector3(0.5, 0, 100), Vector3(0.5, 0, 200)]
				},
			]
		)
	)
	assert_eq(graph.nodes.size(), 3, "Nahes Ende gemerged")
	assert_eq(graph.degree_of(1), 2, "Mittlerer Knoten Grad 2")


## Ramp: 7 m over 100 m violates MAIN (6 %), GRID (8 %) with 4 m doesn't; all
## edge arms of a node share its y.
func test_ramp_grade_violations_and_shared_node_y() -> void:
	var graph := (
		StreetGraph
		. build_from_polys(
			[
				{"cls": StreetGraph.Class.MAIN, "points": [Vector3(0, 0, 0), Vector3(100, 7, 0)]},
				{"cls": StreetGraph.Class.GRID, "points": [Vector3(0, 0, 50), Vector3(100, 4, 50)]},
				{
					"cls": StreetGraph.Class.GRID,
					"points": [Vector3(50, 0, -50), Vector3(50, 3.5, 0)]
				},
			]
		)
	)
	# Both MAIN arms of the ramp (it is split at the crossing GRID) are 7 %
	assert_eq(graph.grade_violations(StreetGraph.Class.MAIN).size(), 2, "Beide MAIN-Arme verstoßen")
	assert_eq(graph.grade_violations(StreetGraph.Class.GRID).size(), 0, "GRID-Rampe ok (4 % < 8 %)")
	# Node in the middle: both GRID arms and the MAIN arm share its y
	var mid := -1
	for n: int in graph.nodes.size():
		if absf(graph.nodes[n].x - 50.0) < 1.0 and absf(graph.nodes[n].z) < 1.0:
			mid = n
	assert_true(mid >= 0, "Mittlerer Knoten da")
	for e: StreetGraph.Edge in graph.edges:
		if e.a == mid or e.b == mid:
			var end: Vector3 = e.points[0] if e.a == mid else e.points[e.points.size() - 1]
			assert_eq(end.y, graph.nodes[mid].y, "Kantenarm teilt die Knoten-Höhe")


# --- street_lamp_assets --------------------------------------------
# Tests for StreetLampAssets: GLB poles per kind and light points
# from the extras lichthoehe_m / ausleger_m.

## Tolerance when comparing light points.
const EPS: float = 0.01


## All three GLB poles draw a mesh with surfaces.
func test_housing_meshes_built() -> void:
	for kind: int in StreetLampAssets.GLB_PATHS.size():
		var mesh: ArrayMesh = StreetLampAssets.housing_mesh(kind)
		assert_true(mesh != null, "Mast-Mesh da für Art %d" % kind)
		assert_true(mesh.get_surface_count() > 0, "Oberflächen im Mast-Mesh %d" % kind)


## Light height per kind comes from the GLB extra lichthoehe_m (±1 cm).
func test_light_height_from_extras() -> void:
	for kind: int in StreetLampAssets.GLB_PATHS.size():
		var inst: Node3D = load(StreetLampAssets.GLB_PATHS[kind]).instantiate()
		var height: float = float(GlbMeta.extras(inst).get("lichthoehe_m", 0.0))
		inst.free()
		var offsets: Array[Vector3] = StreetLampAssets.light_offsets(kind)
		assert_true(offsets.size() >= 1, "Mindestens ein Lichtpunkt für Art %d" % kind)
		for offset: Vector3 in offsets:
			assert_almost_eq(offset.y, height, EPS, "Lichthöhe = lichthoehe_m, Art %d" % kind)


## Street lamp and old lamp have an arm to the side -Z,
## the double lamp two light points on both sides (±ausleger_m).
func test_light_offsets_match_extras() -> void:
	var single: Array[Vector3] = StreetLampAssets.light_offsets(LampLayout.Kind.STANDARD)
	assert_eq(single.size(), 1, "Strassenlaterne: ein Lichtpunkt")
	assert_almost_eq(single[0].z, -1.6, EPS, "Ausleger 1.6 m auf -Z")
	var old: Array[Vector3] = StreetLampAssets.light_offsets(LampLayout.Kind.OLD)
	assert_eq(old.size(), 1, "Alte Laterne: ein Lichtpunkt")
	assert_almost_eq(old[0].z, 0.0, EPS, "Alte Laterne ohne Ausleger")
	assert_almost_eq(old[0].y, 4.0, EPS, "Alte Laterne lichthoehe_m 4.0")
	var double: Array[Vector3] = StreetLampAssets.light_offsets(LampLayout.Kind.DOUBLE)
	assert_eq(double.size(), 2, "Doppellaterne: zwei Lichtpunkte")
	assert_almost_eq(double[0].z, -double[1].z, EPS, "Mittelstreifen symmetrisch")
	assert_almost_eq(absf(double[0].z), 1.6, EPS, "Doppellaterne ausleger_m 1.6")


## Every light point sits at the glowing glass of its lantern, and the glass at the housing:
## nothing glows in the air beside the arm.
func test_light_points_sit_at_the_glass() -> void:
	for kind: int in StreetLampAssets.GLB_PATHS.size():
		var glass := StreetLampAssets.glass_mesh(kind)
		assert_eq(glass.get_surface_count(), 1, "Glas da für Art %d" % kind)
		var faces := glass.get_faces()
		for offset: Vector3 in StreetLampAssets.light_offsets(kind):
			var gap := INF
			for v: Vector3 in faces:
				gap = minf(gap, v.distance_to(offset))
			assert_true(gap < 0.45, "Art %d: Licht %.2f m neben dem Glas" % [kind, gap])
		var housing := StreetLampAssets.housing_mesh(kind).get_aabb().grow(0.02)
		var out := glass.get_aabb()
		assert_true(
			housing.position.z <= out.position.z and housing.end.z >= out.end.z,
			"Art %d: Glas ragt aus dem Gehäuse" % kind
		)


## Placement turns the arm (local -Z) toward [facing].
func test_placement_points_arm_at_facing() -> void:
	var facing := Vector3(1.0, 0.0, 0.0)
	var placement := StreetLampAssets.glb_placement(Vector3.ZERO, facing)
	var offset: Vector3 = StreetLampAssets.light_offsets(LampLayout.Kind.STANDARD)[0]
	var world: Vector3 = placement * offset
	assert_almost_eq(world.x, -offset.z, EPS, "Ausleger zeigt auf +X (facing)")
	assert_almost_eq(world.z, offset.x, EPS, "kein Seitenversatz")


## Box lantern of the look reference: one light point in the cube head, no arm.
func test_box_lantern_has_head_light_without_arm() -> void:
	var box: Array[Vector3] = StreetLampAssets.light_offsets(LampLayout.Kind.BOX)
	assert_eq(box.size(), 1, "Kastenlaterne: ein Lichtpunkt")
	assert_almost_eq(box[0].z, 0.0, EPS, "Kastenlaterne ohne Ausleger")
	assert_almost_eq(box[0].y, 4.2, EPS, "Kastenlaterne lichthoehe_m 4.2")


## Grid streets get the box lantern, the larger roads keep their arm lamps.
func test_grid_streets_use_box_lantern() -> void:
	assert_eq(GraphLampLayout.kind_for(StreetGraph.Class.GRID), LampLayout.Kind.BOX)
	assert_eq(GraphLampLayout.kind_for(StreetGraph.Class.COLLECTOR), LampLayout.Kind.STANDARD)
	assert_eq(GraphLampLayout.kind_for(StreetGraph.Class.MAIN), LampLayout.Kind.DOUBLE)
