class_name StreetClip
extends RefCounted
## Cuts ribbon triangles off at the junction areas: where junctions lie close
## together or arms meet at very sharp angles, a ribbon would otherwise reach into
## the area of another node. Triangles without real overlap stay
## unchanged; y comes from the triangle's plane. Cutters are
## polygons (xz), e.g. the areas of the junction clusters. Levels:
## optionally every cutter carries a height ([code]ys[/code]); it
## only cuts triangles whose mean height deviates from it by at most
## [constant GraphGeometry.LEVEL_GAP] (bridge over a street).
## If the Rust extension is loaded, [method clip_surface] and
## [method layered] compute there (see [StreetClipRust]); bit-identical result.

## Cell size of the spatial hash in m.
const CELL := 8.0
## Minimum penetration depth (m) from which two triangles count as overlapping.
const EPS := 0.01
## Shrink (m) for pieces that don't triangulate ([method _emit_shrunk]).
const SHRINK := 0.002
## Share of its area an upright triangle shows from above at most (rounding).
const UPRIGHT := 0.01


## New surface: [surf] minus all triangles (PackedVector2Array(3)) from [tris].
static func clip_surface(
	surf: StreetMesher.Surface, tris: Array, ys: PackedFloat32Array = PackedFloat32Array()
) -> StreetMesher.Surface:
	if StreetClipRust.active():
		return StreetClipRust.clip_surface(surf, tris, ys)
	return _clip(surf, tris, _hash(tris), ys)


## Merges [surfs]; every triangle is cut at the cutters [tris] and all
## previously inserted triangles (no overlap, not even
## on the inside of tight curves).
static func layered(
	surfs: Array, tris: Array, ys: PackedFloat32Array = PackedFloat32Array()
) -> StreetMesher.Surface:
	if StreetClipRust.active():
		return StreetClipRust.layered(surfs, tris, ys)
	var cutters := tris.duplicate()
	var heights := ys.duplicate()
	if heights.size() != cutters.size():
		heights.resize(cutters.size())
		heights.fill(NAN)
	var cells := _hash(cutters)
	var out := StreetMesher.Surface.new()
	for surf: StreetMesher.Surface in surfs:
		for t in range(0, surf.indices.size(), 3):
			var piece := StreetMesher.Surface.new()
			_clip_tri(
				piece,
				surf.verts[surf.indices[t]],
				surf.verts[surf.indices[t + 1]],
				surf.verts[surf.indices[t + 2]],
				cutters,
				cells,
				heights
			)
			var piece_ys := surface_heights(piece)
			var tris_out := surface_tris(piece)
			for qi: int in tris_out.size():
				var q: PackedVector2Array = tris_out[qi]
				if is_upright(
					piece.verts[3 * qi], piece.verts[3 * qi + 1], piece.verts[3 * qi + 2]
				):
					continue  # covers nothing
				cutters.append(q)
				heights.append(piece_ys[qi])
				for key: Vector2i in _keys(q):
					if not cells.has(key):
						cells[key] = []
					cells[key].append(cutters.size() - 1)
			_append(out, piece)
	return out


static func _append(out: StreetMesher.Surface, extra: StreetMesher.Surface) -> void:
	var base := out.verts.size()
	out.verts.append_array(extra.verts)
	out.uvs.append_array(extra.uvs)
	for idx: int in extra.indices:
		out.indices.append(idx + base)
	out.tris += extra.tris


static func _clip(
	surf: StreetMesher.Surface, tris: Array, cells: Dictionary, ys: PackedFloat32Array
) -> StreetMesher.Surface:
	var out := StreetMesher.Surface.new()
	for t in range(0, surf.indices.size(), 3):
		_clip_tri(
			out,
			surf.verts[surf.indices[t]],
			surf.verts[surf.indices[t + 1]],
			surf.verts[surf.indices[t + 2]],
			tris,
			cells,
			ys
		)
	return out


static func _clip_tri(
	out: StreetMesher.Surface,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	tris: Array,
	cells: Dictionary,
	ys: PackedFloat32Array
) -> void:
	var tri_y := (a.y + b.y + c.y) / 3.0
	var tri := PackedVector2Array([_xz(a), _xz(b), _xz(c)])
	var upright := is_upright(a, b, c)
	if not upright and absf((tri[1] - tri[0]).cross(tri[2] - tri[0])) < 4e-4:
		return
	var cutters: Array = []
	for k: int in _candidates(tri, cells):
		if k < ys.size() and absf(ys[k] - tri_y) > GraphGeometry.LEVEL_GAP:
			continue
		if _overlap(tri, tris[k]):
			cutters.append(tris[k])
	if cutters.is_empty():
		out.add_tri(a, b, c)
		return
	if upright:
		_clip_upright(out, a, b, c, cutters)
		return
	var parts: Array = [tri]
	for cutter: PackedVector2Array in cutters:
		var next: Array = []
		for part: PackedVector2Array in parts:
			next.append_array(Geometry2D.clip_polygons(part, cutter))
		parts = next
	emit_parts(out, parts, a, b, c)


## The front of a curb has no area seen from above: it is cut in space.
static func _clip_upright(
	out: StreetMesher.Surface, a: Vector3, b: Vector3, c: Vector3, cutters: Array
) -> void:
	if not ClassDB.class_exists(SurfaceCells.NATIVE):
		return
	var flat := PackedVector2Array()
	for t: PackedVector2Array in cutters:
		flat.append_array(t)
	var left: PackedVector3Array = ClassDB.class_call_static(
		SurfaceCells.NATIVE, &"left_of", PackedVector3Array([a, b, c]), flat
	)
	for i: int in range(0, left.size(), 3):
		out.add_tri(left[i], left[i + 1], left[i + 2])


## Triangles (xz) of a surface as a cutter.
static func surface_tris(surf: StreetMesher.Surface) -> Array:
	var out: Array = []
	for t in range(0, surf.indices.size(), 3):
		out.append(
			PackedVector2Array(
				[
					_xz(surf.verts[surf.indices[t]]),
					_xz(surf.verts[surf.indices[t + 1]]),
					_xz(surf.verts[surf.indices[t + 2]])
				]
			)
		)
	return out


## Mean height per triangle of a surface (same order as [method surface_tris]).
static func surface_heights(surf: StreetMesher.Surface) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for t in range(0, surf.indices.size(), 3):
		var y := 0.0
		for k: int in 3:
			y += surf.verts[surf.indices[t + k]].y
		out.append(y / 3.0)
	return out


## Triangulates the leftover pieces [parts] (polygons xz, counterclockwise)
## and lifts them onto the plane of triangle a-b-c; tiny triangles are dropped.
static func emit_parts(
	out: StreetMesher.Surface, parts: Array, a: Vector3, b: Vector3, c: Vector3
) -> void:
	for poly: PackedVector2Array in parts:
		if poly.size() < 3 or Geometry2D.is_polygon_clockwise(poly):
			continue
		var idx := Geometry2D.triangulate_polygon(poly)
		if idx.is_empty():
			_emit_shrunk(out, poly, a, b, c)
			continue
		for t: int in range(0, idx.size(), 3):
			if (
				absf((poly[idx[t + 1]] - poly[idx[t]]).cross(poly[idx[t + 2]] - poly[idx[t]]))
				< 4e-4
			):
				continue
			out.add_tri(
				_lift(poly[idx[t]], a, b, c),
				_lift(poly[idx[t + 1]], a, b, c),
				_lift(poly[idx[t + 2]], a, b, c)
			)


## Fallback for a piece the triangulation rejects (self-touching outline
## after clipping against slivers): shrink by [constant SHRINK] so touching
## vertices separate, then emit the parts. Prevents whole ribbon pieces from
## vanishing.
static func _emit_shrunk(
	out: StreetMesher.Surface, poly: PackedVector2Array, a: Vector3, b: Vector3, c: Vector3
) -> void:
	var parts: Array = []
	for q: PackedVector2Array in Geometry2D.offset_polygon(poly, -SHRINK, Geometry2D.JOIN_MITER):
		if q.size() >= 3 and not Geometry2D.is_polygon_clockwise(q):
			if not Geometry2D.triangulate_polygon(q).is_empty():
				parts.append(q)
	emit_parts(out, parts, a, b, c)


## Lift point [p] onto the plane of triangle a-b-c (barycentric).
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


## Real overlap of two triangles (separating axis test, touching doesn't count).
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
	var lo := tri[0]
	var hi := tri[0]
	for v: Vector2 in tri:
		lo = lo.min(v)
		hi = hi.max(v)
	var keys: Array[Vector2i] = []
	for cx in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
		for cy in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
			keys.append(Vector2i(cx, cy))
	return keys


static func _xz(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


## True for a triangle without area seen from above, like the front of a curb.
static func is_upright(a: Vector3, b: Vector3, c: Vector3) -> bool:
	return absf(_xz(b - a).cross(_xz(c - a))) < UPRIGHT * (b - a).cross(c - a).length()
