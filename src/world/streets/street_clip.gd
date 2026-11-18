class_name StreetClip
extends RefCounted
## Schneidet Gehweg- und Kantstein-Dreiecke an fremdem Asphalt ab (S2.x):
## Wo Kreuzungen dicht beieinander liegen oder Arme sehr spitz zulaufen, reicht
## der Gehweg einer Kante sonst über die Fahrbahn einer anderen. Dreiecke ohne
## echte Überlappung bleiben unverändert; y kommt aus der Ebene des Dreiecks.

## Zellgröße des räumlichen Hashs in m.
const CELL := 8.0
## Mindest-Eindringtiefe (m), ab der zwei Dreiecke als überlappend gelten.
const EPS := 0.01


## Neue Fläche: [surf] minus alle Asphalt-Dreiecke aus [asphalt].
static func clip_surface(
	surf: StreetMesher.Surface, asphalt: StreetMesher.Surface
) -> StreetMesher.Surface:
	var tris := _tris_2d(asphalt)
	var cells := _hash(tris)
	var out := StreetMesher.Surface.new()
	for t in range(0, surf.indices.size(), 3):
		var a := surf.verts[surf.indices[t]]
		var b := surf.verts[surf.indices[t + 1]]
		var c := surf.verts[surf.indices[t + 2]]
		var tri := PackedVector2Array([_xz(a), _xz(b), _xz(c)])
		var cutters: Array = []
		for k: int in _candidates(tri, cells):
			if _overlap(tri, tris[k]):
				cutters.append(tris[k])
		if cutters.is_empty():
			out.add_tri(a, b, c)
			continue
		var parts: Array = [tri]
		for cutter: PackedVector2Array in cutters:
			var next: Array = []
			for part: PackedVector2Array in parts:
				next.append_array(Geometry2D.clip_polygons(part, cutter))
			parts = next
		_emit(out, parts, a, b, c)
	return out


static func _emit(
	out: StreetMesher.Surface, parts: Array, a: Vector3, b: Vector3, c: Vector3
) -> void:
	for poly: PackedVector2Array in parts:
		if poly.size() < 3 or Geometry2D.is_polygon_clockwise(poly):
			continue
		var idx := Geometry2D.triangulate_polygon(poly)
		for t: int in range(0, idx.size(), 3):
			if (
				absf((poly[idx[t + 1]] - poly[idx[t]]).cross(poly[idx[t + 2]] - poly[idx[t]]))
				< 1e-4
			):
				continue
			out.add_tri(
				_lift(poly[idx[t]], a, b, c),
				_lift(poly[idx[t + 1]], a, b, c),
				_lift(poly[idx[t + 2]], a, b, c)
			)


## Punkt [p] auf die Ebene des Dreiecks a-b-c heben (baryzentrisch).
static func _lift(p: Vector2, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var pa := _xz(a)
	var v0 := _xz(b) - pa
	var v1 := _xz(c) - pa
	var v2 := p - pa
	var den := v0.cross(v1)
	if absf(den) < 1e-12:
		return Vector3(p.x, a.y, p.y)
	var wb := v2.cross(v1) / den
	var wc := v0.cross(v2) / den
	return Vector3(p.x, a.y + (b.y - a.y) * wb + (c.y - a.y) * wc, p.y)


## Echte Überlappung (Trennachsen-Test mit Toleranz: Berührung zählt nicht).
static func _overlap(p: PackedVector2Array, q: PackedVector2Array) -> bool:
	for poly: PackedVector2Array in [p, q]:
		for k: int in 3:
			var e := poly[(k + 1) % 3] - poly[k]
			if e.length_squared() < 1e-12:
				continue
			var axis := e.orthogonal().normalized()
			var p_lo := INF
			var p_hi := -INF
			var q_lo := INF
			var q_hi := -INF
			for v: Vector2 in p:
				p_lo = minf(p_lo, v.dot(axis))
				p_hi = maxf(p_hi, v.dot(axis))
			for v: Vector2 in q:
				q_lo = minf(q_lo, v.dot(axis))
				q_hi = maxf(q_hi, v.dot(axis))
			if p_hi <= q_lo + EPS or q_hi <= p_lo + EPS:
				return false
	return true


static func _tris_2d(surf: StreetMesher.Surface) -> Array:
	var out: Array = []
	for t in range(0, surf.indices.size(), 3):
		(
			out
			. append(
				PackedVector2Array(
					[
						_xz(surf.verts[surf.indices[t]]),
						_xz(surf.verts[surf.indices[t + 1]]),
						_xz(surf.verts[surf.indices[t + 2]]),
					]
				)
			)
		)
	return out


static func _hash(tris: Array) -> Dictionary:
	var cells := {}
	for k: int in tris.size():
		for key: Vector2i in _keys(tris[k]):
			if not cells.has(key):
				cells[key] = []
			cells[key].append(k)
	return cells


static func _candidates(tri: PackedVector2Array, cells: Dictionary) -> Dictionary:
	var out := {}
	for key: Vector2i in _keys(tri):
		for k: int in cells.get(key, []):
			out[k] = true
	return out


static func _keys(tri: PackedVector2Array) -> Array[Vector2i]:
	var lo := tri[0].min(tri[1]).min(tri[2])
	var hi := tri[0].max(tri[1]).max(tri[2])
	var keys: Array[Vector2i] = []
	for cx in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
		for cy in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
			keys.append(Vector2i(cx, cy))
	return keys


static func _xz(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)
