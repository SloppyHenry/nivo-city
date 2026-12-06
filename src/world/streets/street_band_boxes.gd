class_name StreetBandBoxes
extends RefCounted
## Bounding rectangles of a graph's street bands (edge grown by band_half plus
## margin). A point outside is certainly not in the band; so
## [BlockFinder] only has to measure nearby edges exactly.

var _boxes: Array[Rect2] = []


func _init(graph: StreetGraph) -> void:
	for e: StreetGraph.Edge in graph.edges:
		var r := Rect2(Vector2(e.points[0].x, e.points[0].z), Vector2.ZERO)
		for v: Vector3 in e.points:
			r = r.expand(Vector2(v.x, v.z))
		_boxes.append(r.grow(StreetGraph.band_half(e.cls) + 0.1))


## true if [p] is certainly outside the band of edge [i].
func far(p: Vector2, i: int) -> bool:
	return i < _boxes.size() and not _boxes[i].has_point(p)
