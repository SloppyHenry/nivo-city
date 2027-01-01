class_name PathCrossings
extends RefCounted
## Paths that run into a street ([PathMesher]). Path and street have a profile each, so where
## they meet at an acute angle on a slope the path could lie on top of the roadway, above what
## wheels stand on. Within the roadway it goes down to the street, just below the asphalt.

## Cell size of the search grid in m.
const CELL := 32.0
## Spacing of the points looked at along a path in m.
const STEP := 2.0
## Beyond the edges of street and path the path still keeps down (m).
const RIM := 0.5
## Streets further below than this belong to another level (m): the path is a bridge over them.
const LEVEL := 0.5

## Cell -> list of [a: Vector3, b: Vector3, half width].
var _cells := {}


static func create(plan: StreetPlanData) -> PathCrossings:
	var out := PathCrossings.new()
	for r: StreetPlanData.Poly in plan.roads:
		if not StreetGraph.GRAPH_CLASSES.has(r.cls):
			continue
		for i: int in r.points.size() - 1:
			out._insert(r.points[i], r.points[i + 1], StreetGraph.road_half(r.cls))
	return out


func _insert(a: Vector3, b: Vector3, half: float) -> void:
	var box := Rect2(a.x, a.z, 0.0, 0.0).expand(Vector2(b.x, b.z)).grow(half)
	for cx: int in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
		for cz: int in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
			(_cells.get_or_add(Vector2i(cx, cz), []) as Array).append([a, b, half])


## Path line [param points] with half width [param half], lowered where it lies on a street;
## the same line if it does so nowhere.
func lowered(points: Array[Vector3], half: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var any := false
	for i: int in points.size() - 1:
		var n := maxi(1, ceili(points[i].distance_to(points[i + 1]) / STEP))
		var line: Array[Vector3] = []
		var down: Array[bool] = []
		for k: int in n + 1:
			var p := points[i].lerp(points[i + 1], float(k) / n)
			var y := _height(p, half + RIM)
			down.append(y < p.y)
			line.append(Vector3(p.x, y, p.z))
		for k: int in n:
			if k == 0 or down[k - 1] or down[k] or down[k + 1]:
				out.append(line[k])
		any = any or down.has(true)
		if i == points.size() - 2:
			out.append(line[n])
	return out if any else points


## Height of the lowest street of this level within [param reach] of its roadway, at most p.y.
func _height(p: Vector3, reach: float) -> float:
	var y := p.y
	var at := Vector2(p.x, p.z)
	var lo := Vector2i(((at - Vector2.ONE * reach) / CELL).floor())
	var hi := Vector2i(((at + Vector2.ONE * reach) / CELL).floor())
	for cx: int in range(lo.x, hi.x + 1):
		for cz: int in range(lo.y, hi.y + 1):
			for seg: Array in _cells.get(Vector2i(cx, cz), []):
				var a: Vector3 = seg[0]
				var b: Vector3 = seg[1]
				var ab := Vector2(b.x - a.x, b.z - a.z)
				var ap := at - Vector2(a.x, a.z)
				var t := clampf(ap.dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
				var street := lerpf(a.y, b.y, t)
				if (ap - ab * t).length() < reach + float(seg[2]) and p.y - street < LEVEL:
					y = minf(y, street)
	return y
