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
## Distance of the pole from the curb (on the sidewalk).
const CURB_INSET := 0.7


## All lamps of the graph.
static func build(graph: StreetGraph) -> LampLayout:
	var layout := LampLayout.new()
	for sp: StreetSpans.Span in StreetSpans.all(graph):
		var e := graph.edges[sp.edge]
		if not SPACING.has(e.cls) or StreetGraph.SIDEWALK_WIDTH[e.cls] <= 0.0:
			continue
		_add_edge(layout, e, sp.s0 + END_CLEAR, sp.s1 - END_CLEAR)
	return layout


## Staggered rows left and right of the edge between [s0] and [s1].
static func _add_edge(layout: LampLayout, e: StreetGraph.Edge, s0: float, s1: float) -> void:
	var step: float = SPACING[e.cls]
	if s1 - s0 < step * 0.5:
		return
	var n := maxi(1, roundi((s1 - s0) / step))
	var seg := (s1 - s0) / float(n)
	var off := StreetGraph.road_half(e.cls) + CURB_INSET
	for side: float in [-1.0, 1.0]:
		var phase := 0.25 if side < 0.0 else 0.75
		for k: int in n:
			var f: Array = StreetSpans.frame_at(e, s0 + (float(k) + phase) * seg, side * off)
			var left: Vector3 = f[2]
			if not layout.has_near(f[0], MIN_SPACING):
				layout.add(f[0], -left * side, kind_for(e.cls))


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
