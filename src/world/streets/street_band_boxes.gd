class_name StreetBandBoxes
extends RefCounted
## Umrissrechtecke der Straßenbänder eines Graphen (Kante um band_half plus
## Rand vergrößert). Ein Punkt außerhalb liegt sicher nicht im Band; so muss
## [BlockFinder] nur nahe Kanten genau messen.

var _boxes: Array[Rect2] = []


func _init(graph: StreetGraph) -> void:
	for e: StreetGraph.Edge in graph.edges:
		var r := Rect2(Vector2(e.points[0].x, e.points[0].z), Vector2.ZERO)
		for v: Vector3 in e.points:
			r = r.expand(Vector2(v.x, v.z))
		_boxes.append(r.grow(StreetGraph.band_half(e.cls) + 0.1))


## true, wenn [p] sicher außerhalb des Bands von Kante [i] liegt.
func far(p: Vector2, i: int) -> bool:
	return i < _boxes.size() and not _boxes[i].has_point(p)
