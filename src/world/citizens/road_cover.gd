class_name RoadCover
extends RefCounted
## Where the asphalt is: measures how much of a walking link lies on a roadway of about the
## same height (streets passing above or below do not count).

const CELL := 8.0
const SAMPLE := 0.75
## Margin (m) inside the asphalt edge before a point counts as on the road.
const MARGIN := 0.15
## Height difference (m) from which a road is another level.
const LEVEL := 2.5

## Road pieces: [from, to, half width, height].
var _segs: Array = []
var _grid := {}


func _init(sg: StreetGraph) -> void:
	for e: StreetGraph.Edge in sg.edges:
		var half := StreetGraph.road_half(e.cls) - MARGIN
		for j: int in e.points.size() - 1:
			_add(e.points[j], e.points[j + 1], half)


func _add(a: Vector3, b: Vector3, half: float) -> void:
	var k := _segs.size()
	var pa := Vector2(a.x, a.z)
	var pb := Vector2(b.x, b.z)
	_segs.append([pa, pb, half, (a.y + b.y) * 0.5])
	var box := Rect2(pa, Vector2.ZERO).expand(pb).grow(half)
	for cx: int in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
		for cz: int in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
			var key := Vector2i(cx, cz)
			if not _grid.has(key):
				_grid[key] = []
			(_grid[key] as Array).append(k)


## All pieces for the crowd in Rust: from xz, to xz, half width, height.
func data() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for s: Array in _segs:
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		out.append_array([a.x, a.y, b.x, b.y, float(s[2]), float(s[3])])
	return out


## Metres of the link [param a]-[param b] at height [param y] that lie on asphalt.
func over(a: Vector2, b: Vector2, y: float) -> float:
	var n := maxi(1, ceili(a.distance_to(b) / SAMPLE))
	var hit := 0
	for j: int in n + 1:
		if on_road(a.lerp(b, float(j) / float(n)), y):
			hit += 1
	return float(hit) * a.distance_to(b) / float(n + 1)


func on_road(p: Vector2, y: float) -> bool:
	for k: int in _grid.get(Vector2i(floori(p.x / CELL), floori(p.y / CELL)), []):
		var s: Array = _segs[k]
		if absf(float(s[3]) - y) > LEVEL:
			continue
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, s[0], s[1])) < float(s[2]):
			return true
	return false
