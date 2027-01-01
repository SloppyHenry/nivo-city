class_name PathMesher
extends RefCounted
## Pure geometry of the car-free paths: park path (FOOTPATH),
## gravel path (GRAVEL), forest path (FOREST). One flat band per path in
## class width, no curb, no markings. Nivo City style via the
## edges: park path a continuous light line, gravel path glowing stones at
## intervals, forest path single glowing mushrooms, staggered left/right.

## Classes built here.
const CLASSES: Array[int] = [
	StreetGraph.Class.FOOTPATH, StreetGraph.Class.GRAVEL, StreetGraph.Class.FOREST
]
## Height of the path surface above the terrain.
const LIFT := 0.03
## Width of the glowing edges.
const GLOW_WIDTH := 0.12
## Interval of the glowing stones (gravel) and glowing mushrooms (forest) in m.
const STONE_STEP := 2.0
const MUSHROOM_STEP := 5.0
## Edge length of a glowing stone / glowing mushroom in m.
const DOT := 0.25
## Forest and gravel paths are drawn this much wider on both sides (m): the shader leaves an
## uneven rim (path_ground.gdshader) or draws them without it (path_plain.gdshader).
const RIM := 0.5


## Surfaces per class: class -> {"surface": Surface, "glow": Surface}.
static func build(plan: StreetPlanData) -> Dictionary:
	var out := {}
	for cls: int in CLASSES:
		out[cls] = {"surface": StreetMesher.Surface.new(), "glow": StreetMesher.Surface.new()}
	for road: StreetPlanData.Poly in _paths(plan):
		var half := StreetGraph.road_half(road.cls)
		_band(out[road.cls]["surface"], road, half)
		_glow(out[road.cls]["glow"], road.cls, road.points, half)
	return out


## The path itself; forest and gravel with the distance from the middle in UV.x and
## its direction (angle in the xz plane, the same turn for a whole quad) in UV.y.
static func _band(surf: StreetMesher.Surface, road: StreetPlanData.Poly, half: float) -> void:
	if road.cls == StreetGraph.Class.FOOTPATH:
		StreetMesher.ribbon(surf, road.points, -half, half, LIFT)
		return
	var first := surf.verts.size()
	var wide := half + RIM
	StreetMesher.ribbon(surf, road.points, -wide, wide, LIFT)
	for i: int in range(first, surf.verts.size(), 4):  # quads: low, high, high, low side
		var low := _angle(surf.verts[i], surf.verts[i + 1])
		var high := low + angle_difference(low, _angle(surf.verts[i + 3], surf.verts[i + 2]))
		for k: int in 4:
			surf.uvs[i + k] = Vector2(wide if k == 1 or k == 2 else -wide, low if k < 2 else high)


static func _angle(from: Vector3, to: Vector3) -> float:
	return atan2(to.z - from.z, to.x - from.x)


## The paths of [param plan] as drawn: below the streets they run into ([PathCrossings]).
static func _paths(plan: StreetPlanData) -> Array[StreetPlanData.Poly]:
	var out: Array[StreetPlanData.Poly] = []
	var crossings: PathCrossings = null
	for road: StreetPlanData.Poly in plan.roads:
		if not CLASSES.has(road.cls) or road.points.size() < 2:
			continue
		if crossings == null:
			crossings = PathCrossings.create(plan)
		var path := StreetPlanData.Poly.new()
		path.cls = road.cls
		path.points = crossings.lowered(road.points, StreetGraph.road_half(road.cls))
		out.append(path)
	return out


static func _glow(surf: StreetMesher.Surface, cls: int, pts: Array[Vector3], half: float) -> void:
	var y := LIFT + 0.01
	match cls:
		StreetGraph.Class.FOOTPATH:
			StreetMesher.ribbon(surf, pts, half - GLOW_WIDTH, half, y)
			StreetMesher.ribbon(surf, pts, -half, -half + GLOW_WIDTH, y)
		StreetGraph.Class.GRAVEL:
			_dots(surf, pts, STONE_STEP, half - DOT, true)
		StreetGraph.Class.FOREST:
			_dots(surf, pts, MUSHROOM_STEP, half + DOT * 2.0, false)


## Small glowing squares at interval [step] at distance [lat] from the center; [both]
## = both sides at once, otherwise alternating.
static func _dots(
	surf: StreetMesher.Surface, pts: Array[Vector3], step: float, lat: float, both: bool
) -> void:
	var length := StreetMesher.path_length(pts)
	var k := 0
	var s := step * 0.5
	while s < length:
		var at := StreetMesher.point_at(pts, s)
		var side := 1.0 if k % 2 == 0 else -1.0
		_square(surf, at, lat * side)
		if both:
			_square(surf, at, -lat * side)
		s += step
		k += 1


static func _square(surf: StreetMesher.Surface, at: Array, lat: float) -> void:
	var p: Vector3 = at[0]
	var d: Vector2 = at[1]
	var n := Vector2(-d.y, d.x)
	var c := Vector2(p.x, p.z) + n * lat
	var h := DOT * 0.5
	var y := p.y + LIFT + 0.02
	var q: Array[Vector3] = []
	for o: Vector2 in [Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h)]:
		var v := c + d * o.x + n * o.y
		q.append(Vector3(v.x, y, v.y))
	surf.add_quad(q[0], q[1], q[2], q[3])
