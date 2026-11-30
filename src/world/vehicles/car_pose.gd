class_name CarPose
extends RefCounted
## Stellt ein Auto auf die gezeichnete Fahrbahn: Höhe, Nicken und Wanken aus den vier
## Radaufstandspunkten, so angehoben, dass kein Rad einsinkt.

## Halbe Spurweite und halber Radstand (Radmitten aus [VehicleParts]) in m.
const HALF_TRACK := 0.8
const HALF_BASE := 1.3
## Zulässig für ein Rad (m): so hoch darf es schweben bzw. so tief eintauchen.
const MAX_HOVER := 0.14
const MAX_SINK := 0.045


## (Höhe der Wagenmitte, rotation.x, rotation.z) für ein Auto bei [param at] mit Blick
## [param yaw]. [param near]: Bezugshöhe zur Wahl der Ebene (INF = oberste Fläche);
## [param rest]: Höhe eines Rads ohne Fahrfläche darunter, NAN = das Gelände.
static func solve(
	road: RoadHeight, at: Vector2, yaw: float, near: float, rest: float = NAN
) -> Vector3:
	var f := Vector2(sin(yaw), cos(yaw)) * HALF_BASE
	var s := Vector2(cos(yaw), -sin(yaw)) * HALF_TRACK
	var h := PackedFloat32Array()
	# Reihenfolge: vorn +x, vorn -x, hinten +x, hinten -x.
	for p: Vector2 in [at + f + s, at + f - s, at - f + s, at - f - s]:
		var y := road.height_at(p.x, p.y, near)
		if is_nan(y):
			y = road.ground_at(p.x, p.y) if is_nan(rest) else rest
		h.append(y)
	var rise := (h[0] + h[1] - h[2] - h[3]) * 0.5
	var lean := (h[0] + h[2] - h[1] - h[3]) * 0.5
	var twist := absf(h[0] - h[1] - h[2] + h[3]) * 0.25
	# Anheben, bis kein Rad eintaucht; an Stufen (Kantstein) nur so weit, dass keines schwebt.
	var lift := maxf(minf(twist, MAX_HOVER - twist), twist - MAX_SINK)
	var mid := (h[0] + h[1] + h[2] + h[3]) * 0.25 + lift
	return Vector3(mid, -atan2(rise, HALF_BASE * 2.0), atan2(lean, HALF_TRACK * 2.0))
