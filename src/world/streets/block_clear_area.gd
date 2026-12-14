class_name BlockClearArea
extends RefCounted
## Buildable area of a block: the block polygon minus the real sidewalk
## (junction corners rounded like the sidewalk back edge, bands of curved
## streets cut out), plus rectangle clipping of the outer face. Pure data.

## Safety margin of the buildable area to the sidewalk (m).
const CLEAR_MARGIN := 0.3
## Arc segments per rounded corner.
const ARC_STEPS := 6


## [poly] (CCW, corner i between face edges i−1 and i) with the junction
## corners rounded like the sidewalk back edge and the bands of curved
## edges cut out. Empty if nothing usable is left.
static func of(graph: StreetGraph, poly: PackedVector2Array, edges: Array) -> PackedVector2Array:
	var n := poly.size()
	var out := PackedVector2Array()
	for i: int in n:
		var e_prev := graph.edges[edges[(i - 1 + n) % n]]
		var e_cur := graph.edges[edges[i]]
		var sw := minf(
			StreetGraph.band_half(e_prev.cls) - StreetGraph.road_half(e_prev.cls),
			StreetGraph.band_half(e_cur.cls) - StreetGraph.road_half(e_cur.cls)
		)
		var k := maxf(StreetRules.corner_radius(e_prev.cls, e_cur.cls) - sw, 0.0) + CLEAR_MARGIN
		out.append_array(_round_corner(poly, i, k))
	var parts: Array = [out]
	for ei: int in edges:
		var e := graph.edges[ei]
		if e.points.size() <= 2:
			continue
		var line := PackedVector2Array()
		for v: Vector3 in e.points:
			line.append(Vector2(v.x, v.z))
		var bands := Geometry2D.offset_polyline(
			line,
			StreetGraph.band_half(e.cls) + CLEAR_MARGIN,
			Geometry2D.JOIN_ROUND,
			Geometry2D.END_ROUND
		)
		var next: Array = []
		for part: PackedVector2Array in parts:
			var rest: Array = [part]
			for band: PackedVector2Array in bands:
				var cut: Array = []
				for r: PackedVector2Array in rest:
					cut.append_array(Geometry2D.clip_polygons(r, band))
				rest = cut
			next.append_array(rest)
		parts = next
	var best := PackedVector2Array()
	var best_area := 0.0
	for part: PackedVector2Array in parts:
		if Geometry2D.is_polygon_clockwise(part):
			continue
		var a := absf(BlockFinder._shoelace(part))
		if a > best_area:
			best_area = a
			best = part
	return best


## Corner [i] of the CCW polygon as an arc of radius [k] (convex corners),
## otherwise the corner itself.
static func _round_corner(poly: PackedVector2Array, i: int, k: float) -> PackedVector2Array:
	var n := poly.size()
	var c := poly[i]
	var to_p := poly[(i - 1 + n) % n] - c
	var to_n := poly[(i + 1) % n] - c
	var lp := to_p.length()
	var ln := to_n.length()
	if lp < 1e-4 or ln < 1e-4 or (-to_p).cross(to_n) <= 0.0:
		return PackedVector2Array([c])
	var u := to_p / lp
	var w := to_n / ln
	var half := u.angle_to(w) * 0.5
	if absf(half) < 1e-3:
		return PackedVector2Array([c])
	var t := minf(k / absf(tan(half)), 0.45 * minf(lp, ln))
	var a := c + u * t
	var b := c + w * t
	var r := t * absf(tan(half))
	var center := c + (u + w).normalized() * (r / absf(sin(half)))
	var a0 := (a - center).angle()
	var sweep := wrapf((b - center).angle() - a0, -PI, PI)
	var out := PackedVector2Array()
	for s: int in ARC_STEPS + 1:
		out.append(center + Vector2.from_angle(a0 + sweep * float(s) / ARC_STEPS) * r)
	return out


## Clips the polygon to [rect] via Sutherland-Hodgman.
static func clip_rect(poly: PackedVector2Array, rect: Rect2) -> PackedVector2Array:
	var out := poly
	out = _clip_halfplane(out, Vector2(1, 0), rect.position.x)
	out = _clip_halfplane(out, Vector2(-1, 0), -rect.end.x)
	out = _clip_halfplane(out, Vector2(0, 1), rect.position.y)
	out = _clip_halfplane(out, Vector2(0, -1), -rect.end.y)
	return out


## Clips to the half plane dot(p, n) >= [d].
static func _clip_halfplane(poly: PackedVector2Array, n: Vector2, d: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var m := poly.size()
	if m == 0:
		return out
	for i in m:
		var a := poly[i]
		var b := poly[(i + 1) % m]
		var da := a.dot(n) - d
		var db := b.dot(n) - d
		if da >= 0.0:
			out.append(a)
		if (da >= 0.0) != (db >= 0.0):
			out.append(a.lerp(b, da / (da - db)))
	return out
