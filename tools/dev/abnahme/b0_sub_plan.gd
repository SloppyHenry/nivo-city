class_name B0SubPlan
extends RefCounted
## B0-Spike: Teil-Plan für eine Kachel (Polylinien berühren oder geclippt).


## Teil-Plan: nur Polylinien, die den Rand-Rechteck berühren; geclippt: auf die Läufe im Rechteck gekürzt.
static func sub_plan(
	plan: StreetPlanData, rect: Rect2, clip: bool, margin: float = 40.0
) -> StreetPlanData:
	var r := rect.grow(margin)
	var sub := StreetPlanData.new()
	sub.half_extent = plan.half_extent
	sub.max_grade = plan.max_grade
	sub.plazas = plan.plazas.filter(
		func(p: StreetPlanData.Plaza) -> bool: return r.has_point(Vector2(p.center.x, p.center.z))
	)
	sub.areas = plan.areas
	sub.gates = plan.gates
	sub.cul_de_sacs = plan.cul_de_sacs
	sub.canal_rect = plan.canal_rect
	sub.roads = _filter(plan.roads, r, clip)
	sub.tracks = _filter(plan.tracks, r, clip)
	sub.bridges = _filter(plan.bridges, r, clip)
	return sub


static func _filter(
	polys: Array[StreetPlanData.Poly], r: Rect2, clip: bool
) -> Array[StreetPlanData.Poly]:
	var out: Array[StreetPlanData.Poly] = []
	for p: StreetPlanData.Poly in polys:
		if clip:
			out.append_array(_runs(p, r))
		elif _touches(p, r):
			out.append(p)
	return out


static func _touches(p: StreetPlanData.Poly, r: Rect2) -> bool:
	for i: int in p.points.size() - 1:
		if _seg_hits(p.points[i], p.points[i + 1], r):
			return true
	return false


static func _seg_hits(a: Vector3, b: Vector3, r: Rect2) -> bool:
	var box := Rect2(
		Vector2(minf(a.x, b.x), minf(a.z, b.z)), Vector2(absf(a.x - b.x), absf(a.z - b.z))
	)
	return r.intersects(box, true)


## Läufe der Polylinie im Rechteck, an den Rechteckrändern genau abgeschnitten (Liang-Barsky, y interpoliert).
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
