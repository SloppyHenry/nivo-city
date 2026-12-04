class_name StreetNodeShape
extends RefCounted
## Kreuzungsmodell eines Knotens: aus den Armen entstehen drei konzentrische
## Umrisse — Fahrbahn ([member asphalt]), Kantstein-Außenkante ([member curb])
## und Gehweg-Außenkante ([member band]) —, jeweils mit Eckrundung
## ([StreetGap]). Jeder Arm endet bei [member cut_of] (ab Knotenmitte) auf
## einer Querlinie; dort beginnen die Ribbons der Kante. Reine Geometrie.

## Knoten-Index.
var node: int = -1
## Knotenmitte (xz).
var center: Vector2 = Vector2.ZERO
## Knotentyp ([enum StreetRules.NodeType]).
var type: int = StreetRules.NodeType.END
## Arme nach Winkel sortiert: {"i", "dir", "half", "band", "len", "cls"}.
var arms: Array = []
## Abzugslänge je Arm (Index wie [member arms]).
var cuts: Array[float] = []
## Abzugslänge je Kantenindex.
var cut_of: Dictionary = {}
## Abzug der Gehweg-Ribbons je Arm (>= [member cuts]) und je Kantenindex.
var cuts_sw: Array[float] = []
var cut_sw_of: Dictionary = {}
## Umrisse in Weltkoordinaten (xz).
var asphalt: PackedVector2Array = PackedVector2Array()
var curb: PackedVector2Array = PackedVector2Array()
var band: PackedVector2Array = PackedVector2Array()
## Kleinster Winkel zwischen zwei Armen in Grad (180 bei < 2 Armen).
var min_angle_deg: float = 180.0


## Baut die Form des Knotens [n]; [cul]: Wendehammer laut Plan. [edges]:
## inzidente Kanten aus [method StreetJunction.incidence] (leer = selbst suchen).
static func build(
	graph: StreetGraph, n: int, cul: bool, edges: PackedInt32Array = PackedInt32Array()
) -> StreetNodeShape:
	var s := StreetNodeShape.new()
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
		s.cut_of[s.arms[k]["i"]] = s.cuts[k]
		s.cut_sw_of[s.arms[k]["i"]] = maxf(s.cuts[k], s.cuts_sw[k])
	return s


## Gap-Tabellen und Umrisse für Fahrbahn, Kantstein und Gehweg.
func _junction() -> void:
	var n := arms.size()
	var w_a: Array[float] = []
	var w_c: Array[float] = []
	var w_b: Array[float] = []
	for arm: Dictionary in arms:
		w_a.append(arm["half"])
		w_c.append(float(arm["half"]) + StreetRules.CURB_WIDTH)
		w_b.append(arm["band"])
	var none: Array[float] = []
	_set_cuts([_gaps(w_a, none, 0), _gaps(w_c, none, 1)])
	_set_sw_cuts(_gaps(w_b, none, 2))
	asphalt = _outline(w_a, _gaps(w_a, cuts, 0), cuts)
	curb = _outline(w_c, _gaps(w_c, cuts, 1), cuts)
	band = _outline(w_b, _gaps(w_b, cuts_sw, 2), cuts_sw)
	_measure_angles()


## Lücken aller Armpaare. [mode]: 0 Fahrbahn (Radius r), 1 Kantstein (r minus
## Kantsteinbreite), 2 Gehweg (r minus Gehwegbreite). [cap]: verfügbare
## Abzugslängen je Arm (leer = unbegrenzt, erste Runde).
func _gaps(widths: Array[float], cap: Array[float], mode: int) -> Array:
	var n := arms.size()
	var out: Array = []
	for k: int in n:
		var m := (k + 1) % n
		var r := StreetRules.corner_radius(arms[k]["cls"], arms[m]["cls"])
		match mode:
			1:
				r = r - StreetRules.CURB_WIDTH
			2:
				r = r - minf(widths[k] - arms[k]["half"], widths[m] - arms[m]["half"])
		r = maxf(StreetRules.MIN_CORNER_RADIUS, r)
		var cap_i := INF if cap.is_empty() else cap[k]
		var cap_j := INF if cap.is_empty() else cap[m]
		var d_k: Vector2 = arms[k]["dir"]
		var d_m: Vector2 = arms[m]["dir"]
		out.append(StreetGap.compute(d_k, d_m, widths[k], widths[m], r, cap_i, cap_j))
	return out


## Abzug je Arm: größte Anforderung der Fahrbahn-/Kantstein-Lücken und aller
## Fahrbahnstreifen-Überlappungen, höchstens die Kantenlänge.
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


## Gehweg-Abzug: Anforderung der Gehweg-Lücken und der Bandüberlappung mit den
## Nachbararmen, nie kleiner als der Fahrbahn-Abzug.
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


## Umriss gegen den Uhrzeigersinn: je Arm die beiden Endpunkte, dann die
## Lückenpunkte zum nächsten Arm.
func _outline(widths: Array[float], gaps: Array, cut: Array[float]) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k: int in arms.size():
		var d: Vector2 = arms[k]["dir"]
		var l := Vector2(-d.y, d.x)
		pts.append(center + d * cut[k] - l * widths[k])
		pts.append(center + d * cut[k] + l * widths[k])
		for p: Vector2 in gaps[k]["mid"]:
			pts.append(center + p)
	return _dedupe(pts)


func _measure_angles() -> void:
	for i: int in arms.size():
		for j: int in range(i + 1, arms.size()):
			var a := rad_to_deg(absf(arms[i]["dir"].angle_to(arms[j]["dir"])))
			min_angle_deg = minf(min_angle_deg, a)


## Wendehammer: Scheiben (Fahrbahn, Kantstein, Gehweg) minus alles ab der
## Abzugslinie des Arms, damit die Ribbons nahtlos anschließen.
func _cul_disc() -> void:
	var arm: Dictionary = arms[0]
	var half: float = arm["half"]
	var sw: float = float(arm["band"]) - half
	var r := StreetRules.CUL_RADIUS
	cuts[0] = minf(sqrt(maxf(r * r - half * half, 0.0)), float(arm["len"]))
	cuts_sw[0] = cuts[0]
	asphalt = _disc_cut(r, half)
	curb = _disc_cut(r + StreetRules.CURB_WIDTH, half + StreetRules.CURB_WIDTH)
	band = _disc_cut(r + sw, half + sw)


func _disc_cut(radius: float, width: float) -> PackedVector2Array:
	var disc := PackedVector2Array()
	for i: int in StreetRules.CUL_SEGMENTS:
		var t := TAU * float(i) / StreetRules.CUL_SEGMENTS
		disc.append(center + Vector2(cos(t), sin(t)) * radius)
	var d: Vector2 = arms[0]["dir"]
	var cut := StreetJunction.rect(center, d, cuts[0], cuts[0] + radius * 2.0, width)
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
