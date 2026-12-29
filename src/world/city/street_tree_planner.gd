class_name StreetTreePlanner
extends RefCounted
## Street trees: on both sidewalks of main, boulevard, collector and grid streets one
## tree centered between two lamps ([GraphLampLayout] places them at 0.25 and 0.75 of a
## section, the trees at 0.75 and 0.25 of the opposite side); on the boulevard median
## an avenue of trees with bushes in between. Trees never stand in front of an entrance
## ([DoorClearance]) nor on the roadway ([StreetCover]): they move along the sidewalk or are
## dropped. The narrower the street, the fewer trees. Pure and deterministic.

const CLASSES: Array[int] = [
	StreetGraph.Class.MAIN,
	StreetGraph.Class.BOULEVARD,
	StreetGraph.Class.COLLECTOR,
	StreetGraph.Class.GRID,
]
## One tree per this many lamp sections and side: an avenue on the wide streets, single
## trees on the narrow ones (their sidewalk is only 3 m wide).
const EVERY := {
	StreetGraph.Class.MAIN: 1,
	StreetGraph.Class.BOULEVARD: 1,
	StreetGraph.Class.COLLECTOR: 1,
	StreetGraph.Class.GRID: 2,
}
## Block trees (`neonpixel-blockbaeume`) in their neon versions; only the narrow forms, the wide
## ones stand in parks. Left out: the birch with neon wood, its orange crown looks brown at
## night. Snow cushions come from [SnowCaps].
const TREES: Array[String] = [
	"baeume/turmbaum_neon_laub",
	"baeume/turmbaum_neon_holz",
	"baeume/kapselbirke_neon_laub",
	"baeume/stufenbaum_mittel_neon_laub",
	"baeume/stufenbaum_mittel_neon_holz",
	"baeume/stufenbaum_mittel_luft_neon_laub",
	"baeume/stufenbaum_mittel_luft_neon_holz",
	"baeume/stufenbaum_schmal_neon_laub",
	"baeume/stufenbaum_schmal_neon_holz",
	"baeume/stufenbaum_schmal_luft_neon_laub",
	"baeume/stufenbaum_schmal_luft_neon_holz",
]
const MEDIAN_TREE := "baeume/stufenbaum_breit_luft_neon_laub"
const MEDIAN_BUSH := "pflanzen/busch_rund_neon"
## Compact urban tree scaling so crowns stay clear of facades, balconies and lanes.
const SIDEWALK_SCALE := Vector3(0.85, 0.90, 0.85)
const MEDIAN_SCALE := Vector3(0.95, 1.00, 0.95)
## Median: tree spacing (m) and free space at the ends (m).
const MEDIAN_STEP := 12.0
const MEDIAN_CLEAR := 10.0
const AREA := "STRASSENGRUEN"
## Crown/trunk radius kept out of door zones (m).
const DOOR_RADIUS := 1.0


## [param cover]: the built streets; null = only the street bands count. [param heights]: trees on
## streets with stored heights are marked, the terrain does not lift them once more.
static func plan(
	graph: StreetGraph,
	doors: DoorClearance = null,
	cover: StreetCover = null,
	heights: StoredHeights = null
) -> Array[GlbPlacement]:
	if doors == null:
		doors = DoorClearance.new()
	if heights == null:
		heights = StoredHeights.new()
	var out: Array[GlbPlacement] = []
	for sp: StreetSpans.Span in StreetSpans.all(graph):
		var e := graph.edges[sp.edge]
		if not CLASSES.has(e.cls) or not GraphLampLayout.SPACING.has(e.cls):
			continue
		var first := out.size()
		_sidewalks(out, e, sp, doors)
		if e.cls == StreetGraph.Class.BOULEVARD:
			_median(out, e, sp, doors)
		var lift := StreetMesher.Y_OFFSET + StreetMesher.SIDEWALK_LIFT
		for i: int in range(first, out.size()):
			out[i].on_profile = heights.at(_on_line(e, out[i].transform.origin))
			if out[i].on_profile:
				out[i].transform.origin.y += lift
			else:
				out[i].transform.origin.y = lift
	return out if cover == null else cover.keep_off(out)


## Point of the center line of [param e] beside [param p].
static func _on_line(e: StreetGraph.Edge, p: Vector3) -> Vector3:
	var near: Array = StreetGraph.closest_point_on_polyline(Vector2(p.x, p.z), e.points)
	var q: Vector2 = near[0]
	return Vector3(q.x, p.y, q.y)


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
	# Centered on the walkable sidewalk (between curb and outer edge).
	var off := (
		StreetGraph.road_half(e.cls)
		+ 0.5 * (StreetRules.CURB_WIDTH + StreetGraph.SIDEWALK_WIDTH[e.cls])
	)
	var every: int = EVERY[e.cls]
	for side: float in [-1.0, 1.0]:
		var phase := 0.75 if side < 0.0 else 0.25
		for k: int in range(0 if side < 0.0 else every / 2, n, every):
			var s := s0 + (float(k) + phase) * seg
			var at_s := func(ds: float) -> Vector3:
				return StreetSpans.frame_at(e, clampf(s + ds, s0, s1), side * off)[0]
			var ds := doors.shifted(at_s, DOOR_RADIUS)
			if is_nan(ds):
				continue
			var at: Vector3 = at_s.call(ds)
			out.append(_place(TREES[_hash(at) % TREES.size()], at, SIDEWALK_SCALE))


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
		var is_tree := i % 2 == 0
		out.append(
			_place(
				MEDIAN_TREE if is_tree else MEDIAN_BUSH,
				at,
				MEDIAN_SCALE if is_tree else Vector3.ONE
			)
		)
		s += MEDIAN_STEP * 0.5
		i += 1


static func _place(key: String, at: Vector3, tree_scale: Vector3 = Vector3.ONE) -> GlbPlacement:
	var p := GlbPlacement.new()
	p.group = key.get_slice("/", 0)
	p.model = key.get_slice("/", 1)
	var yaw := float(_hash(at) % 360) * PI / 180.0
	p.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(tree_scale), at)
	p.area_name = AREA
	return p


## Fixed value per spot (same map, same trees).
static func _hash(at: Vector3) -> int:
	return absi(hash(Vector2i(roundi(at.x * 10.0), roundi(at.z * 10.0))))
