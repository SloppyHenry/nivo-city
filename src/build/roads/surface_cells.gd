class_name SurfaceCells
extends RefCounted
## Zerlegt Flächen exakt in Rechtecke: Dreiecke, die eine Zellgrenze kreuzen,
## werden an ihr geschnitten (Höhe bleibt auf der Dreiecksebene). So lassen sich
## Teile einer Fläche austauschen, ohne Lücken oder Überlappung an der Grenze.


## Rechteck als Polygon (xz).
static func rect_poly(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array(
		[
			r.position,
			Vector2(r.end.x, r.position.y),
			r.end,
			Vector2(r.position.x, r.end.y),
		]
	)


## Teil von [surf] innerhalb [rect] (Rand eingeschlossen).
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


## Teil von [surf] außerhalb [rect] (zum Austauschen eines Fensters).
static func outside_rect(surf: StreetMesher.Surface, rect: Rect2) -> StreetMesher.Surface:
	var out := StreetMesher.Surface.new()
	var poly := rect_poly(rect)
	for t in range(0, surf.indices.size(), 3):
		var a := surf.verts[surf.indices[t]]
		var b := surf.verts[surf.indices[t + 1]]
		var c := surf.verts[surf.indices[t + 2]]
		var box := _box(a, b, c)
		if not box.intersects(rect, false):
			out.add_tri(a, b, c)
		elif not rect.encloses(box):
			var tri := PackedVector2Array([_xz(a), _xz(b), _xz(c)])
			StreetClip.emit_parts(out, Geometry2D.clip_polygons(tri, poly), a, b, c)
	return out


## [surf] ohne die Flächen der Polygone [polys] (xz); [box] = Hülle der Polygone.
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
		var parts: Array = [PackedVector2Array([_xz(a), _xz(b), _xz(c)])]
		for poly: PackedVector2Array in polys:
			var next: Array = []
			for part: PackedVector2Array in parts:
				next.append_array(Geometry2D.clip_polygons(part, poly))
			parts = next
		StreetClip.emit_parts(out, parts, a, b, c)
	return out


## Zerlegt [surf] in Zellen der Kantenlänge [cell]: Zelle → Fläche.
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


## Hängt [extra] an [surf] an.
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
	var tri := PackedVector2Array([_xz(a), _xz(b), _xz(c)])
	StreetClip.emit_parts(out, Geometry2D.intersect_polygons(tri, poly), a, b, c)


static func _box(a: Vector3, b: Vector3, c: Vector3) -> Rect2:
	var lo := Vector2(minf(a.x, minf(b.x, c.x)), minf(a.z, minf(b.z, c.z)))
	var hi := Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.z, maxf(b.z, c.z)))
	return Rect2(lo, hi - lo)


static func _xz(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)
