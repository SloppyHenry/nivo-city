class_name GraphGeometry
extends RefCounted
## Reine 2D-Geometrie für den Straßengraphen (S1.3): Kreuzungen und
## Berührungen von Polylinien in der xz-Ebene. Keine Nodes, keine Settings.

## Toleranz für „cross or touch" in Metern.
const TOUCH_TOL: float = 0.5
## Ebenen (E3 S2.9): Polylinien, die sich in xz schneiden, aber an der Stelle
## mehr als diesen Höhenunterschied (m) haben, kreuzen sich nicht (Brücke).
const LEVEL_GAP: float = 2.5
## Um den Anschlusspunkt zweier Straßen (Ende der einen auf der anderen) gelten
## Berührungen nicht als Kreuzung: eine tangential abgehende Kurve streift die
## Straße dort nur (m).
const ANCHOR_ZONE: float = 12.0
## Mindestabstand aufeinanderfolgender Kantenpunkte in m.
const END_TOL: float = 0.25


## Ein Split-Ereignis: Polylinie [poly], Segment [seg], Position [t] darauf.
class Split:
	extends RefCounted
	## Index der Polylinie in der Eingabeliste.
	var poly: int = 0
	## Segment-Index innerhalb der Polylinie.
	var seg: int = 0
	## Parameter 0..1 auf dem Segment.
	var t: float = 0.0
	## 2D-Position des Splits.
	var point: Vector2 = Vector2.ZERO


## Teilt Polylinien an allen Kreuzungen und Berührungen (Toleranz 0,5 m) auf
## gleicher Ebene (Höhenunterschied <= [constant LEVEL_GAP]).
## [polys] = Array von Dictionaries {"cls": int, "points": Array[Vector3]}.
## Rückgabe: neue Array derselben Dictionaries, an den Splits geteilt.
static func split_polylines(polys: Array) -> Array:
	var splits := {}
	_add_endpoints(polys, splits)
	_add_knicks(polys, splits)
	_add_crossings(polys, splits)
	_add_touches(polys, splits)
	return _apply_splits(polys, splits)


## Jeder Polylinien-Endpunkt ist ein Knoten (Split am Segmentrand).
static func _add_endpoints(polys: Array, splits: Dictionary) -> void:
	for i: int in polys.size():
		var pts: Array = polys[i]["points"]
		var n: int = pts.size() - 1
		_add_split(splits, i, 0, 0.0, _v2(pts[0]))
		_add_split(splits, i, n - 1, 1.0, _v2(pts[n]))


## Knicke (Richtungswechsel ab [constant StreetRules.KNICK_MIN_DEG]) werden
## Knoten: dort entsteht eine Ecke statt einer gerundeten Kurve.
static func _add_knicks(polys: Array, splits: Dictionary) -> void:
	for i: int in polys.size():
		var pts: Array = polys[i]["points"]
		for j: int in range(1, pts.size() - 1):
			if StreetNormalizer.is_knick(pts[j - 1], pts[j], pts[j + 1]):
				_add_split(splits, i, j, 0.0, _v2(pts[j]))


## Alle Segmentpaare verschiedener Polylinien: Kreuzung -> Split auf beiden.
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


## Punkte, die innerhalb der Toleranz auf einem fremden Segment liegen.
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


## Umrissrechtecke (xz) der Polylinien, 1 m groß gezogen: nur wo sie sich
## schneiden, kann es Kreuzungen oder Berührungen geben.
static func _boxes(polys: Array) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for poly: Dictionary in polys:
		var pts: Array = poly["points"]
		var r := Rect2(_v2(pts[0]), Vector2.ZERO)
		for p: Vector3 in pts:
			r = r.expand(_v2(p))
		out.append(r.grow(1.0))
	return out


## Liegt [p] nahe (aber nicht auf) einem Anschlusspunkt der beiden Linien,
## also einem Ende der einen, das auf der anderen liegt?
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


## Wendet die Splits an: Jede Polylinie wird an ihren Split-Punkten in Kanten
## geteilt (jeweils zwischen zwei aufeinanderfolgenden Marken inkl. Enden).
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


## Punkte einer Kante von Marke [m0] bis [m1] (je [seg, t, punkt]).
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


## y an der Stelle (seg, t) der Polylinie (linear zwischen den Endpunkten).
static func _y_at(pts: Array, seg: int, t: float) -> float:
	if seg + 1 >= pts.size():
		return pts[pts.size() - 1].y
	return lerpf(pts[seg].y, pts[seg + 1].y, t)


## Ein Split, Duplikate (gleiches poly/seg/t innerhalb 1 cm) werden ignoriert.
static func _add_split(splits: Dictionary, poly: int, seg: int, t: float, point: Vector2) -> void:
	if not splits.has(poly):
		splits[poly] = []
	for s: Split in splits[poly]:
		if s.seg == seg and absf(s.t - t) < 0.01:
			return
	var s := Split.new()
	s.poly = poly
	s.seg = seg
	s.t = clampf(t, 0.0, 1.0)
	s.point = point
	splits[poly].append(s)


## Schnitt zweier 2D-Segmente: [t, u] bei Kreuzung/Berührung, sonst null.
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


## Nächster Punkt auf Segment [c, d] zu [p]: [punkt, t].
static func _closest_on_segment(p: Vector2, c: Vector2, d: Vector2) -> Array:
	var seg := d - c
	var len2 := seg.length_squared()
	if len2 < 1e-12:
		return [c, 0.0]
	var t := clampf((p - c).dot(seg) / len2, 0.0, 1.0)
	return [c + seg * t, t]


## Entfernt Doppelpunkte und Zwischenpunkte, die dichter als [END_TOL] am
## Endpunkt liegen (sonst entstehen Nullsegmente mit beliebiger Richtung).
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
