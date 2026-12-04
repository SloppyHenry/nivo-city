class_name StreetClip
extends RefCounted
## Schneidet Ribbon-Dreiecke an den Kreuzungsflächen ab: Wo Kreuzungen dicht
## beieinander liegen oder Arme sehr spitz zulaufen, reicht ein Ribbon sonst in
## die Fläche eines anderen Knotens. Dreiecke ohne echte Überlappung bleiben
## unverändert; y kommt aus der Ebene des Dreiecks. Schneidwerkzeuge sind
## Polygone (xz), z. B. die Flächen der Kreuzungsverbünde. Ebenen (E3 S2.9):
## Optional trägt jedes Schneidwerkzeug eine Höhe ([code]ys[/code]); es
## schneidet nur Dreiecke, deren mittlere Höhe höchstens
## [constant GraphGeometry.LEVEL_GAP] davon abweicht (Brücke über Straße).
## Ist die Rust-Erweiterung geladen, rechnen [method clip_surface] und
## [method layered] dort (siehe [StreetClipRust]); Ergebnis bitgleich.

## Zellgröße des räumlichen Hashs in m.
const CELL := 8.0
## Mindest-Eindringtiefe (m), ab der zwei Dreiecke als überlappend gelten.
const EPS := 0.01


## Neue Fläche: [surf] minus alle Dreiecke (PackedVector2Array(3)) aus [tris].
static func clip_surface(
	surf: StreetMesher.Surface, tris: Array, ys: PackedFloat32Array = PackedFloat32Array()
) -> StreetMesher.Surface:
	if StreetClipRust.active():
		return StreetClipRust.clip_surface(surf, tris, ys)
	return _clip(surf, tris, _hash(tris), ys)


## Fasst [surfs] zusammen; jedes Dreieck wird an den Cuttern [tris] und allen
## vorher eingefügten Dreiecken abgeschnitten (keine Überlappung, auch nicht
## auf der Innenseite enger Kurven).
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
	if absf((tri[1] - tri[0]).cross(tri[2] - tri[0])) < 4e-4:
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
	var parts: Array = [tri]
	for cutter: PackedVector2Array in cutters:
		var next: Array = []
		for part: PackedVector2Array in parts:
			next.append_array(Geometry2D.clip_polygons(part, cutter))
		parts = next
	emit_parts(out, parts, a, b, c)


## Dreiecke (xz) einer Fläche als Schneidwerkzeug.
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


## Mittlere Höhe je Dreieck einer Fläche (gleiche Reihenfolge wie [method surface_tris]).
static func surface_heights(surf: StreetMesher.Surface) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for t in range(0, surf.indices.size(), 3):
		var y := 0.0
		for k: int in 3:
			y += surf.verts[surf.indices[t + k]].y
		out.append(y / 3.0)
	return out


## Trianguliert die Reststücke [parts] (Polygone xz, gegen den Uhrzeigersinn)
## und hebt sie auf die Ebene des Dreiecks a-b-c; winzige Dreiecke entfallen.
static func emit_parts(
	out: StreetMesher.Surface, parts: Array, a: Vector3, b: Vector3, c: Vector3
) -> void:
	for poly: PackedVector2Array in parts:
		if poly.size() < 3 or Geometry2D.is_polygon_clockwise(poly):
			continue
		var idx := Geometry2D.triangulate_polygon(poly)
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


## Echte Überlappung zweier Dreiecke (Trennachsen-Test, Berührung zählt nicht).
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
