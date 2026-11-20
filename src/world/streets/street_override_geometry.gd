class_name StreetOverrideGeometry
extends RefCounted
## Geometrie für [StreetOverrides]: Abschnitt aus einer Polylinie schneiden,
## Punkt verschieben. Arbeitet in der xz-Ebene, y wird linear mitgeführt.


## Schneidet aus [road] den Teil, der parallel an der Kante [edge] liegt
## (zwischen ihren Endpunkten). Rückgabe: {"hit": bool, "pieces": Array von
## Array[Vector3]}; nichts getroffen = hit false, pieces = [[road]].
static func cut(road: Array[Vector3], edge: Array[Vector2]) -> Dictionary:
	var pts := _with_end_projections(road, edge)
	var samples := _samples(pts)
	var any := false
	for s: Dictionary in samples:
		s["cut"] = _covered(s["p"], s["dir"], edge)
		any = any or bool(s["cut"])
	if not any:
		return {"hit": false, "pieces": [road]}
	return {"hit": true, "pieces": _uncovered_runs(samples)}


## Fügt die Lotfußpunkte der beiden Kantenenden als Stützpunkte ein (falls nah).
static func _with_end_projections(road: Array[Vector3], edge: Array[Vector2]) -> Array[Vector3]:
	var pts: Array[Vector3] = road.duplicate()
	for end: Vector2 in [edge[0], edge[edge.size() - 1]]:
		var hit := StreetGraph.closest_point_on_polyline(end, pts)
		var q: Vector2 = hit[0]
		var seg: int = hit[1]
		if q.distance_to(end) > StreetOverrides.REMOVE_TOL:
			continue
		var a := pts[seg]
		var b := pts[seg + 1]
		if q.distance_to(Vector2(a.x, a.z)) < 0.05 or q.distance_to(Vector2(b.x, b.z)) < 0.05:
			continue
		var t := Vector2(a.x, a.z).distance_to(q) / maxf(_flat(a, b), 1e-6)
		pts.insert(seg + 1, Vector3(q.x, lerpf(a.y, b.y, t), q.y))
	return pts


## Prüfpunkte entlang [pts]: {"p": Vector3, "dir": Vector2, "orig": bool}.
static func _samples(pts: Array[Vector3]) -> Array:
	var out: Array = []
	for j: int in pts.size() - 1:
		var a := pts[j]
		var b := pts[j + 1]
		var length := _flat(a, b)
		var dir := Vector2(b.x - a.x, b.z - a.z) / maxf(length, 1e-6)
		out.append({"p": a, "dir": dir, "orig": true})
		var n := floori(length / StreetOverrides.SAMPLE_STEP)
		for k: int in range(1, n):
			out.append({"p": a.lerp(b, float(k) / float(n)), "dir": dir, "orig": false})
	var last_dir: Vector2 = out[out.size() - 1]["dir"] if not out.is_empty() else Vector2.RIGHT
	out.append({"p": pts[pts.size() - 1], "dir": last_dir, "orig": true})
	return out


## Liegt [p] (Richtung [dir]) seitlich nah, parallel und innerhalb der Kante?
static func _covered(p: Vector3, dir: Vector2, edge: Array[Vector2]) -> bool:
	var q := Vector2(p.x, p.z)
	var total := 0.0
	var best_d := INF
	var best_s := 0.0
	var best_dir := Vector2.ZERO
	for j: int in edge.size() - 1:
		var seg := edge[j + 1] - edge[j]
		var length := seg.length()
		if length < 1e-6:
			continue
		var t := clampf((q - edge[j]).dot(seg) / (length * length), 0.0, 1.0)
		var d := q.distance_to(edge[j] + seg * t)
		if d < best_d:
			best_d = d
			best_s = total + t * length
			best_dir = seg / length
		total += length
	if best_d > StreetOverrides.REMOVE_TOL:
		return false
	if best_s <= StreetOverrides.END_KEEP or best_s >= total - StreetOverrides.END_KEEP:
		return false
	return absf(dir.dot(best_dir)) >= StreetOverrides.REMOVE_PARALLEL


## Läufe nicht geschnittener Prüfpunkte als Polylinien (Originalpunkte plus Ränder).
static func _uncovered_runs(samples: Array) -> Array:
	var pieces: Array = []
	var cur: Array[Vector3] = []
	for i: int in samples.size():
		var s: Dictionary = samples[i]
		if bool(s["cut"]):
			if cur.size() >= 2:
				pieces.append(cur)
			cur = []
			continue
		var edge_of_run := cur.is_empty() or i == samples.size() - 1 or bool(samples[i + 1]["cut"])
		if bool(s["orig"]) or edge_of_run:
			cur.append(s["p"])
	if cur.size() >= 2:
		pieces.append(cur)
	return pieces


## Setzt alle Punkte von [pts] innerhalb [tol] um [src] auf [dst]; läuft die
## Linie nur vorbei, wird am Lotfußpunkt ein Punkt eingefügt. true = geändert.
static func move_point(pts: Array[Vector3], src: Vector2, dst: Vector3, tol: float) -> bool:
	var hit := false
	for i: int in pts.size():
		if Vector2(pts[i].x, pts[i].z).distance_to(src) <= tol:
			pts[i] = dst
			hit = true
	if hit or pts.size() < 2:
		return hit
	var near := StreetGraph.closest_point_on_polyline(src, pts)
	var q: Vector2 = near[0]
	if q.distance_to(src) > tol:
		return false
	pts.insert(int(near[1]) + 1, dst)
	return true


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(b.x - a.x, b.z - a.z).length()
