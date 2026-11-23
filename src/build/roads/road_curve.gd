class_name RoadCurve
extends RefCounted
## Kurven für den Straßenbau: quadratische Bézier-Kurve aus Start, Kontrollpunkt und Ende
## als Polylinie, Mindestradius, tangentiale Verkettung. Rein, Zahlen in Metern (xz).

## Abstand der Stützpunkte auf der Kurve in m.
const STEP := 6.0
const MAX_POINTS := 80


## Polylinie der Kurve von [p0] über [c] nach [p1] (Enden eingeschlossen).
static func bezier(p0: Vector2, c: Vector2, p1: Vector2) -> PackedVector2Array:
	var approx := p0.distance_to(c) + c.distance_to(p1)
	var n := clampi(ceili(approx / STEP), 4, MAX_POINTS)
	var out := PackedVector2Array()
	for i: int in n + 1:
		var t := float(i) / float(n)
		out.append(p0.lerp(c, t).lerp(c.lerp(p1, t), t))
	return out


## Kontrollpunkt für einen Kreisbogen, der in [p0] die Richtung [tangent] hat und durch [p1] geht
## (Verkettung: die neue Kurve schließt tangential an die letzte an).
static func control_from_tangent(p0: Vector2, tangent: Vector2, p1: Vector2) -> Vector2:
	var e := p1 - p0
	var d := e.dot(tangent)
	if d <= 0.01 * e.length():
		return p0 + tangent * e.length() * 0.5
	var k := clampf(e.length_squared() / (2.0 * d), e.length() * 0.2, e.length() * 3.0)
	return p0 + tangent * k


## Kleinster Krümmungsradius der Polylinie (Umkreis dreier Nachbarpunkte); INF bei Geraden.
static func min_radius(line: PackedVector2Array) -> float:
	var best := INF
	for i: int in range(1, line.size() - 1):
		var r := _circumradius(line[i - 1], line[i], line[i + 1])
		best = minf(best, r)
	return best


static func _circumradius(a: Vector2, b: Vector2, c: Vector2) -> float:
	var ab := a.distance_to(b)
	var bc := b.distance_to(c)
	var ca := c.distance_to(a)
	var area2 := absf((b - a).cross(c - a))
	if area2 < 1e-6:
		return INF
	return ab * bc * ca / (2.0 * area2)


## Länge der Polylinie.
static func length(line: PackedVector2Array) -> float:
	var s := 0.0
	for i: int in line.size() - 1:
		s += line[i].distance_to(line[i + 1])
	return s


## Endrichtung der Polylinie (Einheitsvektor, vom vorletzten zum letzten Punkt).
static func end_direction(line: PackedVector2Array) -> Vector2:
	var d := line[line.size() - 1] - line[maxi(line.size() - 2, 0)]
	return d.normalized() if d.length_squared() > 1e-9 else Vector2.RIGHT
