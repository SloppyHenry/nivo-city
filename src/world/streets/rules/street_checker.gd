class_name StreetChecker
extends RefCounted
## Checks the street network ([StreetRules]): lean for the editor
## ([method check_built], [StreetNetCheck]); the detailed technical check
## (angles, curves, mesh rules in [StreetMeshCheck]) only for developers.
## Result: [StreetReport]. The tool `tools/dev/karten/street_rules_check.gd` and the
## test `test_street_rules.gd` use this class.


## Load the plan, build graph and meshes, check everything.
static func check(plan: StreetPlanData) -> StreetReport:
	var graph := StreetGraph.build(plan)
	var meshes := StreetMesher.build(graph, plan)
	var marks := StreetMarkings.build(graph, plan)
	var plazas := StreetPlazas.build(graph, plan)
	return check_built(graph, meshes, marks, plazas)


## Check for the street editor: only what matters for the city (connection to the
## network, room for houses, junction areas buildable). [StreetNetCheck]
static func check_built(
	graph: StreetGraph,
	_meshes: StreetMesher.MeshSet,
	_marks: StreetMarkings.MarkingSet,
	_plazas: StreetPlazas.PlazaSet
) -> StreetReport:
	var was := StreetSweep.begin(graph, StreetSweep.wanted())  # checks see the mesh's junctions
	var report := StreetReport.new()
	StreetNetCheck.run(report, graph)
	_check_polygons(report, graph)
	report.stats["knoten"] = graph.nodes.size()
	report.stats["kanten"] = graph.edges.size()
	StreetSweep.finish(graph, was)
	return report


## Detailed technical check of the meshes (developer tool
## `tools/dev/karten/street_rules_check.gd`): angles, curves, overlaps, shards.
static func check_technical(
	graph: StreetGraph,
	meshes: StreetMesher.MeshSet,
	marks: StreetMarkings.MarkingSet,
	plazas: StreetPlazas.PlazaSet
) -> StreetReport:
	var was := StreetSweep.begin(graph, StreetSweep.wanted())
	var report := StreetReport.new()
	check_graph(report, graph)
	_check_polygons(report, graph)
	StreetMeshCheck.run(report, meshes, marks, plazas)
	StreetEdgeCheck.run(report, graph, plazas.pieces)
	StreetSweep.finish(graph, was)
	return report


## Graph rules: angles, curve radius, straight share, transitions, stubs.
static func check_graph(report: StreetReport, graph: StreetGraph) -> void:
	var jd := StreetJunction.junction_data(graph)
	var types := {}
	for n: int in graph.nodes.size():
		var pos := Vector2(graph.nodes[n].x, graph.nodes[n].z)
		_check_node(report, graph, n, pos, jd, types)
	for i: int in graph.edges.size():
		_check_edge(report, graph, i, jd)
	report.stats["knotentypen"] = types
	report.stats["knoten"] = graph.nodes.size()
	report.stats["kanten"] = graph.edges.size()
	report.stats["verbünde"] = StreetJunction.clusters(graph).size()
	report.stats["verschmolzene_kanten"] = StreetJunction.absorbed(graph).size()


static func _check_node(
	report: StreetReport,
	graph: StreetGraph,
	n: int,
	pos: Vector2,
	jd: Dictionary,
	types: Dictionary
) -> void:
	var deg := graph.degree_of(n)
	if deg == 2 and graph.node_classes[n].size() == 1 and not _is_knick_node(graph, n):
		report.add("bend_node", pos, "Knoten %d: zwei Kanten gleicher Klasse" % n)
	if not jd.has(n):
		return
	var shape: StreetNodeShape = jd[n]["shape"]
	var key: String = StreetRules.NodeType.keys()[shape.type]
	types[key] = int(types.get(key, 0)) + 1
	if shape.min_angle_deg < StreetRules.MIN_ARM_ANGLE_DEG:
		report.add("arm_angle", pos, "%.1f° zwischen zwei Armen" % shape.min_angle_deg)
	if shape.type == StreetRules.NodeType.TRANSITION:
		_check_taper(report, shape, pos)


## Corner node (kink) with two arms: intended, not a polyline to dissolve.
static func _is_knick_node(graph: StreetGraph, n: int) -> bool:
	var near: Array[Vector3] = []
	for e: StreetGraph.Edge in graph.edges:
		if e.a == n:
			near.append(e.points[1])
		elif e.b == n:
			near.append(e.points[e.points.size() - 2])
	return near.size() == 2 and StreetNormalizer.is_knick(near[0], graph.nodes[n], near[1])


static func _check_taper(report: StreetReport, shape: StreetNodeShape, pos: Vector2) -> void:
	var delta := absf(float(shape.arms[0]["half"]) - float(shape.arms[1]["half"]))
	if delta < 0.05:
		return
	# The transition lies fully on the narrower arm (StreetGap._taper).
	var need := StreetRules.taper_length(delta)
	var k := 0 if float(shape.arms[0]["half"]) < float(shape.arms[1]["half"]) else 1
	if shape.cuts[k] < need - 0.05:
		report.add("taper", pos, "Übergang %.1f m statt %.1f m" % [shape.cuts[k], need])


static func _check_edge(report: StreetReport, graph: StreetGraph, i: int, jd: Dictionary) -> void:
	var e := graph.edges[i]
	var mid := Vector2(e.points[e.points.size() / 2].x, e.points[e.points.size() / 2].z)
	var length := StreetMesher.path_length(e.points)
	for n: int in [e.a, e.b]:
		if graph.degree_of(n) == 1 and not graph.cul_nodes.has(n) and length < StreetRules.MIN_STUB:
			report.add("stub", mid, "Stichkante %.1f m" % length)
	_check_curve(report, e)
	for n: int in [e.a, e.b]:
		if jd.has(n):
			var cut: float = jd[n]["pull_sw"].get(i, 0.0)
			var dev := _lead_deviation(graph, e, n, cut)
			if dev > 0.12:
				var p := Vector2(graph.nodes[n].x, graph.nodes[n].z)
				report.add("lead_in", p, "Kante %d weicht %.2f m ab" % [i, dev])


## Smallest curve radius of the polyline against the class value.
static func _check_curve(report: StreetReport, e: StreetGraph.Edge) -> void:
	var min_r := StreetRules.min_curve_radius(e.cls)
	for j: int in range(1, e.points.size() - 1):
		var d0 := Vector2(e.points[j].x - e.points[j - 1].x, e.points[j].z - e.points[j - 1].z)
		var d1 := Vector2(e.points[j + 1].x - e.points[j].x, e.points[j + 1].z - e.points[j].z)
		var turn := absf(d0.angle_to(d1))
		if turn < 0.01:
			continue
		var radius := (d0.length() + d1.length()) * 0.5 / turn
		if radius < min_r * StreetRules.CURVE_TOLERANCE:
			var p := Vector2(e.points[j].x, e.points[j].z)
			report.add("curve_radius", p, "R = %.1f m < %.0f m" % [radius, min_r])


## Largest deviation of the polyline from the end tangent within [cut] m.
static func _lead_deviation(graph: StreetGraph, e: StreetGraph.Edge, n: int, cut: float) -> float:
	var dir := StreetJunction.end_tangent(e, n, graph)
	var origin := Vector2(graph.nodes[n].x, graph.nodes[n].z)
	var pts: Array[Vector3] = e.points.duplicate()
	if e.a != n:
		pts.reverse()
	var worst := 0.0
	var acc := 0.0
	for j: int in range(1, pts.size()):
		var q := Vector2(pts[j].x, pts[j].z)
		acc = origin.distance_to(Vector2(pts[j - 1].x, pts[j - 1].z))
		if acc >= cut:
			break
		worst = maxf(worst, absf((q - origin).cross(dir)))
	return worst


## Junction areas must be triangulable.
static func _check_polygons(report: StreetReport, graph: StreetGraph) -> void:
	for cl: StreetJunction.Cluster in StreetJunction.clusters(graph):
		for polys: Array in [cl.asphalt, cl.sidewalk, cl.curb]:
			for poly: PackedVector2Array in polys:
				if StreetPolygons.triangles(poly).is_empty():
					var c := Vector2.ZERO
					for v: Vector2 in poly:
						c += v / poly.size()
					report.add("triangulation", c, "Polygon mit %d Ecken" % poly.size())
