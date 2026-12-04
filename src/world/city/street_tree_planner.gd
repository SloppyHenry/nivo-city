class_name StreetTreePlanner
extends RefCounted
## Straßenbäume (E8): auf beiden Gehwegen von Haupt-, Boulevard-, Sammel- und Rasterstraßen je ein
## Baum mittig zwischen zwei Laternen ([GraphLampLayout] steht bei 0,25 und 0,75 eines
## Abschnitts, die Bäume bei 0,75 und 0,25 der Gegenseite), auf dem Boulevard-Mittelstreifen
## eine Allee aus Bäumen mit Büschen dazwischen. Rein und deterministisch.

const CLASSES: Array[int] = [
	StreetGraph.Class.MAIN,
	StreetGraph.Class.BOULEVARD,
	StreetGraph.Class.COLLECTOR,
	StreetGraph.Class.GRID,
]
const TREES: Array[String] = ["baeume/strassenbaum", "baeume/linde", "baeume/platane"]
const MEDIAN_TREE := "baeume/linde"
const MEDIAN_BUSH := "buesche/kugelbusch"
## Abstand der Baumachse von der Bordsteinkante (m), etwas weiter als die Laternen.
const CURB_INSET := 1.0
## Mittelstreifen: Abstand der Bäume (m) und Freiraum an den Enden (m).
const MEDIAN_STEP := 12.0
const MEDIAN_CLEAR := 10.0
const AREA := "STRASSENGRUEN"


static func plan(graph: StreetGraph) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	for sp: StreetSpans.Span in StreetSpans.all(graph):
		var e := graph.edges[sp.edge]
		if not CLASSES.has(e.cls) or not GraphLampLayout.SPACING.has(e.cls):
			continue
		_sidewalks(out, e, sp)
		if e.cls == StreetGraph.Class.BOULEVARD:
			_median(out, e, sp)
	return out


static func _sidewalks(out: Array[GlbPlacement], e: StreetGraph.Edge, sp: StreetSpans.Span) -> void:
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
			var f: Array = StreetSpans.frame_at(e, s0 + (float(k) + phase) * seg, side * off)
			var at: Vector3 = f[0]
			out.append(_place(TREES[_hash(at) % TREES.size()], at))


static func _median(out: Array[GlbPlacement], e: StreetGraph.Edge, sp: StreetSpans.Span) -> void:
	var s := sp.s0 + MEDIAN_CLEAR
	var i := 0
	while s <= sp.s1 - MEDIAN_CLEAR:
		var at: Vector3 = StreetSpans.frame_at(e, s, 0.0)[0]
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


## Fester Wert je Stelle (gleiche Karte, gleiche Bäume).
static func _hash(at: Vector3) -> int:
	return absi(hash(Vector2i(roundi(at.x * 10.0), roundi(at.z * 10.0))))
