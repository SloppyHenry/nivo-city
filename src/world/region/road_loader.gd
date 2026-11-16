class_name RoadLoader
extends RefCounted
## Lädt die Straßen-Linien der Weltkarte als RoadPath-Liste (W2.1):
## highway wird zu zwei Einbahn-Richtungsfahrbahnen 10 m auseinander,
## road/closed zu COUNTRY (closed mit Sperre), track zu TRACK.
## rail und cable sind keine Straßen (bleiben für W3).

## Abstand der beiden Richtungsfahrbahnen einer Autobahn.
const HIGHWAY_SPLIT: float = 10.0


## Alle Straßen der Karte als Pfade; rail und cable bleiben weg.
static func from_map(data: WorldMapData) -> Array[RoadPath]:
	var paths: Array[RoadPath] = []
	for line: WorldMapTypes.RoadLine in data.roads:
		match line.kind:
			&"highway":
				paths.append_array(_split_highway(line))
			&"road":
				paths.append(_path_of(line, RoadPath.Kind.COUNTRY, false))
			&"closed":
				paths.append(_path_of(line, RoadPath.Kind.COUNTRY, true))
			&"track":
				paths.append(_path_of(line, RoadPath.Kind.TRACK, false))
	return paths


## Eine Linie als einfacher Pfad; y bleibt die Geländehöhe aus dem JSON.
static func _path_of(line: WorldMapTypes.RoadLine, kind: RoadPath.Kind, closed: bool) -> RoadPath:
	var path := RoadPath.new()
	path.kind = kind
	path.points = line.points
	path.one_way = false
	path.closed = closed
	path.name = line.name
	return path


## Eine Autobahn-Linie in zwei Einbahn-Pfade 10 m auseinander (rechte Seite je Richtung).
static func _split_highway(line: WorldMapTypes.RoadLine) -> Array[RoadPath]:
	var n := line.points.size()
	var fwd := PackedVector3Array()
	var back := PackedVector3Array()
	fwd.resize(n)
	back.resize(n)
	for i: int in range(n):
		var right := _right_of(line.points, i)
		fwd[i] = line.points[i] + right * HIGHWAY_SPLIT * 0.5
		back[n - 1 - i] = line.points[i] - right * HIGHWAY_SPLIT * 0.5
	var a := RoadPath.new()
	a.kind = RoadPath.Kind.HIGHWAY
	a.points = fwd
	a.one_way = true
	a.name = line.name
	var b := RoadPath.new()
	b.kind = RoadPath.Kind.HIGHWAY
	b.points = back
	b.one_way = true
	b.name = line.name
	return [a, b]


## Rechte Richtung (Einheitsvektor in xz) am Punkt [i] der Linie: rechts von der Fahrtrichtung.
static func _right_of(points: PackedVector3Array, i: int) -> Vector3:
	var prev := points[maxi(i - 1, 0)]
	var next := points[mini(i + 1, points.size() - 1)]
	var dir := Vector3(next.x - prev.x, 0.0, next.z - prev.z)
	if dir.length() < 0.001:
		return Vector3(0.0, 0.0, 1.0)
	return dir.normalized().cross(Vector3.UP).normalized()
