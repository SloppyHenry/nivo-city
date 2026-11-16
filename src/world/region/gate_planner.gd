class_name GatePlanner
extends RefCounted
## Tore der Regionsstraßen (W2.5): Ein Wegende nahe dem Stadt-Raster (<= 150 m)
## schnapp auf die nächste Rasterstraße an der Rasterkante (die letzten 30 m
## gerade); ein Ende in einem Bezirk ohne Straßen endet an der Bezirksgrenze
## mit Drehschleife. Rein: arbeitet nur auf den Punkten der Pfade.

## Raster-Geometrie wie city_config_default.tres (17 x 17, 44 m Abstand, ±452).
const GRID_HALF := 452.0
const SPACING := 44.0
const SNAP_DIST := 150.0
const STRAIGHT := 30.0
const LOOP_RADIUS := 12.0
const LOOP_POINTS := 8


## Das Ergebnis je Wegende.
class Gate:
	extends RefCounted
	var path: RoadPath
	var at_start: bool = false
	var snapped: bool = false
	var loop: bool = false
	var point: Vector2 = Vector2.ZERO


## Wendet alle Tore an; liefert ein Gate je Wegende (Anfang und Ende je Pfad).
static func apply(paths: Array[RoadPath], data: WorldMapData) -> Array[Gate]:
	var gates: Array[Gate] = []
	for path: RoadPath in paths:
		gates.append(_gate(path, data, true))
		gates.append(_gate(path, data, false))
	return gates


## Abstand eines Punktes zum Rechteck.
static func rect_distance(rect: Rect2, p: Vector2) -> float:
	var c := Vector2(
		clampf(p.x, rect.position.x, rect.end.x), clampf(p.y, rect.position.y, rect.end.y)
	)
	return p.distance_to(c)


## Straßenlinie im Raster: Koordinate auf -452 + k * SPACING gerundet.
static func _street_coord(value: float, rect: Rect2) -> float:
	return clampf(snappedf(value + GRID_HALF, SPACING) - GRID_HALF, rect.position.x, rect.end.x)


## Torpunkt auf der Rasterkante bzw. nächsten Straßenlinie im Raster.
static func snap_to_grid(p: Vector2, rect: Rect2) -> Vector2:
	if rect.has_point(p):
		var sx := _street_coord(p.x, rect)
		var sz := _street_coord(p.y, rect)
		if absf(p.x - sx) <= absf(p.y - sz):
			return Vector2(sx, p.y)
		return Vector2(p.x, sz)
	# außen: die Kante der Achse mit dem größeren Betrag
	if absf(p.x) >= absf(p.y):
		var x := rect.end.x if p.x > 0.0 else rect.position.x
		return Vector2(x, _street_coord(p.y, rect))
	var z := rect.end.y if p.y > 0.0 else rect.position.y
	return Vector2(_street_coord(p.x, rect), z)


## Ein Wegende: snappen oder Drehschleife oder unberührt.
static func _gate(path: RoadPath, data: WorldMapData, at_start: bool) -> Gate:
	var gate := Gate.new()
	gate.path = path
	gate.at_start = at_start
	var end := path.point_at(0.0 if at_start else path.length())
	var p := Vector2(end.x, end.z)
	var rect := Rect2(-GRID_HALF, -GRID_HALF, 2.0 * GRID_HALF, 2.0 * GRID_HALF)
	var dist := rect_distance(rect, p)
	if dist <= SNAP_DIST:
		var g := snap_to_grid(p, rect)
		_rebuild_end(path, at_start, g, rect.has_point(p))
		gate.snapped = true
		gate.point = g
	elif _in_district(p, data):
		var b := _boundary_point(path, data, at_start)
		_rebuild_loop(path, at_start, b)
		gate.loop = true
		gate.point = b
	else:
		gate.point = p
	return gate


## Liegt der Punkt in einem Bezirk (außer dem Raster selbst)?
static func _in_district(p: Vector2, data: WorldMapData) -> bool:
	if data.is_inside_flat(p.x, p.y):
		return false
	for district: WorldMapTypes.District in data.districts:
		if Geometry2D.is_point_in_polygon(p, district.polygon):
			return true
	return false


## Punkt, an dem der Weg den Bezirk verlässt (letzter Punkt innen, von Ende aus).
static func _boundary_point(path: RoadPath, data: WorldMapData, at_start: bool) -> Vector2:
	var pts := path.points
	var n := pts.size()
	var i := 0 if at_start else n - 1
	var step := 1 if at_start else -1
	while i >= 0 and i < n:
		var p := Vector2(pts[i].x, pts[i].z)
		if _in_district(p, data):
			return p
		i += step
	return Vector2(pts[clampi(i, 0, n - 1)].x, pts[clampi(i, 0, n - 1)].z)


## Wegende auf [gate] umbauen: Punkte innerhalb der letzten 30 m weg, dann
## Ansatz- und Torpunkt anhängen (bzw. bei innen nur den Torpunkt).
static func _rebuild_end(path: RoadPath, at_start: bool, gate: Vector2, inside: bool) -> void:
	var pts := path.points
	var keep := PackedVector3Array()
	if at_start:
		for i: int in range(pts.size()):
			if path.arc_of(i) >= STRAIGHT:
				keep.append(pts[i])
		keep.insert(0, _gate_point(gate, pts[0].y))
		if not inside:
			var out := gate.normalized() * STRAIGHT
			keep.insert(0, _gate_point(gate + out, pts[0].y))
	else:
		var limit := path.length() - STRAIGHT
		for i: int in range(pts.size()):
			if path.arc_of(i) <= limit:
				keep.append(pts[i])
		keep.append(_gate_point(gate, pts[pts.size() - 1].y))
		if not inside:
			var out := gate.normalized() * STRAIGHT
			keep.insert(keep.size() - 1, _gate_point(gate + out, pts[pts.size() - 1].y))
	path.points = keep
	path.invalidate()


## Wegende an [b] mit Drehschleife: Punkte bis b kürzen, Kreisbogen anhängen.
## Beim Anfang wird der Weg gedreht, ans Ende gebaut und zurückgedreht.
static func _rebuild_loop(path: RoadPath, at_start: bool, b: Vector2) -> void:
	if at_start:
		path.points.reverse()
		_rebuild_loop(path, false, b)
		path.points.reverse()
		path.invalidate()
		return
	var pts := path.points
	var keep := PackedVector3Array()
	for i: int in range(pts.size()):
		keep.append(pts[i])
		if Vector2(pts[i].x, pts[i].z).distance_to(b) <= 0.01:
			break
	keep.append(Vector3(b.x, pts[pts.size() - 1].y, b.y))
	var end := keep[keep.size() - 1]
	var tangent := end - keep[maxi(keep.size() - 2, 0)]
	if tangent.length() < 0.001:
		tangent = Vector3(1.0, 0.0, 0.0)
	tangent = tangent.normalized()
	var center := end + tangent * LOOP_RADIUS
	for k: int in range(1, LOOP_POINTS + 1):
		var a := TAU * float(k) / float(LOOP_POINTS)
		keep.append(
			Vector3(center.x + cos(a) * LOOP_RADIUS, end.y, center.z + sin(a) * LOOP_RADIUS)
		)
	path.points = keep
	path.invalidate()


## Torpunkt als Vector3 mit gegebener Höhe.
static func _gate_point(gate: Vector2, y: float) -> Vector3:
	return Vector3(gate.x, y, gate.y)
