extends RefCounted
## Front check of the water structures: along every wall, quay and closed basin edge, every
## 0.5 m a point 0.3 m on the water side; the fine terrain mesh there (all corners of its grid
## cell, carved like [TerrainTileMesher]) must lie under the water level. Untyped helper.


## Number of samples and of failures (terrain over the water) for all structures of [param f].
static func check(f: HeightField) -> Vector2i:
	var step := f.cell / WaterBed.RIVER_SUB
	var o := f.center_of(0, 0)
	var n := 0
	var bad := 0
	for w: Dictionary in f.waters.works.list:
		if str(w["art"]) == "staumauer":
			continue
		for q: Vector2 in _samples(w):
			var c := o + ((q - o) / step).floor() * step
			var hs := PackedFloat32Array()
			for p: Vector2 in [
				c, c + Vector2(step, 0), c + Vector2(0, step), c + Vector2.ONE * step
			]:
				hs.append(f.height_at(p.x, p.y))
			hs = WaterBed.carve(f, hs, 2, c, step)
			n += 1
			var top := maxf(maxf(hs[0], hs[1]), maxf(hs[2], hs[3]))
			if top >= float(w["pegel"]):
				bad += 1
				if bad <= 3:
					print(
						(
							"WASSERBAU MESSUNG front %s %.1f über %.1f bei %s, Ende %.1f m, Punkte %s"
							% [w["art"], top, w["pegel"], q, _to_end(w, q), w["punkte"]]
						)
					)
	return Vector2i(n, bad)


## Distance from [param q] to the nearer free end of the line of [param w] (INF for basins).
static func _to_end(w: Dictionary, q: Vector2) -> float:
	var pts: PackedVector2Array = w["punkte"]
	if str(w["art"]) == "becken":
		return INF
	return minf(q.distance_to(pts[0]), q.distance_to(pts[pts.size() - 1]))


static func _samples(w: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	var pts: PackedVector2Array = w["punkte"]
	var closed := str(w["art"]) == "becken"
	var open: PackedByteArray = w.get("offen", PackedByteArray())
	for i: int in pts.size() - (0 if closed else 1):
		if closed and i < open.size() and open[i]:
			continue
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var out_dir := WorksMesh.water_dir(w, a, b)
		# Not right at the corners: there the neighbouring edge decides the side.
		var k := 2
		while k * 0.5 < a.distance_to(b) - 0.6:
			var q := a + (b - a).normalized() * k * 0.5 + out_dir * 0.3
			k += 1
			if closed and _near_open(pts, open, q):
				continue
			out.append(q)
	return out


## true within 3 m of an open basin edge (the mouth keeps the natural ground).
static func _near_open(pts: PackedVector2Array, open: PackedByteArray, q: Vector2) -> bool:
	for i: int in mini(open.size(), pts.size()):
		if open[i]:
			var s := Geometry2D.get_closest_point_to_segment(q, pts[i], pts[(i + 1) % pts.size()])
			if s.distance_to(q) < 3.0:
				return true
	return false
