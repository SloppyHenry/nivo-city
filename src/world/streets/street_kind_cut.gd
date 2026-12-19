class_name StreetKindCut
extends RefCounted
## Cuts polylines (x, y, z) by station along the xz length.


## Part of [param pts] between stations [param s0] and [param s1] (heights interpolated).
static func between(pts: Array[Vector3], s0: float, s1: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var acc := 0.0
	for i: int in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var l := Vector2(b.x - a.x, b.z - a.z).length()
		var lo := acc
		var hi := acc + l
		acc = hi
		if hi < s0 - 1e-4 or lo > s1 + 1e-4 or l < 1e-6:
			continue
		var p0 := a.lerp(b, clampf((s0 - lo) / l, 0.0, 1.0))
		var p1 := a.lerp(b, clampf((s1 - lo) / l, 0.0, 1.0))
		if out.is_empty() or out[out.size() - 1].distance_to(p0) > 1e-3:
			out.append(p0)
		if p1.distance_to(out[out.size() - 1]) > 1e-3:
			out.append(p1)
	return out


## Point and unit direction (xz) at station [param s]: [Vector3, Vector2].
static func at(pts: Array[Vector3], s: float) -> Array:
	var acc := 0.0
	for i: int in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var l := Vector2(b.x - a.x, b.z - a.z).length()
		if acc + l >= s - 1e-4 and l > 1e-6:
			var d := Vector2(b.x - a.x, b.z - a.z) / l
			return [a.lerp(b, clampf((s - acc) / l, 0.0, 1.0)), d]
		acc += l
	var n := pts.size()
	var dl := Vector2(pts[n - 1].x - pts[n - 2].x, pts[n - 1].z - pts[n - 2].z).normalized()
	return [pts[n - 1], dl]


## Length of [param pts] in xz.
static func length(pts: Array[Vector3]) -> float:
	var s := 0.0
	for i: int in pts.size() - 1:
		s += Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z).length()
	return s
