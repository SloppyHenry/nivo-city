class_name GraphLampLayout
extends RefCounted
## Lamps on the [StreetGraph]: on both sides of every street with a
## sidewalk, staggered, spacing per street class; only on the sidewalk and not in
## the junction areas. Type per class: main streets double lamp, grid
## standard, the rest old lamp. Pure, testable.

## Lamp spacing per side (m) per class; missing classes get none.
const SPACING := {
	StreetGraph.Class.MAIN: 22.0,
	StreetGraph.Class.BOULEVARD: 22.0,
	StreetGraph.Class.COLLECTOR: 24.0,
	StreetGraph.Class.GRID: 26.0,
	StreetGraph.Class.RESIDENTIAL: 30.0,
}
## Distance of the first/last lamp from the edge of the junction area.
const END_CLEAR := 5.0
## No two lamps closer than this (m): where spans, junction arms or parallel
## carriageways meet, the later lamp is dropped instead of standing right behind another.
const MIN_SPACING := 8.0
## Distance of the pole from the outer (building-side) edge of the sidewalk.
const OUTER_INSET := 0.5
## Pole radius kept out of door zones (m).
const DOOR_RADIUS := 0.4


## All lamps of the graph.
static func build(graph: StreetGraph) -> LampLayout:
	var layout := LampLayout.new()
	for sp: StreetSpans.Span in StreetSpans.all(graph):
		var e := graph.edges[sp.edge]
		if not SPACING.has(e.cls) or StreetGraph.SIDEWALK_WIDTH[e.cls] <= 0.0:
			continue
		_add_edge(layout, graph, e, sp.s0 + END_CLEAR, sp.s1 - END_CLEAR)
	return layout


## Staggered rows left and right of the edge between [s0] and [s1].
static func _add_edge(
	layout: LampLayout, graph: StreetGraph, e: StreetGraph.Edge, s0: float, s1: float
) -> void:
	var step: float = SPACING[e.cls]
	if s1 - s0 < step * 0.5:
		return
	var n := maxi(1, roundi((s1 - s0) / step))
	var seg := (s1 - s0) / float(n)
	var off := StreetGraph.band_half(e.cls) - OUTER_INSET
	for side: float in [-1.0, 1.0]:
		var phase := 0.25 if side < 0.0 else 0.75
		for k: int in n:
			var s := s0 + (float(k) + phase) * seg
			var f: Array = StreetSpans.frame_at(e, s, side * off)
			var left: Vector3 = f[2]
			if not layout.has_near(f[0], MIN_SPACING) and not _on_road(graph, f[0]):
				var lie := LampLayout.lie_of(e.points, s, StreetLamps.GROUND_RADIUS)
				layout.add(f[0], -left * side, kind_for(e.cls), lie)


## Lamp type per street class: the box lantern of the look reference lines the
## ordinary grid streets, the arm lamps stay on the larger roads.
static func kind_for(cls: int) -> LampLayout.Kind:
	match cls:
		StreetGraph.Class.MAIN, StreetGraph.Class.BOULEVARD:
			return LampLayout.Kind.DOUBLE
		StreetGraph.Class.COLLECTOR:
			return LampLayout.Kind.STANDARD
		StreetGraph.Class.GRID:
			return LampLayout.Kind.BOX
	return LampLayout.Kind.OLD


## At the outer edge a pole can reach into the roadway of a neighbouring street (bends,
## close parallel streets): such lamps are dropped.
static func _on_road(graph: StreetGraph, at: Vector3) -> bool:
	var p := Vector2(at.x, at.z)
	var i := graph.nearest_edge(p)
	var half := StreetGraph.road_half(graph.edges[i].cls) + StreetRules.CURB_WIDTH
	return StreetGraph.polyline_distance(p, graph.edges[i].points) <= half


## Copy of [param layout] without poles in front of entrances ([DoorClearance]): a pole
## moves along the sidewalk (perpendicular to its arm) or is dropped.
static func clear_of_doors(layout: LampLayout, doors: DoorClearance) -> LampLayout:
	if doors.count() == 0:
		return layout
	var out := LampLayout.new()
	for i: int in layout.positions.size():
		var p := layout.positions[i]
		var f := layout.facings[i]
		var along := Vector3(-f.z, 0.0, f.x).normalized()
		var at := func(ds: float) -> Vector3: return p + along * ds
		var ds := doors.shifted(at, DOOR_RADIUS)
		if is_nan(ds):
			continue
		var q: Vector3 = at.call(ds)
		if ds == 0.0 or not out.has_near(q, MIN_SPACING):
			out.add(q, f, layout.kinds[i], layout.lies[i])
	return out
