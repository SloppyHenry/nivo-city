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
## Alleys (class LANE) have no AI cars and no kerb: people walk along the house fronts on a
## strip this wide (m); only the middle is a roadway for them.
const ALLEY_EDGE := 1.4
## Where an alley opens into a street the sidewalk leads across: no roadway within this (m)
## of the end of the alley.
const ALLEY_MOUTH := 1.5
## Longest straight piece (m) an alley's middle is cut into.
const ALLEY_STEP := 6.0

## Road pieces: [from, to, half width, height].
var _segs: Array = []
var _grid := {}


## [param walkers]: as people on foot see it, alleys only with their middle.
func _init(sg: StreetGraph, walkers := false) -> void:
	if walkers:
		_add_alleys(sg)
	for e: StreetGraph.Edge in sg.edges:
		if walkers and e.cls == StreetGraph.Class.LANE:
			continue
		var half := StreetGraph.road_half(e.cls) - MARGIN
		for j: int in e.points.size() - 1:
			_add(e.points[j], e.points[j + 1], half)


func _add_alleys(sg: StreetGraph) -> void:
	for sp: StreetSpans.Span in StreetSpans.all(sg):
		var e := sg.edges[sp.edge]
		var from := sp.s0 + ALLEY_MOUTH
		var to := sp.s1 - ALLEY_MOUTH
		if e.cls != StreetGraph.Class.LANE or to <= from:
			continue
		var n := maxi(1, ceili((to - from) / ALLEY_STEP))
		var last: Vector3 = StreetSpans.frame_at(e, from, 0.0)[0]
		for j: int in range(1, n + 1):
			var p: Vector3 = StreetSpans.frame_at(e, lerpf(from, to, float(j) / n), 0.0)[0]
			_add(last, p, StreetGraph.road_half(e.cls) - ALLEY_EDGE)
			last = p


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
