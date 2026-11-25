class_name MapDeadEnds
extends RefCounted
## Echte Sackgassen einer Karte (B7): Straßenenden, die weder an einem Tor oder Wendehammer,
## noch auf einer anderen Straße (T-Einmündung), noch an einem Platz liegen.

const NEAR := 30.0


## Orte der Sackgassen (Vector2), in Reihenfolge der Knoten.
static func find(map: MapData, idx: Dictionary) -> Array[Vector2]:
	var degree: Dictionary = {}
	var lines: Array[Dictionary] = []
	for seg: Dictionary in map.segments:
		if not MapCheck._drivable(seg):
			continue
		for key: String in ["a", "b"]:
			var a := int(seg.get(key, -1))
			degree[a] = int(degree.get(a, 0)) + 1
		var line := MapGeometry.polyline(seg, idx)
		lines.append({"a": int(seg.get("a", -1)), "b": int(seg.get("b", -1)), "line": line})
	var out: Array[Vector2] = []
	for key: int in degree:
		if int(degree[key]) != 1 or not idx.has(key):
			continue
		var p: Vector2 = idx[key]
		if _near(p, map.gates) or _near(p, map.cul_de_sacs):
			continue
		if MapPlazaLinks.index_at(map, p) >= 0 or _on_road(lines, key, p):
			continue
		out.append(p)
	return out


## true, wenn [p] (Ende des Knotens [node]) auf einer anderen Straße liegt (T-Einmündung).
static func _on_road(lines: Array[Dictionary], node: int, p: Vector2) -> bool:
	for item: Dictionary in lines:
		if int(item["a"]) == node or int(item["b"]) == node:
			continue
		var line: PackedVector2Array = item["line"]
		for i: int in range(line.size() - 1):
			var q := Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])
			if q.distance_squared_to(p) < 1.0:
				return true
	return false


static func _near(p: Vector2, items: Array[Dictionary]) -> bool:
	for g: Dictionary in items:
		if Vector2(float(g.get("x", 0.0)), float(g.get("z", 0.0))).distance_to(p) < NEAR:
			return true
	return false
