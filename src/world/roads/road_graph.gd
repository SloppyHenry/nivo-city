class_name RoadGraph
extends RefCounted
## Fahrgraph der Kreuzungen für KI-Autos.
##
## Rein und testbar: Nachbarschaft, Fahrtrichtungen, Rechtsverkehr-Spuren,
## Abbiegekurven und Fahrstrecken, alles in der xz-Ebene als [Vector2]
## (x = Welt-x, y = Welt-z). Kreuzung i liegt bei [code]ix * N + iz[/code],
## Richtung d ist Index in [constant DIRS]; rechts der Fahrtrichtung liegt
## [func right_vec]. Die Ampel-ID einer Zufahrt ist [func approach_id].

## Die vier Fahrtrichtungen: 0 = +z, 1 = -z, 2 = +x, 3 = -x.
const DIRS: Array[Vector2] = [
	Vector2(0.0, 1.0), Vector2(0.0, -1.0), Vector2(1.0, 0.0), Vector2(-1.0, 0.0)
]
## Überweg beim Ankommen in Richtung d (Index 4 * i + CROSSWALK_IN[d]).
const CROSSWALK_IN: Array[int] = [0, 2, 1, 3]
## Überweg beim Verlassen in Richtung d (Index 4 * i + CROSSWALK_OUT[d]).
const CROSSWALK_OUT: Array[int] = [2, 0, 3, 1]
## Spurmitte liegt bei road_half_width * LANE_FRACTION rechts der Fahrbahnmitte.
const LANE_FRACTION: float = 0.5
## Anzahl der Teilstrecken, über die [func turn_length] die Kurve annähert.
const CURVE_STEPS: int = 8
## Kein Nachbar in dieser Richtung (Randkreuzung des Rasters).
const NO_NEIGHBOR: int = -1
## Zufahrten und Überwege je Kreuzung (eine je Fahrtrichtung).
const PER_INTERSECTION: int = 4

## Das Straßennetz, aus dem der Graph gebaut wurde.
var network: RoadNetwork
## Kreuzungen je Achse (N = config.grid_count).
var size: int = 0
## Seitlicher Abstand der Spurmitte zur Fahrbahnmitte.
var lane_offset: float = 0.0
## Abstand der Haltelinie bis zum Kreuzungsmittelpunkt.
var stop_offset: float = 0.0
## Abstand zweier benachbarter Kreuzungsmittelpunkte.
var segment_length: float = 0.0


## Erzeugt den Fahrgraphen aus einem Straßennetz.
static func build(net: RoadNetwork) -> RoadGraph:
	var graph := RoadGraph.new()
	graph.network = net
	graph.size = net.config.grid_count
	graph.lane_offset = net.config.road_half_width * LANE_FRACTION
	graph.stop_offset = net.config.stop_offset()
	graph.segment_length = net.config.block_spacing
	return graph


## Mittelpunkt der Kreuzung i.
func center(i: int) -> Vector2:
	return network.intersections[i]


## Die Nachbarkreuzung in Richtung d oder [constant NO_NEIGHBOR] am Rand.
func neighbor(i: int, d: int) -> int:
	var ix: int = i / size
	var iz: int = i % size
	if d == 0 and iz + 1 < size:
		return ix * size + iz + 1
	if d == 1 and iz - 1 >= 0:
		return ix * size + iz - 1
	if d == 2 and ix + 1 < size:
		return (ix + 1) * size + iz
	if d == 3 and ix - 1 >= 0:
		return (ix - 1) * size + iz
	return NO_NEIGHBOR


## Fahrvektor der Richtung d als xz-Vektor.
static func dir_vec(d: int) -> Vector2:
	return DIRS[d]


## Vektor rechts der Fahrtrichtung d: senkrecht, nach rechts gedreht.
static func right_vec(d: int) -> Vector2:
	var dir := DIRS[d]
	return Vector2(-dir.y, dir.x)


## Gegenrichtung zu d (0 <-> 1, 2 <-> 3).
static func opposite(d: int) -> int:
	return d ^ 1


## Alle Richtungen mit existierendem Nachbarn außer der Gegenrichtung von
## [param d_in]. wäre das Ergebnis leer, nur die Gegenrichtung.
func choices(i: int, d_in: int) -> Array[int]:
	var back: int = opposite(d_in)
	var out: Array[int] = []
	for d: int in DIRS.size():
		if d != back and neighbor(i, d) != NO_NEIGHBOR:
			out.append(d)
	if out.is_empty():
		out.append(back)
	return out


## Ampel-ID der ankommenden Zufahrt: indexgleich mit [member TrafficLayout.vehicle_*].
static func approach_id(i: int, d: int) -> int:
	return i * PER_INTERSECTION + d


## Überweg-Index, den ein Auto beim Ankommen in Richtung d überfährt.
static func crosswalk_in(i: int, d: int) -> int:
	return i * PER_INTERSECTION + CROSSWALK_IN[d]


## Überweg-Index, den ein Auto beim Verlassen in Richtung d überfährt.
static func crosswalk_out(i: int, d: int) -> int:
	return i * PER_INTERSECTION + CROSSWALK_OUT[d]


## Punkt auf der rechten Spur von Kreuzung i in Richtung d: [param along]
## längs der Fahrtrichtung, negativ vor der Kreuzungsmitte.
func lane_point(i: int, d: int, along: float) -> Vector2:
	return center(i) + dir_vec(d) * along + right_vec(d) * lane_offset


## Abbiegekreuzung von Einfahrt d_in auf Ausfahrt d_out als [p0, c, p2]:
## p0 vor der Haltelinie, p2 hinter der Kreuzung, c der Bézier-Kontrollpunkt.
func turn_points(i: int, d_in: int, d_out: int) -> Array[Vector2]:
	var p0 := lane_point(i, d_in, -stop_offset)
	var p2 := lane_point(i, d_out, stop_offset)
	return [p0, _curve_center(i, d_in, d_out, p0, p2), p2]


## Kontrollpunkt: bei Geradeaus der Mittelpunkt der Strecke, sonst der Punkt
## rechts der einbiegenden Spur vor der Kreuzung (senkrechte Kurve).
func _curve_center(i: int, d_in: int, d_out: int, p0: Vector2, p2: Vector2) -> Vector2:
	if d_in == d_out:
		return (p0 + p2) * 0.5
	var base := center(i)
	return base + right_vec(d_in) * lane_offset + right_vec(d_out) * lane_offset


## Punkt der quadratischen Bézierkurve bei [param t] (0 = Start, 1 = Ende).
static func bezier(p0: Vector2, c: Vector2, p2: Vector2, t: float) -> Vector2:
	var a: float = 1.0 - t
	return p0 * a * a + c * 2.0 * a * t + p2 * t * t


## Länge der Abbiegekurve, angenähert über [constant CURVE_STEPS] Teilstrecken.
func turn_length(i: int, d_in: int, d_out: int) -> float:
	var pts: Array[Vector2] = turn_points(i, d_in, d_out)
	var prev := pts[0]
	var length := 0.0
	for step: int in CURVE_STEPS:
		var t: float = float(step + 1) / float(CURVE_STEPS)
		var next := bezier(pts[0], pts[1], pts[2], t)
		length += next.distance_to(prev)
		prev = next
	return length


## Fahrstrecke zwischen zwei Nachbarkreuzungen: vom Ende der Kreuzung A
## (hinter deren Haltelinie) bis zum Beginn der Kreuzung B (vor ihrer Haltelinie).
func segment_travel(_d: int) -> float:
	return segment_length - 2.0 * stop_offset
