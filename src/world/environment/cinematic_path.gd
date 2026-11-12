class_name CinematicPath
extends RefCounted
## Geschlossene Bahn aus Wegpunkten für die Kamerafahrt im Menü-Hintergrund.
##
## Wegpunkte liegen in der xz-Ebene als [Vector2] (x = Welt-x, y = Welt-z).
## Die Bahn ist ein geschlossener Streckenzug: der letzte Punkt verbindet
## sich wieder mit dem ersten. [method sample] liefert die Position nach der
## gefahrenen Strecke, [method direction] die normierte Richtung der Kante
## und [method look_target] einen vorausliegenden Blickpunkt, damit die
## Kamera sanft in die Kurven schwenkt.

## Wegpunkte in der xz-Ebene.
var points: Array[Vector2] = []
## Länge der Kante i von Punkt i zum nächsten Punkt.
var _lengths: Array[float] = []
## Gesamtlänge des geschlossenen Streckenzugs.
var total: float = 0.0


## Legt Punkte an und berechnet [member _lengths] und [member total].
static func from_points(pts: Array[Vector2]) -> CinematicPath:
	var path := CinematicPath.new()
	path.points = pts
	path._compute()
	return path


## Rechteck entlang der Straßenlinien: [lines_x[inset]] und die gespiegelte
## Linie, ebenso für [lines_z]. Reihenfolge: (x0, z0), (x1, z0), (x1, z1),
## (x0, z1). Zu großes [inset] wird auf (size − 1) / 2 − 1 begrenzt (min. 0).
static func around_streets(
	lines_x: Array[float], lines_z: Array[float], inset: int
) -> CinematicPath:
	var limit: int = maxi((lines_x.size() - 1) / 2 - 1, 0)
	var i: int = clampi(inset, 0, limit)
	var x0: float = lines_x[i]
	var x1: float = lines_x[lines_x.size() - 1 - i]
	var z0: float = lines_z[i]
	var z1: float = lines_z[lines_z.size() - 1 - i]
	return from_points([
		Vector2(x0, z0),
		Vector2(x1, z0),
		Vector2(x1, z1),
		Vector2(x0, z1)
	])


## Berechnet die Kantenlängen (auch die Schlusskante) und die Gesamtlänge.
func _compute() -> void:
	_lengths.clear()
	total = 0.0
	var n: int = points.size()
	for i: int in n:
		var length: float = points[(i + 1) % n].distance_to(points[i])
		_lengths.append(length)
		total += length


## Position nach der gefahrenen Strecke [distance]; beliebig groß oder
## negativ, über [member total] gewrappt, linear auf der Kante interpoliert.
func sample(distance: float) -> Vector2:
	if total <= 0.0:
		return Vector2.ZERO
	var d: float = fposmod(distance, total)
	var acc: float = 0.0
	for i: int in _lengths.size():
		var length: float = _lengths[i]
		if d < acc + length:
			var t: float = (d - acc) / length
			return points[i].lerp(points[(i + 1) % points.size()], t)
		acc += length
	return points[0]


## Normierte Richtung der Kante an dieser Stelle; Standardblick nach +z,
## wenn die Bahn keine Länge hat oder eine Kante degeneriert.
func direction(distance: float) -> Vector2:
	if total <= 0.0:
		return Vector2(0.0, 1.0)
	var d: float = fposmod(distance, total)
	var acc: float = 0.0
	for i: int in _lengths.size():
		var length: float = _lengths[i]
		if d < acc + length:
			var edge: Vector2 = points[(i + 1) % points.size()] - points[i]
			if edge.length() > 0.0:
				return edge.normalized()
			return Vector2(0.0, 1.0)
		acc += length
	return Vector2(0.0, 1.0)


## Blickpunkt [ahead] Streckenmeter voraus: schwenkt die Kamera sanft in die
## Kurven, weil er beim Kurvenabschnitt auf der nächsten Kante liegt.
func look_target(distance: float, ahead: float) -> Vector2:
	return sample(distance + ahead)
