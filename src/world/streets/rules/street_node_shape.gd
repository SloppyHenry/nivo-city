class_name StreetNodeShape
extends RefCounted
## Junction model of a node: the arms give three concentric
## outlines — roadway ([member asphalt]), outer curb edge ([member curb])
## and outer sidewalk edge ([member band]) —, each with corner rounding
## ([StreetGap]). Every arm ends at [member cut_of] (from the node center) on
## a cross line; the edge's ribbons start there. Pure geometry.

## Knoten-Index.
var node: int = -1
## Knotenmitte (xz).
var center: Vector2 = Vector2.ZERO
## Knotentyp ([enum StreetRules.NodeType]).
var type: int = StreetRules.NodeType.END
## Arms sorted by angle: {"i", "dir", "half", "band", "len", "cls"}.
var arms: Array = []
## Cutback length per arm (index as in [member arms]).
var cuts: Array[float] = []
## Cutback length per edge index.
var cut_of: Dictionary = {}
## Cutback of the sidewalk ribbons per arm (>= [member cuts]) and per edge index.
var cuts_sw: Array[float] = []
var cut_sw_of: Dictionary = {}
## Umrisse in Weltkoordinaten (xz).
var asphalt: PackedVector2Array = PackedVector2Array()
var curb: PackedVector2Array = PackedVector2Array()
var band: PackedVector2Array = PackedVector2Array()
## Smallest angle between two arms in degrees (180 with < 2 arms).
var min_angle_deg: float = 180.0
## Swept outline: the roadway corner radius is at least the sidewalk width plus this, so
## the sidewalk's outer corner stays a real arc ([method StreetNodeSwept.corner]).
const WALK_ROOM := 0.5

## Outline points closer than this to the arm ends beside them are dropped (m).
const MIN_GAP := 0.05
## Fillet radius between a turnaround's arm edges and its circle (m).
const CUL_FILLET := 6.0

## Roadway cutbacks before [method _unify_cuts] (lanes, markings and absorption keep them).
var road_cuts: Array[float] = []
## Graph while building with one cutback per arm ([StreetSweep]); null = separate
## roadway and sidewalk cutbacks along straight arms (old meshing).
var graph_ref: StreetGraph = null


## Builds the shape of node [n]; [cul]: turnaround per plan. [edges]:
## incident edges from [method StreetJunction.incidence] (empty = search itself).
static func build(
	graph: StreetGraph, n: int, cul: bool, edges: PackedInt32Array = PackedInt32Array()
) -> StreetNodeShape:
	var s := StreetNodeShape.new()
	s.graph_ref = graph if StreetSweep.active(graph) else null
	s.node = n
	s.center = Vector2(graph.nodes[n].x, graph.nodes[n].z)
	s.arms = StreetJunction.arms_of(graph, n, edges)
	s.arms.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool: return a["dir"].angle() < b["dir"].angle()
	)
	var dirs: Array[Vector2] = []
	for arm: Dictionary in s.arms:
		dirs.append(arm["dir"])
	s.type = StreetRules.node_type(dirs, cul)
	s.cuts.resize(s.arms.size())
	s.cuts.fill(0.0)
	s.cuts_sw.resize(s.arms.size())
	s.cuts_sw.fill(0.0)
	if s.arms.size() == 1 and cul:
		s._cul_disc()
	elif s.arms.size() >= 2:
		s._junction()
	for k: int in s.arms.size():
		s.cut_of[s.arms[k]["i"]] = s.road_cuts[k] if k < s.road_cuts.size() else s.cuts[k]
		s.cut_sw_of[s.arms[k]["i"]] = maxf(s.cuts[k], s.cuts_sw[k])
	return s


## Gap tables and outlines for roadway, curb and sidewalk.
func _junction() -> void:
	var n := arms.size()
	var w_a: Array[float] = []
	var w_c: Array[float] = []
	var w_b: Array[float] = []
	for arm: Dictionary in arms:
		w_a.append(arm["half"])
		w_c.append(float(arm["half"]) + StreetRules.curb_width(arm["cls"]))
		w_b.append(arm["band"])
	var none: Array[float] = []
	_set_cuts([_gaps(w_a, none, 0), _gaps(w_c, none, 1)])
	_set_sw_cuts(_gaps(w_b, none, 2))
	if graph_ref != null:
		_room_for_walks(StreetNodeSwept.needs(self))
		_unify_cuts()
	asphalt = _outline(
		w_a, StreetNodeSwept.gaps(self, w_a) if graph_ref != null else _gaps(w_a, cuts, 0), cuts
	)
	curb = _outline(
		w_c, StreetNodeSwept.gaps(self, w_c) if graph_ref != null else _gaps(w_c, cuts, 1), cuts
	)
	band = _outline(
		w_b,
		StreetNodeSwept.gaps(self, w_b) if graph_ref != null else _gaps(w_b, cuts_sw, 2),
		cuts_sw
	)
	_measure_angles()


## Gaps of all arm pairs. [mode]: 0 roadway (radius r), 1 curb (r minus
## curb width), 2 sidewalk (r minus sidewalk width). [cap]: available
## cutback lengths per arm (empty = unlimited, first round).
func _gaps(widths: Array[float], cap: Array[float], mode: int) -> Array:
	var n := arms.size()
	var out: Array = []
	for k: int in n:
		var m := (k + 1) % n
		var r := StreetRules.corner_radius(arms[k]["cls"], arms[m]["cls"])
		match mode:
			1:
				r = r - minf(widths[k] - arms[k]["half"], widths[m] - arms[m]["half"])
			2:
				r = r - minf(widths[k] - arms[k]["half"], widths[m] - arms[m]["half"])
		r = maxf(StreetRules.MIN_CORNER_RADIUS, r)
		var cap_i := INF if cap.is_empty() else cap[k]
		var cap_j := INF if cap.is_empty() else cap[m]
		var d_k: Vector2 = arms[k]["dir"]
		var d_m: Vector2 = arms[m]["dir"]
		out.append(StreetGap.compute(d_k, d_m, widths[k], widths[m], r, cap_i, cap_j))
	return out


## Cutback per arm: largest requirement of the roadway/curb gaps and all
## roadway strip overlaps, at most the edge length.
func _set_cuts(gap_sets: Array) -> void:
	var n := arms.size()
	for gaps: Array in gap_sets:
		for k: int in n:
			cuts[k] = maxf(cuts[k], gaps[k]["need_i"])
			var m := (k + 1) % n
			cuts[m] = maxf(cuts[m], gaps[k]["need_j"])
	for k: int in n:
		for m: int in n:
			if m != k:
				var o := StreetJunction.overlap_pull(
					arms[k]["dir"], arms[k]["half"], arms[m]["dir"], arms[m]["half"]
				)
				cuts[k] = maxf(cuts[k], o)
	for k: int in n:
		cuts[k] = minf(cuts[k], arms[k]["len"])


## Sidewalk cutback: requirement of the sidewalk gaps and the band overlap with the
## neighbor arms, never smaller than the roadway cutback.
func _set_sw_cuts(gaps: Array) -> void:
	var n := arms.size()
	for k: int in n:
		cuts_sw[k] = cuts[k]
	for k: int in n:
		var m := (k + 1) % n
		cuts_sw[k] = maxf(cuts_sw[k], gaps[k]["need_i"])
		cuts_sw[m] = maxf(cuts_sw[m], gaps[k]["need_j"])
		for q: int in [m, (k + n - 1) % n]:
			var o := StreetJunction.overlap_pull(
				arms[k]["dir"], arms[k]["band"], arms[q]["dir"], arms[q]["band"]
			)
			cuts_sw[k] = maxf(cuts_sw[k], o)
	for k: int in n:
		cuts_sw[k] = minf(cuts_sw[k], arms[k]["len"])


## Counterclockwise outline: the two end points per arm, then the
## gap points to the next arm.
func _outline(widths: Array[float], gaps: Array, cut: Array[float]) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k: int in arms.size():
		var d: Vector2 = arms[k]["dir"]
		var at: Vector2 = arms[k].get("at", center + d * cut[k])
		var l: Vector2 = arms[k].get("lat", Vector2(-d.y, d.x))
		pts.append(at - l * widths[k])
		pts.append(at + l * widths[k])
		var m := (k + 1) % arms.size()
		var next := _corner(m, widths[m], cut[m])
		for p: Vector2 in gaps[k]["mid"]:
			var q := center + p
			var apart := (
				q.distance_to(pts[pts.size() - 1]) > MIN_GAP and q.distance_to(next) > MIN_GAP
			)
			if apart and _inside_mouths(q, k) and _inside_mouths(q, m):
				pts.append(q)
	return _dedupe(pts)


## Right end point of arm [k] at cutback [c] (the first outline point of the arm).
func _corner(k: int, w: float, c: float) -> Vector2:
	var d: Vector2 = arms[k]["dir"]
	var at: Vector2 = arms[k].get("at", center + d * c)
	var l: Vector2 = arms[k].get("lat", Vector2(-d.y, d.x))
	return at - l * w


## Is [p] on the node's side of arm [k]'s mouth line (true without a mouth frame)?
func _inside_mouths(p: Vector2, k: int) -> bool:
	if not arms[k].has("at"):
		return true
	var lat: Vector2 = arms[k]["lat"]
	return (p - arms[k]["at"]).dot(Vector2(lat.y, -lat.x)) < -0.01


## One mouth per arm (roadway and sidewalk end together at the sidewalk cutback, key
## "pull_sw" of [StreetJunction]) and the arm's true cross-section
## there: "at" (center point) and "lat" (left of the direction away from the node).
func _unify_cuts() -> void:
	road_cuts = cuts.duplicate()
	for k: int in arms.size():
		cuts[k] = maxf(cuts[k], cuts_sw[k])
		cuts_sw[k] = cuts[k]
		var e := graph_ref.edges[arms[k]["i"]]
		var len: float = arms[k]["len"]
		var res := StreetMesher.point_at(e.points, cuts[k] if e.a == node else len - cuts[k])
		var p: Vector3 = res[0]
		var t: Vector2 = res[1] if e.a == node else -res[1]
		arms[k]["at"] = Vector2(p.x, p.z)
		arms[k]["lat"] = Vector2(-t.y, t.x)


## Mouths far enough out for the swept curb curves ([method StreetNodeSwept.needs]); never more than 45 %
## of the arm, so the junctions at both ends keep a ribbon between them.
func _room_for_walks(gaps: Array) -> void:
	var n := arms.size()
	for k: int in n:
		var m := (k + 1) % n
		cuts_sw[k] = maxf(cuts_sw[k], minf(gaps[k]["need_i"], float(arms[k]["len"]) * 0.45))
		cuts_sw[m] = maxf(cuts_sw[m], minf(gaps[k]["need_j"], float(arms[m]["len"]) * 0.45))


## Sidewalk width (incl. curb) of arm [k].
func w_walk(k: int) -> float:
	return float(arms[k]["band"]) - float(arms[k]["half"])


func _measure_angles() -> void:
	for i: int in arms.size():
		for j: int in range(i + 1, arms.size()):
			var a := rad_to_deg(absf(arms[i]["dir"].angle_to(arms[j]["dir"])))
			min_angle_deg = minf(min_angle_deg, a)


## Turnaround: discs (roadway, curb, sidewalk) minus everything beyond the
## arm's cutback line, so the ribbons join seamlessly.
func _cul_disc() -> void:
	var arm: Dictionary = arms[0]
	var half: float = arm["half"]
	var sw: float = float(arm["band"]) - half
	var r := StreetRules.CUL_RADIUS
	cuts[0] = minf(sqrt(maxf(r * r - half * half, 0.0)), float(arm["len"]))
	var bulb := sqrt(pow(r + CUL_FILLET, 2.0) - pow(half + CUL_FILLET, 2.0))
	var fillet := graph_ref != null and bulb < float(arm["len"])
	cuts_sw[0] = bulb if fillet else cuts[0]
	if graph_ref != null:
		_unify_cuts()
	asphalt = StreetNodeCul.disc(self, r, half, fillet) if arms[0].has("at") else _disc_cut(r, half)
	var cw := StreetRules.curb_width(arm["cls"])
	curb = _disc_cut(r + cw, half + cw)
	band = _disc_cut(r + sw, half + sw)


func _disc_cut(radius: float, width: float) -> PackedVector2Array:
	var disc := PackedVector2Array()
	for i: int in StreetRules.CUL_SEGMENTS:
		var t := TAU * float(i) / StreetRules.CUL_SEGMENTS
		disc.append(center + Vector2(cos(t), sin(t)) * radius)
	var d: Vector2 = arms[0]["dir"]
	var cut := StreetJunction.rect(center, d, cuts[0], cuts[0] + radius * 2.0, width)
	if arms[0].has("at"):
		var lat: Vector2 = arms[0]["lat"]
		cut = StreetJunction.rect(arms[0]["at"], Vector2(lat.y, -lat.x), 0.0, radius * 2.0, width)
	var parts: Array[PackedVector2Array] = Geometry2D.clip_polygons(disc, cut)
	return parts[0] if parts.size() > 0 else disc


static func _dedupe(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		if out.is_empty() or out[out.size() - 1].distance_to(p) > 1e-3:
			out.append(p)
	if out.size() > 1 and out[0].distance_to(out[out.size() - 1]) <= 1e-3:
		out.remove_at(out.size() - 1)
	return out
