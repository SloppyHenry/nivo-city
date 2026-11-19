class_name ConformedHeight
extends GroundHeight
## Gelände, das sich an die Straßen anpasst (Einschnitte und Dämme).
##
## Unter jeder Straße und einem Bankett daneben liegt der Boden auf
## Fahrbahnhöhe. Daneben darf das Gelände je Meter Abstand höchstens
## [const SLOPE] m von der Fahrbahn abweichen: Ein Hang darüber wird zur
## Einschnittsböschung abgetragen, eine Senke darunter zum Damm aufgeschüttet,
## wie im Straßenbau. Mehrere Straßen schneiden ihre Böschungskegel; der Fuß
## der Böschung geht weich in den natürlichen Hang über.

## Breite des ebenen Banketts neben der Fahrbahn in m.
const SHOULDER := 3.0
## Böschungsneigung (Höhe je Meter); 1,0 = 1:1 wie übliche Hangeinschnitte.
## Muss steiler sein als der Hang (bis ≈ 0,5), sonst endet die Böschung nie.
const SLOPE := 1.0
## Reichweite des Böschungskegels in m; danach weitet er sich auf FADE m steil
## auf, damit er am Rand nicht abbricht.
const REACH := 40.0
const FADE := 15.0
## Rundung am Böschungsfuß und an der Oberkante in m.
const ROUND := 3.0
## Zellgröße des Suchrasters in m.
const CELL := 64.0

## Natürliches Gelände.
var base: GroundHeight
## Rasterzelle -> Liste von [a: Vector3, b: Vector3, half: float].
var _cells: Dictionary = {}


## Gelände [base], angepasst an alle Straßen, Wege und Treppen aus [plan].
static func create(plan: StreetPlanData, ground: GroundHeight) -> ConformedHeight:
	var c := ConformedHeight.new()
	c.base = ground
	for r: StreetPlanData.Poly in plan.roads:
		var half := StreetGraph.road_half(r.cls) + StreetGraph.SIDEWALK_WIDTH[r.cls]
		for j: int in r.points.size() - 1:
			c._insert(r.points[j], r.points[j + 1], half)
	return c


## Höhe an (x, z): natürlicher Hang, begrenzt auf die Böschungskegel aller
## nahen Straßen. Auf der Fahrbahn (Abstand 0) exakt die Fahrbahnhöhe.
func height_at(x: float, z: float) -> float:
	var nat := base.height_at(x, z)
	var p := Vector2(x, z)
	var lo := -INF
	var hi := INF
	var near := INF
	for seg: Array in _cells.get(Vector2i(floori(x / CELL), floori(z / CELL)), []):
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		var a2 := Vector2(a.x, a.z)
		var ab := Vector2(b.x, b.z) - a2
		var t := clampf((p - a2).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
		var out := maxf(p.distance_to(a2 + ab * t) - float(seg[2]) - SHOULDER, 0.0)
		if out > REACH + FADE:
			continue
		var y := lerpf(a.y, b.y, t)
		var fade := 2.0 * pow(maxf(out - REACH, 0.0), 2.0)
		lo = maxf(lo, y - SLOPE * out - fade)
		hi = minf(hi, y + SLOPE * out + fade)
		near = minf(near, out)
	if near == INF:
		return nat
	if lo > hi:
		return (lo + hi) * 0.5
	var k := minf(ROUND, near * 0.5)
	return _smin(_smax(nat, lo, k), hi, k)


## Weiches Maximum mit Rundungsbreite [k] (k = 0: hartes Maximum).
static func _smax(a: float, b: float, k: float) -> float:
	if k <= 1e-6:
		return maxf(a, b)
	var h := clampf(0.5 + 0.5 * (a - b) / k, 0.0, 1.0)
	return lerpf(b, a, h) + k * h * (1.0 - h) * 0.5


static func _smin(a: float, b: float, k: float) -> float:
	return -_smax(-a, -b, k)


## Segment in alle Zellen eintragen, die seine Einflussweite berührt.
func _insert(a: Vector3, b: Vector3, half: float) -> void:
	var reach := half + SHOULDER + REACH + FADE
	var lo := Vector2(minf(a.x, b.x), minf(a.z, b.z)) - Vector2.ONE * reach
	var hi := Vector2(maxf(a.x, b.x), maxf(a.z, b.z)) + Vector2.ONE * reach
	for cx: int in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
		for cz: int in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
			var key := Vector2i(cx, cz)
			if not _cells.has(key):
				_cells[key] = []
			_cells[key].append([a, b, half])
