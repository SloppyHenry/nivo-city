extends RefCounted
## B7: Gebiete lockern. Die Außengegenden bekommen organische Ränder (Kanten unterteilt, nach
## außen versetzt); der Kern (Rechtecke entlang des Straßenrasters) und die Nahtstellen
## zum Kern bleiben unverändert.

const SEED := 7002
const SPLIT := 70.0
const PUSH_MIN := 6.0
const PUSH_MAX := 26.0
## Bis zu diesem Abstand vom Kern bleibt der Rand stehen.
const KEEP := 60.0
const CORE := 452.0


static func loosen(map: MapData) -> int:
	var noise := FastNoiseLite.new()
	noise.seed = SEED
	noise.frequency = 1.0 / 220.0
	var changed := 0
	for a: Dictionary in map.areas:
		var poly: Array = a.get("polygon", [])
		if poly.size() < 3:
			continue
		var center := Vector2.ZERO
		for q: Array in poly:
			center += Vector2(q[0], q[1])
		center /= float(poly.size())
		var out: Array = []
		for i: int in poly.size():
			var p0 := Vector2(poly[i][0], poly[i][1])
			var p1 := Vector2(poly[(i + 1) % poly.size()][0], poly[(i + 1) % poly.size()][1])
			var steps := maxi(1, ceili(p0.distance_to(p1) / SPLIT))
			for k: int in steps:
				var p := p0.lerp(p1, float(k) / steps)
				out.append(_push(p, center, noise, k == 0))
		a["polygon"] = out
		a["rect"] = _bounds(out)
		changed += 1
	return changed


static func _push(p: Vector2, center: Vector2, noise: FastNoiseLite, corner: bool) -> Array:
	var away := Vector2(maxf(absf(p.x) - CORE, 0.0), maxf(absf(p.y) - CORE, 0.0)).length()
	var w := smoothstep(KEEP, KEEP + 120.0, away)
	if w <= 0.0 or corner and away < KEEP:
		return [snappedf(p.x, 0.1), snappedf(p.y, 0.1)]
	var amount := lerpf(PUSH_MIN, PUSH_MAX, 0.5 + 0.5 * noise.get_noise_2d(p.x, p.y)) * w
	var q := p + (p - center).normalized() * amount
	return [snappedf(q.x, 0.1), snappedf(q.y, 0.1)]


static func _bounds(poly: Array) -> Array:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for q: Array in poly:
		lo = Vector2(minf(lo.x, q[0]), minf(lo.y, q[1]))
		hi = Vector2(maxf(hi.x, q[0]), maxf(hi.y, q[1]))
	return [lo.x, lo.y, hi.x, hi.y]
