class_name StreetMeshCheck
extends RefCounted
## Mesh-Prüfungen der Regeln: Überlappungen, entartete und falsch gewundene
## Dreiecke, Markierungen außerhalb des Asphalts, Pflaster auf Fahrbahn.

## Mindest-Eindringtiefe (m), ab der zwei Dreiecke als überlappend gelten.
const EPS := 0.02
const CELL := 8.0


## Prüft alle Flächen von [meshes], [marks] und [plazas].
static func run(
	report: StreetReport,
	meshes: StreetMesher.MeshSet,
	marks: StreetMarkings.MarkingSet,
	plazas: StreetPlazas.PlazaSet
) -> void:
	var asphalt := _tris(meshes.asphalt)
	var sidewalk := _tris(meshes.sidewalk)
	var curb := _tris(meshes.curb)
	var paved := _tris(plazas.paved)
	report.stats["dreiecke"] = {
		"asphalt": asphalt.size(),
		"gehweg": sidewalk.size(),
		"kantstein": curb.size(),
		"markierung": marks.white.tris + marks.yellow.tris + marks.median.tris,
		"pflaster": paved.size()
	}
	for pair: Array in [
		["asphalt", meshes.asphalt],
		["sidewalk", meshes.sidewalk],
		["curb", meshes.curb],
		["marking", marks.white],
		["marking", marks.yellow],
		["marking", marks.median],
		["paved", plazas.paved]
	]:
		_quality(report, pair[1], pair[0])
	var y_a := StreetClip.surface_heights(meshes.asphalt)
	var y_s := StreetClip.surface_heights(meshes.sidewalk)
	var y_c := StreetClip.surface_heights(meshes.curb)
	var y_p := StreetClip.surface_heights(plazas.paved)
	var a_hash := _hash(asphalt)
	var s_hash := _hash(sidewalk)
	_overlap(report, [asphalt, y_a], [asphalt, y_a], a_hash, "asphalt_overlap", true)
	_overlap(report, [sidewalk, y_s], [asphalt, y_a], a_hash, "sidewalk_on_asphalt", false)
	_overlap(report, [curb, y_c], [asphalt, y_a], a_hash, "curb_on_asphalt", false)
	_overlap(report, [sidewalk, y_s], [sidewalk, y_s], s_hash, "sidewalk_overlap", true)
	_overlap(report, [curb, y_c], [curb, y_c], _hash(curb), "curb_overlap", true)
	_overlap(report, [paved, y_p], [asphalt, y_a], a_hash, "plaza_overlap", false)
	_overlap(report, [paved, y_p], [sidewalk, y_s], s_hash, "plaza_overlap", false)
	for surf: StreetMesher.Surface in [marks.white, marks.yellow, marks.median]:
		_marking_off(report, surf, [asphalt, y_a], a_hash)


## Entartete (Fläche ~ 0) und nach unten zeigende Dreiecke einer Fläche.
static func _quality(report: StreetReport, surf: StreetMesher.Surface, _label: String) -> void:
	for t: int in range(0, surf.indices.size(), 3):
		var a := surf.verts[surf.indices[t]]
		var b := surf.verts[surf.indices[t + 1]]
		var c := surf.verts[surf.indices[t + 2]]
		var turn := StreetMesher.Surface.turn(a, b, c)
		var at := Vector2((a.x + b.x + c.x) / 3.0, (a.z + b.z + c.z) / 3.0)
		if absf(turn) < 2e-4:
			report.add("degenerate", at, "Fläche %.5f" % (turn * 0.5))
		elif turn < 0.0:
			report.add("facing", at, "Windung nach unten")


## Meldet Dreiecke aus [la], die Dreiecke aus [lb] (Hash [b_hash]) auf gleicher
## Ebene überlappen. [la]/[lb] = [Dreiecke, Höhen]; [same]: dieselbe Liste.
static func _overlap(
	report: StreetReport, la: Array, lb: Array, b_hash: Dictionary, rule: String, same: bool
) -> void:
	var a: Array = la[0]
	var b: Array = lb[0]
	var ya: PackedFloat32Array = la[1]
	var yb: PackedFloat32Array = lb[1]
	for i: int in a.size():
		var seen := {}
		for key: Vector2i in _keys(a[i]):
			for j: int in b_hash.get(key, []):
				if (same and j <= i) or seen.has(j):
					continue
				seen[j] = true
				if absf(ya[i] - yb[j]) > GraphGeometry.LEVEL_GAP:
					continue
				if _sat(a[i], b[j]):
					var c: Vector2 = (a[i][0] + a[i][1] + a[i][2]) / 3.0
					report.add(rule, c, "Dreieck %d x %d" % [i, j])


## Markierungs-Eckpunkte, die in keinem Asphalt-Dreieck liegen.
static func _marking_off(
	report: StreetReport, surf: StreetMesher.Surface, la: Array, a_hash: Dictionary
) -> void:
	var asphalt: Array = la[0]
	var ya: PackedFloat32Array = la[1]
	for k: int in range(0, surf.verts.size(), 3):
		var p := Vector2(surf.verts[k].x, surf.verts[k].z)
		var inside := false
		for j: int in a_hash.get(Vector2i(floori(p.x / CELL), floori(p.y / CELL)), []):
			if absf(ya[j] - surf.verts[k].y) > GraphGeometry.LEVEL_GAP:
				continue
			if _inside(p, asphalt[j]):
				inside = true
				break
		if not inside:
			report.add("marking_off", p, "Markierung ohne Asphalt")


static func _inside(p: Vector2, t: PackedVector2Array) -> bool:
	var d1 := (p - t[1]).cross(t[0] - t[1])
	var d2 := (p - t[2]).cross(t[1] - t[2])
	var d3 := (p - t[0]).cross(t[2] - t[0])
	var tol := 0.05
	var neg := d1 < -tol or d2 < -tol or d3 < -tol
	var pos := d1 > tol or d2 > tol or d3 > tol
	return not (neg and pos)


static func _tris(surf: StreetMesher.Surface) -> Array:
	var out: Array = []
	for t: int in range(0, surf.indices.size(), 3):
		var tri := PackedVector2Array()
		for k: int in 3:
			var v := surf.verts[surf.indices[t + k]]
			tri.append(Vector2(v.x, v.z))
		out.append(tri)
	return out


static func _hash(tris: Array) -> Dictionary:
	var cells := {}
	for k: int in tris.size():
		for key: Vector2i in _keys(tris[k]):
			if not cells.has(key):
				cells[key] = []
			cells[key].append(k)
	return cells


static func _keys(tri: PackedVector2Array) -> Array[Vector2i]:
	var lo := tri[0].min(tri[1]).min(tri[2])
	var hi := tri[0].max(tri[1]).max(tri[2])
	var keys: Array[Vector2i] = []
	for cx: int in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
		for cy: int in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
			keys.append(Vector2i(cx, cy))
	return keys


## Echte Überlappung zweier Dreiecke (Trennachsen-Test, Berührung zählt nicht).
static func _sat(p: PackedVector2Array, q: PackedVector2Array) -> bool:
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
