class_name StreetTreePlanner
extends RefCounted
## Street trees: on both sidewalks of main, boulevard, collector and grid streets one
## tree centered between two lamps ([GraphLampLayout] places them at 0.25 and 0.75 of a
## section, the trees at 0.75 and 0.25 of the opposite side); on the boulevard median
## an avenue of trees with bushes in between. Trees never stand in front of an entrance
## ([DoorClearance]): they move along the sidewalk or are dropped. Pure and deterministic.

const CLASSES: Array[int] = [
	StreetGraph.Class.MAIN,
	StreetGraph.Class.BOULEVARD,
	StreetGraph.Class.COLLECTOR,
	StreetGraph.Class.GRID,
]
## Soft-voxel street trees; `_s0` = no snow, [TreeSnow] swaps to _s1.._s3 as snow settles.
const TREES: Array[String] = [
	"baeume/stadtlinde_s0",
	"baeume/stadtplatane_s0",
	"baeume/kugelahorn_s0",
	"baeume/zierkirsche_s0"
]
const MEDIAN_TREE := "baeume/stadtlinde_s0"
const MEDIAN_BUSH := "buesche/kugelbusch"
## Distance of the tree axis from the curb (m), a bit farther than the lamps.
const CURB_INSET := 1.0
## Median: tree spacing (m) and free space at the ends (m).
const MEDIAN_STEP := 12.0
const MEDIAN_CLEAR := 10.0
const AREA := "STRASSENGRUEN"
## Crown/trunk radius kept out of door zones (m).
const DOOR_RADIUS := 1.0


static func plan(graph: StreetGraph, doors: DoorClearance = null) -> Array[GlbPlacement]:
	if doors == null:
		doors = DoorClearance.new()
	var out: Array[GlbPlacement] = []
	for sp: StreetSpans.Span in StreetSpans.all(graph):
		var e := graph.edges[sp.edge]
		if not CLASSES.has(e.cls) or not GraphLampLayout.SPACING.has(e.cls):
			continue
		_sidewalks(out, e, sp, doors)
		if e.cls == StreetGraph.Class.BOULEVARD:
			_median(out, e, sp, doors)
	return out


static func _sidewalks(
	out: Array[GlbPlacement], e: StreetGraph.Edge, sp: StreetSpans.Span, doors: DoorClearance
) -> void:
	var s0 := sp.s0 + GraphLampLayout.END_CLEAR
	var s1 := sp.s1 - GraphLampLayout.END_CLEAR
	var step: float = GraphLampLayout.SPACING[e.cls]
	if s1 - s0 < step * 0.5:
		return
	var n := maxi(1, roundi((s1 - s0) / step))
	var seg := (s1 - s0) / float(n)
	var off := StreetGraph.road_half(e.cls) + CURB_INSET
	for side: float in [-1.0, 1.0]:
		var phase := 0.75 if side < 0.0 else 0.25
		for k: int in n:
			var s := s0 + (float(k) + phase) * seg
			var at_s := func(ds: float) -> Vector3:
				return StreetSpans.frame_at(e, clampf(s + ds, s0, s1), side * off)[0]
			var ds := doors.shifted(at_s, DOOR_RADIUS)
			if is_nan(ds):
				continue
			var at: Vector3 = at_s.call(ds)
			out.append(_place(TREES[_hash(at) % TREES.size()], at))


static func _median(
	out: Array[GlbPlacement], e: StreetGraph.Edge, sp: StreetSpans.Span, doors: DoorClearance
) -> void:
	var s := sp.s0 + MEDIAN_CLEAR
	var i := 0
	while s <= sp.s1 - MEDIAN_CLEAR:
		var at: Vector3 = StreetSpans.frame_at(e, s, 0.0)[0]
		if doors.blocks(at, DOOR_RADIUS):
			s += MEDIAN_STEP * 0.5
			i += 1
			continue
		out.append(_place(MEDIAN_TREE if i % 2 == 0 else MEDIAN_BUSH, at))
		s += MEDIAN_STEP * 0.5
		i += 1


static func _place(key: String, at: Vector3) -> GlbPlacement:
	var p := GlbPlacement.new()
	p.group = key.get_slice("/", 0)
	p.model = key.get_slice("/", 1)
	var yaw := float(_hash(at) % 360) * PI / 180.0
	p.transform = Transform3D(Basis(Vector3.UP, yaw), at)
	p.area_name = AREA
	return p


## Fixed value per spot (same map, same trees).
static func _hash(at: Vector3) -> int:
	return absi(hash(Vector2i(roundi(at.x * 10.0), roundi(at.z * 10.0))))
