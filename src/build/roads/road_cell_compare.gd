class_name RoadCellCompare
extends RefCounted
## Do two street cells (label -> [StreetMesher.Surface]) show the same geometry? Vertices
## are compared to 1 mm and as sets, so the triangle order doesn't matter.

## Quantization of the vertex comparison (1/m).
const PER_M := 1000.0


static func same(a: Dictionary, b: Dictionary) -> bool:
	var la := _labels(a)
	if la != _labels(b):
		return false
	for label: String in la:
		var sa: StreetMesher.Surface = a[label]
		var sb: StreetMesher.Surface = b[label]
		if sa.verts == sb.verts and sa.indices == sb.indices:
			continue
		if not _same_keys(keys(sa), keys(sb)):
			return false
	return true


## Labels with triangles, sorted.
static func _labels(cell: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for label: String in cell:
		if (cell[label] as StreetMesher.Surface).tris > 0:
			out.append(label)
	out.sort()
	return out


## Quantized corner positions of all triangles as a set (clipping the same area in another
## order may triangulate it differently from the same corners).
static func keys(s: StreetMesher.Surface) -> Dictionary:
	var out := {}
	for i: int in s.indices:
		var v := s.verts[i]
		out[Vector3i(roundi(v.x * PER_M), roundi(v.y * PER_M), roundi(v.z * PER_M))] = true
	return out


static func _same_keys(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for k: Vector3i in a:
		if not b.has(k):
			return false
	return true
