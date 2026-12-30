class_name SurfaceCells
extends RefCounted
## Splits surfaces exactly into rectangles: triangles crossing a cell border
## are cut there (the height stays on the triangle plane). This way parts of
## a surface can be swapped without gaps or overlap at the border. Upright triangles
## (fronts of the curbs) have no area seen from above and are cut in space ([method _upright]).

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
	for t in range(0, surf.indices.size(), 3):
		_add_clipped(
			out,
			surf.verts[surf.indices[t]],
			surf.verts[surf.indices[t + 1]],
			surf.verts[surf.indices[t + 2]],
			rect,
			poly
		)
	return out


## Part of [surf] outside [rect] (for swapping a window).
static func outside_rect(surf: StreetMesher.Surface, rect: Rect2) -> StreetMesher.Surface:
	var out := StreetMesher.Surface.new()
	var poly := rect_poly(rect)
	for t in range(0, surf.indices.size(), 3):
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
	return out


## [surf] without the areas of polygons [polys] (xz); [box] = bounds of the polygons.
static func minus_polygons(
	surf: StreetMesher.Surface, polys: Array, box: Rect2
) -> StreetMesher.Surface:
	var out := StreetMesher.Surface.new()
	for t in range(0, surf.indices.size(), 3):
		var a := surf.verts[surf.indices[t]]
		var b := surf.verts[surf.indices[t + 1]]
		var c := surf.verts[surf.indices[t + 2]]
		if not _box(a, b, c).intersects(box, true):
			out.add_tri(a, b, c)
			continue
		if StreetClip.is_upright(a, b, c):
			var middle := _xz((a + b + c) / 3.0)
			var hit := func(poly: PackedVector2Array) -> bool:
				return Geometry2D.is_point_in_polygon(middle, poly)
			if not polys.any(hit):
				out.add_tri(a, b, c)
			continue
		var parts: Array = [PackedVector2Array([_xz(a), _xz(b), _xz(c)])]
		for poly: PackedVector2Array in polys:
			var next: Array = []
			for part: PackedVector2Array in parts:
				next.append_array(Geometry2D.clip_polygons(part, poly))
			parts = next
		StreetClip.emit_parts(out, parts, a, b, c)
	return out


## Splits [surf] into cells of edge length [cell]: cell → surface.
static func split(surf: StreetMesher.Surface, cell: float) -> Dictionary:
	var out := {}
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
				var r := Rect2(Vector2(key) * cell, Vector2(cell, cell))
				if lo == hi:
					(out[key] as StreetMesher.Surface).add_tri(a, b, c)
				else:
					_add_clipped(out[key], a, b, c, r, rect_poly(r))
	return out


## Appends [extra] to [surf].
static func append(surf: StreetMesher.Surface, extra: StreetMesher.Surface) -> void:
	var base := surf.verts.size()
	surf.verts.append_array(extra.verts)
	surf.uvs.append_array(extra.uvs)
	for idx: int in extra.indices:
		surf.indices.append(idx + base)
	surf.tris += extra.tris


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
