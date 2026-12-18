class_name RoadSubPlan
extends RefCounted
## Partial plan for a window: polylines trimmed to the runs inside the window
## (Liang-Barsky, y interpolated). Squares, areas, gates and turning circles
## near the window come along; the network is built in it as in the whole plan.

## Rings of touching roads added around the window's roads (swept meshing).
const RINGS := 2


## Partial plan of [plan] for [rect] (xz); [rim] extends the window.
static func make(plan: StreetPlanData, rect: Rect2, rim: float) -> StreetPlanData:
	var r := rect.grow(rim)
	var sub := StreetPlanData.new()
	sub.half_extent = plan.half_extent
	sub.max_grade = plan.max_grade
	sub.plazas = plan.plazas.filter(
		func(p: StreetPlanData.Plaza) -> bool:
			var reach := maxf(p.radius, maxf(p.rx, p.ry)) + 20.0
			return r.grow(reach).has_point(Vector2(p.center.x, p.center.z))
	)
	sub.areas = plan.areas
	sub.gates = plan.gates
	sub.cul_de_sacs = plan.cul_de_sacs
	sub.canal_rect = plan.canal_rect
	sub.roads = (
		_whole_of(plan.roads, r, sub.plazas) if StreetSweep.active() else _runs_of(plan.roads, r)
	)
	sub.tracks = _runs_of(plan.tracks, r)
	sub.bridges = _runs_of(plan.bridges, r)
	sub.kind_index = plan.kind_index
	return sub


## Whole polylines touching [r] or within reach of a square in [plazas] (its paving is
## cut by the bands and junctions around it), plus [constant RINGS] rings of roads
## meeting them: junction shapes depend on the arm lengths, so every arm near the window
## must be split exactly as in the whole plan (swept meshing).
static func _whole_of(
	polys: Array[StreetPlanData.Poly], r: Rect2, plazas: Array[StreetPlanData.Plaza]
) -> Array[StreetPlanData.Poly]:
	var areas: Array[Rect2] = [r]
	for pz: StreetPlanData.Plaza in plazas:
		var reach := StreetPlazas.reach_of(pz) + StreetPlazaRim.CLUSTER_REACH
		areas.append(Rect2(pz.center.x, pz.center.z, 0.0, 0.0).grow(reach))
	var chosen: Array[bool] = []
	for p: StreetPlanData.Poly in polys:
		var box := _bbox(p)
		chosen.append(areas.any(func(a: Rect2) -> bool: return box.intersects(a, true)))
	RoadSubRing.grow(polys, chosen, RINGS)
	var out: Array[StreetPlanData.Poly] = []
	for i: int in polys.size():
		if chosen[i]:
			out.append(polys[i])
	return out


static func _runs_of(polys: Array[StreetPlanData.Poly], r: Rect2) -> Array[StreetPlanData.Poly]:
	var out: Array[StreetPlanData.Poly] = []
	for p: StreetPlanData.Poly in polys:
		if _bbox(p).intersects(r, true):
			out.append_array(_runs(p, r))
	return out


static func _bbox(p: StreetPlanData.Poly) -> Rect2:
	var lo := Vector2(p.points[0].x, p.points[0].z)
	var hi := lo
	for v: Vector3 in p.points:
		lo = lo.min(Vector2(v.x, v.z))
		hi = hi.max(Vector2(v.x, v.z))
	return Rect2(lo, hi - lo)


static func _runs(p: StreetPlanData.Poly, r: Rect2) -> Array[StreetPlanData.Poly]:
	var out: Array[StreetPlanData.Poly] = []
	var cur: StreetPlanData.Poly = null
	for i: int in p.points.size() - 1:
		var seg := _clip_seg(p.points[i], p.points[i + 1], r)
		if seg.is_empty():
			cur = null
			continue
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		if cur == null or cur.points[cur.points.size() - 1].distance_to(a) > 0.01:
			cur = StreetPlanData.Poly.new()
			cur.cls = p.cls
			cur.name = p.name
			cur.points.append(a)
			out.append(cur)
		cur.points.append(b)
	return out


static func _clip_seg(a: Vector3, b: Vector3, r: Rect2) -> Array:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	var lo := [r.position.x, r.position.y]
	var hi := [r.end.x, r.end.y]
	var pa := [a.x, a.z]
	var pd := [d.x, d.z]
	for k: int in 2:
		if absf(pd[k]) < 1e-9:
			if pa[k] < lo[k] or pa[k] > hi[k]:
				return []
			continue
		var ta: float = (lo[k] - pa[k]) / pd[k]
		var tb: float = (hi[k] - pa[k]) / pd[k]
		t0 = maxf(t0, minf(ta, tb))
		t1 = minf(t1, maxf(ta, tb))
	if t0 >= t1:
		return []
	return [a + d * t0, a + d * t1]
