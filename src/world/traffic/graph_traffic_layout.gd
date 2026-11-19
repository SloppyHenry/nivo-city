class_name GraphTrafficLayout
extends RefCounted
## Ampeln auf dem neuen [StreetGraph] (E4 S3.2): an jedem signalisierten Knoten
## ([method StreetMarkings.signalled_nodes]) je ankommendem Arm eine
## Fahrzeugampel rechts vor der Haltelinie und je Zebrastreifen zwei
## Fußgängerampeln. Beliebige Winkel: Arme, die etwa parallel zum ersten Arm
## laufen, bilden Achse NS, die übrigen EW ([TrafficPhaseModel] schaltet zwei
## Achsen). Rein, testbar.

## Doppelwinkel-Skalarprodukt, ab dem zwei Arme dieselbe Achse sind (~13°).
const SAME_AXIS_DOT := 0.9
## Abstand der Haltelinie vom Rand der Knotenfläche (wie [StreetMarkings]).
const STOP_FROM_EDGE := (
	StreetMarkings.STOP_GAP + StreetMarkings.ZEBRA_LEN + StreetMarkings.STOP_BACK
)
## Mitte des Zebrastreifens ab Rand der Knotenfläche.
const ZEBRA_MID := StreetMarkings.STOP_GAP + StreetMarkings.ZEBRA_LEN * 0.5


## Alle Ampeln des Graphen.
static func build(graph: StreetGraph, plan: StreetPlanData) -> TrafficLayout:
	var layout := TrafficLayout.new()
	var jd := StreetJunction.junction_data(graph)
	var gone := StreetJunction.absorbed(graph)
	var signalled := StreetMarkings.signalled_nodes(graph, plan)
	for n: int in signalled:
		var arms := _arms(graph, jd, signalled, gone, n)
		if arms.size() < 2:
			continue
		var k := layout.intersection_nodes.size()
		layout.intersection_nodes.append(n)
		var dirs: Array[Vector2] = []
		for i: int in arms:
			dirs.append(StreetJunction.end_tangent(graph.edges[i], n, graph).normalized())
		var axes := axes_for(dirs)
		for j: int in arms.size():
			_add_arm(layout, graph, n, arms[j], axes[j], k)
	layout.intersection_count = layout.intersection_nodes.size()
	return layout


## Achse (0/1) je Arm-Richtung: zwei Gruppen über den doppelten Winkel (Arm
## und Gegenarm fallen zusammen); Mitte 0 ist der erste Arm, Mitte 1 der am
## wenigsten parallele. Liegen alle fast parallel, gibt es nur Achse 0.
static func axes_for(dirs: Array[Vector2]) -> PackedInt32Array:
	var dbl: Array[Vector2] = []
	for d: Vector2 in dirs:
		dbl.append(Vector2.from_angle(d.angle() * 2.0))
	var c0 := dbl[0]
	var c1 := dbl[0]
	for v: Vector2 in dbl:
		if v.dot(c0) < c1.dot(c0):
			c1 = v
	var out := PackedInt32Array()
	for v: Vector2 in dbl:
		var one := c1.dot(c0) < SAME_AXIS_DOT and v.dot(c1) > v.dot(c0)
		out.append(1 if one else 0)
	return out


## Arme des Knotens [n], an denen Zebra und Haltelinie liegen.
static func _arms(
	graph: StreetGraph, jd: Dictionary, signalled: Dictionary, gone: Dictionary, n: int
) -> Array[int]:
	var out: Array[int] = []
	for i: int in graph.edges.size():
		var e := graph.edges[i]
		if gone.has(i) or (e.a != n and e.b != n):
			continue
		var len := StreetMesher.path_length(e.points)
		var s0: float = jd.get(e.a, {}).get("pull", {}).get(i, 0.0)
		var s1: float = len - jd.get(e.b, {}).get("pull", {}).get(i, 0.0)
		if StreetMarkings.crossing_ok(jd, signalled, n, i, s0, s1):
			out.append(i)
	return out


## Fahrzeugampel und Fußgängerampeln des Arms [i] am Knoten [n].
static func _add_arm(
	layout: TrafficLayout, graph: StreetGraph, n: int, i: int, axis: int, k: int
) -> void:
	var e := graph.edges[i]
	var p := StreetSpans.pull(graph, n, i)
	var half := StreetGraph.road_half(e.cls)
	var f: Array = StreetSpans.frame_at(e, StreetSpans.s_from(e, n, p + STOP_FROM_EDGE), 0.0)
	var into := -(f[1] as Vector3) if n == e.a else (f[1] as Vector3)
	var right := TrafficLayout.right_of(into)
	layout.vehicle_positions.append((f[0] as Vector3) + right * (half + TrafficLayout.POLE_SIDE))
	layout.vehicle_dirs.append(into)
	layout.vehicle_axes.append(axis)
	layout.vehicle_intersections.append(k)
	layout.vehicle_edges.append(i)
	if StreetGraph.SIDEWALK_WIDTH[e.cls] <= 0.0:
		return
	var z: Array = StreetSpans.frame_at(e, StreetSpans.s_from(e, n, p + ZEBRA_MID), 0.0)
	var left: Vector3 = z[2]
	for side: float in [-1.0, 1.0]:
		layout.ped_positions.append((z[0] as Vector3) + left * side * (half + 0.6))
		layout.ped_facings.append(-left * side)
		layout.ped_road_axes.append(axis)
		layout.ped_intersections.append(k)
