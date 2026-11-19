class_name GraphLampLayout
extends RefCounted
## Laternen auf dem neuen [StreetGraph] (E4 S3.1): beidseits jeder Straße mit
## Gehweg, versetzt, Abstand je Straßenklasse; nur auf dem Gehweg und nicht in
## den Kreuzungsflächen. Art je Klasse: Hauptstraßen Doppellaterne, Raster
## Standard, Rest alte Laterne. Rein, testbar.

## Laternenabstand je Seite (m) je Klasse; fehlende Klassen bekommen keine.
const SPACING := {
	StreetGraph.Class.MAIN: 22.0,
	StreetGraph.Class.BOULEVARD: 22.0,
	StreetGraph.Class.COLLECTOR: 24.0,
	StreetGraph.Class.GRID: 26.0,
	StreetGraph.Class.RESIDENTIAL: 30.0,
}
## Abstand der ersten/letzten Laterne vom Rand der Kreuzungsfläche.
const END_CLEAR := 5.0
## Abstand des Mastes von der Bordsteinkante (auf dem Gehweg).
const CURB_INSET := 0.7


## Alle Laternen des Graphen.
static func build(graph: StreetGraph) -> LampLayout:
	var layout := LampLayout.new()
	for sp: StreetSpans.Span in StreetSpans.all(graph):
		var e := graph.edges[sp.edge]
		if not SPACING.has(e.cls) or StreetGraph.SIDEWALK_WIDTH[e.cls] <= 0.0:
			continue
		_add_edge(layout, e, sp.s0 + END_CLEAR, sp.s1 - END_CLEAR)
	return layout


## Versetzte Reihen links und rechts der Kante zwischen [s0] und [s1].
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
			layout.add(f[0], -left * side, kind_for(e.cls))


## Laternenart je Straßenklasse.
static func kind_for(cls: int) -> LampLayout.Kind:
	match cls:
		StreetGraph.Class.MAIN, StreetGraph.Class.BOULEVARD:
			return LampLayout.Kind.DOUBLE
		StreetGraph.Class.COLLECTOR, StreetGraph.Class.GRID:
			return LampLayout.Kind.STANDARD
	return LampLayout.Kind.OLD
