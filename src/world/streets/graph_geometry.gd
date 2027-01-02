class_name GraphGeometry
extends RefCounted
## Pure 2D geometry for the street graph: crossings and
## touches of polylines in the xz plane. No nodes, no settings.

## Tolerance for "cross or touch" in meters.
const TOUCH_TOL: float = 0.5
## Levels: polylines that intersect in xz but have more than this height
## difference (m) at that spot don't cross (bridge).
const LEVEL_GAP: float = 2.5
## Around the joining point of two streets (end of one on the other),
## touches don't count as a crossing: a tangentially branching curve only grazes the
## street there (m).
const ANCHOR_ZONE: float = 12.0
## Mindestabstand aufeinanderfolgender Kantenpunkte in m.
const END_TOL: float = 0.25


## Ein Split-Ereignis: Polylinie [poly], Segment [seg], Position [t] darauf.
class Split:
	extends RefCounted
	## Index of the polyline in the input list.
	var poly: int = 0
	## Segment index within the polyline.
	var seg: int = 0
	## Parameter 0..1 on the segment.
	var t: float = 0.0
	## 2D position of the split.
	var point: Vector2 = Vector2.ZERO


## Splits polylines at all crossings and touches (tolerance 0.5 m) on
## the same level (height difference <= [constant LEVEL_GAP]).
## [polys] = array of dictionaries {"cls": int, "points": Array[Vector3]}.
## Returns: new array of the same dictionaries, split at the splits.
static func split_polylines(polys: Array) -> Array:
	var splits := {}
	_add_endpoints(polys, splits)
	_add_knicks(polys, splits)
	_add_crossings(polys, splits)
	_add_touches(polys, splits)
	return _apply_splits(polys, splits)


## Every polyline endpoint is a node (split at the segment edge).
static func _add_endpoints(polys: Array, splits: Dictionary) -> void:
	for i: int in polys.size():
		var pts: Array = polys[i]["points"]
		var n: int = pts.size() - 1
		_add_split(splits, i, 0, 0.0, _v2(pts[0]))
		_add_split(splits, i, n - 1, 1.0, _v2(pts[n]))


## Kinks (direction changes from [constant StreetRules.KNICK_MIN_DEG]) become
## nodes: a corner is created there instead of a rounded curve.
static func _add_knicks(polys: Array, splits: Dictionary) -> void:
	for i: int in polys.size():
		var pts: Array = polys[i]["points"]
		for j: int in range(1, pts.size() - 1):
			if StreetNormalizer.is_knick(pts[j - 1], pts[j], pts[j + 1]):
				_add_split(splits, i, j, 0.0, _v2(pts[j]))


## All segment pairs of different polylines: crossing -> split on both.
static func _add_crossings(polys: Array, splits: Dictionary) -> void:
	var boxes := _boxes(polys)
	for i: int in polys.size():
		var pts_i: Array = polys[i]["points"]
		for k: int in polys.size():
			if k <= i or not boxes[i].intersects(boxes[k]):
				continue
			var pts_k: Array = polys[k]["points"]
			for j: int in pts_i.size() - 1:
				var a := _v2(pts_i[j])
				var b := _v2(pts_i[j + 1])
				for l: int in pts_k.size() - 1:
					var c := _v2(pts_k[l])
					var d := _v2(pts_k[l + 1])
					var hit: Variant = _intersect(a, b, c, d)
					if hit == null:
						continue
					var t: float = hit[0]
					var u: float = hit[1]
					if absf(_y_at(pts_i, j, t) - _y_at(pts_k, l, u)) > LEVEL_GAP:
						continue
					if _near_anchor(pts_i, pts_k, a.lerp(b, t)):
						continue
					_add_split(splits, i, j, t, a.lerp(b, t))
					_add_split(splits, k, l, u, c.lerp(d, u))


## Points that lie within tolerance on another polyline's segment.
static func _add_touches(polys: Array, splits: Dictionary) -> void:
	var boxes := _boxes(polys)
	for i: int in polys.size():
		var pts_i: Array = polys[i]["points"]
		for k: int in polys.size():
			if k == i or not boxes[i].intersects(boxes[k]):
				continue
			var pts_k: Array = polys[k]["points"]
			for p: Vector3 in pts_i:
				var pv := _v2(p)
				if not boxes[k].has_point(pv):
					continue
				for l: int in pts_k.size() - 1:
					var c := _v2(pts_k[l])
					var d := _v2(pts_k[l + 1])
					var near := _closest_on_segment(pv, c, d)
					if (
						pv.distance_to(near[0]) < TOUCH_TOL
						and absf(p.y - _y_at(pts_k, l, near[1])) <= LEVEL_GAP
						and not _near_anchor(pts_i, pts_k, near[0])
					):
						_add_split(splits, k, l, near[1], near[0])


## Bounding rectangles (xz) of the polylines, grown by 1 m: only where they
## intersect can there be crossings or touches.
static func _boxes(polys: Array) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for poly: Dictionary in polys:
		var pts: Array = poly["points"]
		var r := Rect2(_v2(pts[0]), Vector2.ZERO)
		for p: Vector3 in pts:
			r = r.expand(_v2(p))
		out.append(r.grow(1.0))
	return out


## Is [p] near (but not on) a joining point of the two lines,
## i.e. an end of one that lies on the other?
static func _near_anchor(pts_i: Array, pts_k: Array, p: Vector2) -> bool:
	for pair: Array in [[pts_i, pts_k], [pts_k, pts_i]]:
		var own: Array = pair[0]
		var other: Array = pair[1]
		for end: Vector3 in [own[0], own[own.size() - 1]]:
			var e := _v2(end)
			var dist := p.distance_to(e)
			if dist < TOUCH_TOL or dist > ANCHOR_ZONE:
				continue
			if _on_poly(e, other):
				return true
	return false


static func _on_poly(p: Vector2, pts: Array) -> bool:
	for l: int in pts.size() - 1:
		var near := _closest_on_segment(p, _v2(pts[l]), _v2(pts[l + 1]))
		if p.distance_to(near[0]) < TOUCH_TOL:
			return true
	return false


## Applies the splits: every polyline is split into edges at its split points
## (each between two consecutive marks incl. ends).
static func _apply_splits(polys: Array, splits: Dictionary) -> Array:
	var out: Array = []
	for i: int in polys.size():
		var pts: Array = polys[i]["points"]
		var mine: Array = splits.get(i, []).duplicate()
		mine.sort_custom(
			func(a: Split, b: Split) -> bool: return a.seg < b.seg or (a.seg == b.seg and a.t < b.t)
		)
		var marks: Array = []
		for s: Split in mine:
			marks.append([s.seg, s.t, Vector3(s.point.x, _y_at(pts, s.seg, s.t), s.point.y)])
		marks.append([0, 0.0, pts[0]])
		marks.append([pts.size() - 2, 1.0, pts[pts.size() - 1]])
		marks.sort_custom(
			func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1])
		)
		for k: int in marks.size() - 1:
			var chunk := _chunk(pts, marks[k], marks[k + 1])
			if chunk.size() >= 2:
				out.append({"cls": polys[i]["cls"], "points": chunk})
	return out


## Points of an edge from mark [m0] to [m1] (each [seg, t, point]).
static func _chunk(pts: Array, m0: Array, m1: Array) -> Array[Vector3]:
	var out: Array[Vector3] = [m0[2]]
	var j: int = m0[0] + (1 if m0[1] >= 1.0 else 0)
	while j <= m1[0] and j + 1 < pts.size():
		if j == m1[0] and m1[1] < 1.0:
			break
		out.append(pts[j + 1])
		j += 1
	out.append(m1[2])
	return out


## y at the spot (seg, t) of the polyline (linear between the endpoints).
static func _y_at(pts: Array, seg: int, t: float) -> float:
	if seg + 1 >= pts.size():
		return pts[pts.size() - 1].y
	return lerpf(pts[seg].y, pts[seg + 1].y, t)


## One split; duplicates are ignored: same poly and segment, less than 1 % of the segment and
## less than [constant TOUCH_TOL] apart. The share alone swallowed 2.3 m on a 232 m stretch, and
## a street crossing that close to the end got no crossing.
static func _add_split(splits: Dictionary, poly: int, seg: int, t: float, point: Vector2) -> void:
	if not splits.has(poly):
		splits[poly] = []
	for s: Split in splits[poly]:
		if s.seg == seg and absf(s.t - t) < 0.01 and s.point.distance_to(point) < TOUCH_TOL:
			return
	var s := Split.new()
	s.poly = poly
	s.seg = seg
	s.t = clampf(t, 0.0, 1.0)
	s.point = point
	splits[poly].append(s)


## Intersection of two 2D segments: [t, u] on crossing/touch, otherwise null.
static func _intersect(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> Variant:
	var r := b - a
	var s := d - c
	var denom := r.x * s.y - r.y * s.x
	if absf(denom) < 1e-9:
		return null
	var t := ((c - a).x * s.y - (c - a).y * s.x) / denom
	var u := ((c - a).x * r.y - (c - a).y * r.x) / denom
	var eps := 1e-4
	if t >= -eps and t <= 1.0 + eps and u >= -eps and u <= 1.0 + eps:
		return [clampf(t, 0.0, 1.0), clampf(u, 0.0, 1.0)]
	return null


## Nearest point on segment [c, d] to [p]: [point, t].
static func _closest_on_segment(p: Vector2, c: Vector2, d: Vector2) -> Array:
	var seg := d - c
	var len2 := seg.length_squared()
	if len2 < 1e-12:
		return [c, 0.0]
	var t := clampf((p - c).dot(seg) / len2, 0.0, 1.0)
	return [c + seg * t, t]


## Removes duplicate points and intermediate points closer than [END_TOL] to the
## endpoint (otherwise zero segments with arbitrary direction appear).
static func clean_points(pts: Array[Vector3]) -> Array[Vector3]:
	if pts.size() <= 2:
		return pts
	var last := _v2(pts[pts.size() - 1])
	var out: Array[Vector3] = [pts[0]]
	for j: int in range(1, pts.size() - 1):
		var q := _v2(pts[j])
		if q.distance_to(_v2(out[out.size() - 1])) > END_TOL and q.distance_to(last) > END_TOL:
			out.append(pts[j])
	out.append(pts[pts.size() - 1])
	return out


static func _v2(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)
