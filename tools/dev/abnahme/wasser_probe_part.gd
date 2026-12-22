extends RefCounted
## Fixed cameras of the water probe (wasser_probe_test.gd): name -> [eye, target].


static func plan(neontal: bool, works: Array) -> Dictionary:
	if neontal:
		return {
			"d": [Vector3(-30, 1.3, -556), Vector3(20, 6, -430)],
			"d_unten": [Vector3(-30, 1.3, -556), Vector3(-9, -69, -430)],
			"e": [Vector3(-30, 60, -590), Vector3(5, 0, -505)],
		}
	var out := {}
	for w: Dictionary in works:
		match str(w["art"]):
			"becken":
				out["a"] = _basin(w)
			"mauer":
				out["b"] = _wall(w)
			"staumauer":
				out["c"] = _dam(w)
	return out


static func _basin(w: Dictionary) -> Array:
	var p: PackedVector2Array = w["punkte"]
	var mouth := (p[0] + p[1]) * 0.5
	var back := (p[2] + p[3]) * 0.5
	var lv: float = w["pegel"]
	var eye := mouth + (mouth - back).normalized() * 14.0 + (p[0] - p[1]).normalized() * 12.0
	return [_v(eye, lv + 7.0), _v(back, lv + 0.5)]


static func _wall(w: Dictionary) -> Array:
	var p: PackedVector2Array = w["punkte"]
	var along := (p[1] - p[0]).normalized()
	var out := WorksMesh.water_dir(w, p[0], p[1])
	var lv: float = WasserbauMap.RIVER_LEVEL
	var eye := p[1] + out * 12.0 - along * 26.0
	return [_v(eye, lv + 1.3), _v(p[1] + along * 8.0, lv + 0.6)]


static func _dam(w: Dictionary) -> Array:
	var p: PackedVector2Array = w["punkte"]
	var mid := (p[0] + p[1]) * 0.5
	var along := (p[1] - p[0]).normalized()
	var up := Vector2(-along.y, along.x)
	if up.dot((w["see"] as Vector2) - mid) < 0.0:
		up = -up
	var lv: float = w["krone"]
	var cells: int = (w["zellen"] as PackedInt32Array).size()
	print("WASSERPROBE STAUSEE krone=%s pegel=%s zellen=%d" % [lv, w["pegel"], cells])
	return [_v(mid + up * 5.0, lv + 2.0), _v(mid + up * 60.0 + along * 18.0, lv - 6.0)]


static func _v(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y - TerrainMesh.SINK, p.y)
