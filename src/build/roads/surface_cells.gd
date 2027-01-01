class_name SurfaceCells
extends RefCounted
## Splits surfaces exactly into rectangles: triangles crossing a cell border
## are cut there (the height stays on the triangle plane). This way parts of
## a surface can be swapped without gaps or overlap at the border. Upright triangles
## (fronts of the curbs) have no area seen from above and are cut in space ([method _upright]).
## A surface with UVs of its own (paths, covers on the road) keeps them ([method _keep_uvs]).

const NATIVE := &"MeshCutNative"


## Rectangle as a polygon (xz).
static func rect_poly(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array(
		[
			r.position,
			Vector2(r.end.x, r.position.y),
			r.end,
			Vector2(r.position.x, r.end.y),
		]
	)


## Part of [surf] inside [rect] (edge included).
static func to_rect(surf: StreetMesher.Surface, rect: Rect2) -> StreetMesher.Surface:
	var out := StreetMesher.Surface.new()
	var poly := rect_poly(rect)
	var own := has_own_uvs(surf)
	for t in range(0, surf.indices.size(), 3):
		var first := out.verts.size()
		_add_clipped(
			out,
			surf.verts[surf.indices[t]],
			surf.verts[surf.indices[t + 1]],
			surf.verts[surf.indices[t + 2]],
			rect,
			poly
		)
		if own:
			_keep_uvs(out, first, surf, t)
	return out


## Part of [surf] outside [rect] (for swapping a window).
static func outside_rect(surf: StreetMesher.Surface, rect: Rect2) -> StreetMesher.Surface:
	var out := StreetMesher.Surface.new()
	var poly := rect_poly(rect)
	var own := has_own_uvs(surf)
	for t in range(0, surf.indices.size(), 3):
		var first := out.verts.size()
		var a := surf.verts[surf.indices[t]]
		var b := surf.verts[surf.indices[t + 1]]
		var c := surf.verts[surf.indices[t + 2]]
		var box := _box(a, b, c)
		if box.intersects(rect, true) and StreetClip.is_upright(a, b, c):
			_upright(out, a, b, c, rect, false)
		elif not box.intersects(rect, false):
			out.add_tri(a, b, c)
		elif not rect.encloses(box):
			var tri := PackedVector2Array([_xz(a), _xz(b), _xz(c)])
			StreetClip.emit_parts(out, Geometry2D.clip_polygons(tri, poly), a, b, c)
		if own:
			_keep_uvs(out, first, surf, t)
	return out


## [surf] without the areas of polygons [polys] (xz); [box] = bounds of the polygons.
static func minus_polygons(
	surf: StreetMesher.Surface, polys: Array, box: Rect2
) -> StreetMesher.Surface:
	var out := StreetMesher.Surface.new()
	var own := has_own_uvs(surf)
	for t in range(0, surf.indices.size(), 3):
		var first := out.verts.size()
		_add_minus(
			out,
			surf.verts[surf.indices[t]],
			surf.verts[surf.indices[t + 1]],
			surf.verts[surf.indices[t + 2]],
			polys,
			box
		)
		if own:
			_keep_uvs(out, first, surf, t)
	return out


static func _add_minus(
	out: StreetMesher.Surface, a: Vector3, b: Vector3, c: Vector3, polys: Array, box: Rect2
) -> void:
	if not _box(a, b, c).intersects(box, true):
		out.add_tri(a, b, c)
		return
	if StreetClip.is_upright(a, b, c):
		var middle := _xz((a + b + c) / 3.0)
		var hit := func(poly: PackedVector2Array) -> bool:
			return Geometry2D.is_point_in_polygon(middle, poly)
		if not polys.any(hit):
			out.add_tri(a, b, c)
		return
	var parts: Array = [PackedVector2Array([_xz(a), _xz(b), _xz(c)])]
	for poly: PackedVector2Array in polys:
		var next: Array = []
		for part: PackedVector2Array in parts:
			next.append_array(Geometry2D.clip_polygons(part, poly))
		parts = next
	StreetClip.emit_parts(out, parts, a, b, c)


## Splits [surf] into cells of edge length [cell]: cell → surface.
static func split(surf: StreetMesher.Surface, cell: float) -> Dictionary:
	var out := {}
	var own := has_own_uvs(surf)
	for t in range(0, surf.indices.size(), 3):
		var a := surf.verts[surf.indices[t]]
		var b := surf.verts[surf.indices[t + 1]]
		var c := surf.verts[surf.indices[t + 2]]
		var box := _box(a, b, c)
		var lo := Vector2i(floori(box.position.x / cell), floori(box.position.y / cell))
		var hi := Vector2i(floori(box.end.x / cell), floori(box.end.y / cell))
		for cx: int in range(lo.x, hi.x + 1):
			for cz: int in range(lo.y, hi.y + 1):
				var key := Vector2i(cx, cz)
				if not out.has(key):
					out[key] = StreetMesher.Surface.new()
				var into: StreetMesher.Surface = out[key]
				var first := into.verts.size()
				var r := Rect2(Vector2(key) * cell, Vector2(cell, cell))
				if lo == hi:
					into.add_tri(a, b, c)
				else:
					_add_clipped(into, a, b, c, r, rect_poly(r))
				if own:
					_keep_uvs(into, first, surf, t)
	return out


## Appends [extra] to [surf].
static func append(surf: StreetMesher.Surface, extra: StreetMesher.Surface) -> void:
	var base := surf.verts.size()
	surf.verts.append_array(extra.verts)
	surf.uvs.append_array(extra.uvs)
	for idx: int in extra.indices:
		surf.indices.append(idx + base)
	surf.tris += extra.tris


## true if the UVs of [param surf] are not simply the position (xz) every surface starts with.
static func has_own_uvs(surf: StreetMesher.Surface) -> bool:
	for i: int in mini(3, mini(surf.uvs.size(), surf.verts.size())):
		if not surf.uvs[i].is_equal_approx(_xz(surf.verts[i])):
			return true
	return false


## Gives the corners of [param out] from [param first] on the UVs they have in triangle
## [param t] of [param surf], from which they were cut (seen from above).
static func _keep_uvs(
	out: StreetMesher.Surface, first: int, surf: StreetMesher.Surface, t: int
) -> void:
	var ia := surf.indices[t]
	var ib := surf.indices[t + 1]
	var ic := surf.indices[t + 2]
	var a := _xz(surf.verts[ia])
	var ab := _xz(surf.verts[ib]) - a
	var ac := _xz(surf.verts[ic]) - a
	var area := ab.cross(ac)
	if absf(area) < 1e-9:
		return
	var uv := surf.uvs[ia]
	for i: int in range(first, out.verts.size()):
		var p := _xz(out.verts[i]) - a
		var b := p.cross(ac) / area
		var c := ab.cross(p) / area
		out.uvs[i] = uv + (surf.uvs[ib] - uv) * b + (surf.uvs[ic] - uv) * c


static func _add_clipped(
	out: StreetMesher.Surface,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	rect: Rect2,
	poly: PackedVector2Array
) -> void:
	var box := _box(a, b, c)
	if not box.intersects(rect, true):
		return
	if rect.encloses(box):
		out.add_tri(a, b, c)
		return
	if StreetClip.is_upright(a, b, c):
		_upright(out, a, b, c, rect, true)
		return
	var tri := PackedVector2Array([_xz(a), _xz(b), _xz(c)])
	StreetClip.emit_parts(out, Geometry2D.intersect_polygons(tri, poly), a, b, c)


## Adds the part of an upright triangle inside [param rect], or the one outside.
static func _upright(
	out: StreetMesher.Surface, a: Vector3, b: Vector3, c: Vector3, rect: Rect2, inside: bool
) -> void:
	if not ClassDB.class_exists(NATIVE):
		return
	var uv := PackedVector2Array([_xz(a), _xz(b), _xz(c)])
	var got: Array = ClassDB.class_call_static(
		NATIVE, &"by_rect", PackedVector3Array([a, b, c]), uv, rect, inside
	)
	var p: PackedVector3Array = got[0]
	for i: int in range(0, p.size(), 3):
		out.add_tri(p[i], p[i + 1], p[i + 2])


static func _box(a: Vector3, b: Vector3, c: Vector3) -> Rect2:
	var lo := Vector2(minf(a.x, minf(b.x, c.x)), minf(a.z, minf(b.z, c.z)))
	var hi := Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.z, maxf(b.z, c.z)))
	return Rect2(lo, hi - lo)


static func _xz(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)
