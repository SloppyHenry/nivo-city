class_name StreetEditorExport
extends RefCounted
## Wandelt Plan, Graph und Prüfbericht in das JSON-Format des Straßeneditors
## (`archiv/strassen_editor/STRASSENEDITOR.md`, `archiv/strassen_editor/`). Reine Funktionen.

## Formatversion von `netz.json`.
const VERSION := 1


## Gesamtes Editor-Dokument.
static func to_dict(
	plan: StreetPlanData,
	graph: StreetGraph,
	report: StreetReport,
	overrides: Dictionary,
	override_log: Array[String]
) -> Dictionary:
	var ops: Array = overrides.get("ops", [])
	return {
		"version": VERSION,
		"half_extent": plan.half_extent,
		"classes": classes(),
		"kinds": StreetEditorTypes.kinds(),
		"street_types": StreetEditorTypes.street_types(),
		"rules": rules(),
		"graph": graph_dict(graph),
		"plan": plan_dict(plan),
		"overrides": overrides,
		"applied_ops": ops.size(),
		"override_log": override_log,
		"report": report_dict(report),
	}


## Klassentabelle: Name, Breiten, Radien, ob im Graphen.
static func classes() -> Array:
	var out: Array = []
	for cls: int in StreetGraph.ROAD_WIDTH.size():
		(
			out
			. append(
				{
					"id": cls,
					"name": class_name_of(cls),
					"road_width": StreetGraph.ROAD_WIDTH[cls],
					"sidewalk": StreetGraph.SIDEWALK_WIDTH[cls],
					"min_curve_radius": StreetRules.min_curve_radius(cls),
					"corner_radius": StreetRules.CORNER_RADIUS[cls],
					"in_graph": StreetGraph.GRAPH_CLASSES.has(cls),
				}
			)
		)
	return out


## Regelparameter, die der Editor für seine Vorschau-Prüfung braucht.
static func rules() -> Dictionary:
	return {
		"min_arm_angle_deg": StreetRules.MIN_ARM_ANGLE_DEG,
		"curve_tolerance": StreetRules.CURVE_TOLERANCE,
		"bezier_k": StreetRules.BEZIER_K,
		"near_end_snap": StreetRules.NEAR_END_SNAP,
		"near_loose": StreetRules.NEAR_LOOSE,
		"min_lot_depth": StreetRules.MIN_LOT_DEPTH,
		"knick_min_deg": StreetRules.KNICK_MIN_DEG,
		"min_stub": StreetRules.MIN_STUB,
		"node_merge": StreetGraph.NODE_MERGE_M,
		"move_tol": StreetOverrides.MOVE_TOL,
	}


## Klassenname ("GRID"), Gleise/unbekannt = "TRACK".
static func class_name_of(cls: int) -> String:
	var keys := StreetGraph.Class.keys()
	return str(keys[cls]) if cls >= 0 and cls < keys.size() else "TRACK"


## Knoten [[x, z, y]], Kanten {a, b, class, points [[x, z]]}, Wendehämmer.
static func graph_dict(graph: StreetGraph) -> Dictionary:
	var nodes: Array = []
	for p: Vector3 in graph.nodes:
		nodes.append([_r(p.x), _r(p.z), _r(p.y)])
	var edges: Array = []
	for e: StreetGraph.Edge in graph.edges:
		(
			edges
			. append(
				{
					"kind": "strasse",
					"a": e.a,
					"b": e.b,
					"class": class_name_of(e.cls),
					"points": flat(e.points),
				}
			)
		)
	return {"nodes": nodes, "edges": edges, "cul_nodes": graph.cul_nodes.keys()}


## Plan-Ebenen zum Anzeigen: Wege außerhalb des Graphen, Gleise, Brücken, Plätze, Gebiete.
static func plan_dict(plan: StreetPlanData) -> Dictionary:
	var other: Array = []
	for r: StreetPlanData.Poly in plan.roads:
		if not StreetGraph.GRAPH_CLASSES.has(r.cls):
			other.append(_poly(r))
	var tracks: Array = []
	for r: StreetPlanData.Poly in plan.tracks:
		tracks.append(_poly(r))
	var bridges: Array = []
	for r: StreetPlanData.Poly in plan.bridges:
		bridges.append(_poly(r))
	var plazas: Array = []
	for p: StreetPlanData.Plaza in plan.plazas:
		plazas.append(_plaza(p))
	var areas: Array = []
	for a: StreetPlanData.Area in plan.areas:
		var poly: Array = []
		for q: Vector2 in a.polygon:
			poly.append([_r(q.x), _r(q.y)])
		areas.append({"name": a.name, "rect": _rect(a.rect), "polygon": poly})
	return {
		"other_roads": other,
		"tracks": tracks,
		"bridges": bridges,
		"plazas": plazas,
		"areas": areas,
		"canal": _rect(plan.canal_rect),
		"gates": _points(plan.gates),
		"cul_de_sacs": _points(plan.cul_de_sacs),
	}


## Verstöße {rule, x, z, msg}, Zähler, Regeltexte, Kennzahlen.
static func report_dict(report: StreetReport) -> Dictionary:
	var items: Array = []
	for v: Dictionary in report.violations:
		var p: Vector2 = v["pos"]
		items.append({"rule": v["rule"], "x": _r(p.x), "z": _r(p.y), "msg": v["msg"]})
	return {
		"violations": items,
		"counts": report.counts,
		"rule_texts": StreetReport.RULES,
		"stats": report.stats,
	}


## Polylinie als [[x, z], ...].
static func flat(points: Array[Vector3]) -> Array:
	var out: Array = []
	for p: Vector3 in points:
		out.append([_r(p.x), _r(p.z)])
	return out


static func _poly(r: StreetPlanData.Poly) -> Dictionary:
	var kind := "gleis" if r.cls < 0 else "strasse"
	if StreetOverrides.PARK_CLASSES.has(r.cls):
		kind = "parkweg"
	return {"kind": kind, "class": class_name_of(r.cls), "name": r.name, "points": flat(r.points)}


static func _plaza(p: StreetPlanData.Plaza) -> Dictionary:
	return {
		"name": p.name,
		"kind": p.kind,
		"center": [_r(p.center.x), _r(p.center.z)],
		"radius": p.radius,
		"rx": p.rx,
		"ry": p.ry,
		"angle_deg": p.angle_deg,
	}


static func _points(list: Array[StreetPlanData.Point]) -> Array:
	var out: Array = []
	for p: StreetPlanData.Point in list:
		out.append({"name": p.name, "point": [_r(p.point.x), _r(p.point.z)], "radius": p.radius})
	return out


static func _rect(r: Rect2) -> Array:
	return [_r(r.position.x), _r(r.position.y), _r(r.end.x), _r(r.end.y)]


static func _r(v: float) -> float:
	return snappedf(v, 0.01)
