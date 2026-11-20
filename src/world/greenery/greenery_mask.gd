class_name GreeneryMask
extends RefCounted
## Ausschlussmaske für Bepflanzung (Straßenbänder, Gebäudegrundrisse).

var segments: Array[PackedVector2Array] = []
var half_widths: PackedFloat32Array = PackedFloat32Array()
var blocked_polys: Array[PackedVector2Array] = []


func add_line(points: PackedVector2Array, half_width: float) -> void:
	segments.append(points)
	half_widths.append(half_width)


func add_polygon(poly: PackedVector2Array) -> void:
	blocked_polys.append(poly)


func is_free(p: Vector2, margin: float) -> bool:
	for i in segments.size():
		var pts := segments[i]
		var hw := float(half_widths[i])
		for j in pts.size() - 1:
			var closest := Geometry2D.get_closest_point_to_segment(p, pts[j], pts[j + 1])
			if p.distance_to(closest) < hw + margin:
				return false
	for poly in blocked_polys:
		if Geometry2D.is_point_in_polygon(p, poly):
			return false
		for j in poly.size():
			var a := poly[j]
			var b := poly[(j + 1) % poly.size()]
			var closest := Geometry2D.get_closest_point_to_segment(p, a, b)
			if p.distance_to(closest) < margin:
				return false
	return true


static func from_graph(graph: StreetGraph) -> GreeneryMask:
	var mask := GreeneryMask.new()
	for edge in graph.edges:
		var pts := PackedVector2Array()
		for v in edge.points:
			pts.append(Vector2(v.x, v.z))
		mask.add_line(pts, StreetGraph.band_half(edge.cls))
	return mask
