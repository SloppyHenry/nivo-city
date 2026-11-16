class_name RoadPath
extends RefCounted
## Ein Weg der Regionskarte (W2.1): Stützpunkte mit y = Fahrbahnhöhe in Metern
## über Meer, rein rechenbar. Rechtsverkehr, lane 0 = rechte Spur.

enum Kind { HIGHWAY, RAMP, COUNTRY, VILLAGE, TRACK }

## Halbe Breite je Art in m und Zielgeschwindigkeit in m/s.
const HALF_WIDTHS: Array[float] = [7.5, 2.5, 3.5, 3.0, 1.6]
const SPEEDS: Array[float] = [28.0, 14.0, 17.0, 9.0, 5.0]
## Spurzahl je Weg: bei Einbahn zwei Spuren in Fahrtrichtung, sonst eine je Richtung.
const LANES: Array[int] = [2, 2, 2, 2, 2]

var kind: Kind = Kind.COUNTRY
var points: PackedVector3Array = PackedVector3Array()
var one_way: bool = false
## Gesperrte Straße (Sperrstraße/Werkstraße): Barriere, kein Verkehr.
var closed: bool = false
var name: StringName = &""

var _cum: PackedFloat64Array = PackedFloat64Array()
var _cum_ready: bool = false


## Gesamtlänge des Weges in m.
func length() -> float:
	_ensure_cum()
	if _cum.is_empty():
		return 0.0
	return _cum[_cum.size() - 1]


## Punkt bei [s] Metern ab Anfang, begrenzt auf 0..length(); y interpoliert.
func point_at(s: float) -> Vector3:
	_ensure_cum()
	if points.is_empty():
		return Vector3.ZERO
	var clamped := clampf(s, 0.0, length())
	var i := _segment_of(clamped)
	var t := 0.0
	if i + 1 < _cum.size():
		var seg := _cum[i + 1] - _cum[i]
		if seg > 0.0:
			t = (clamped - _cum[i]) / seg
	return points[i].lerp(points[i + 1], t)


## Tangente (Einheitsvektor, 3D) bei [s].
func tangent_at(s: float) -> Vector3:
	_ensure_cum()
	if points.size() < 2:
		return Vector3.FORWARD
	var i := _segment_of(clampf(s, 0.0, length()))
	var dir := points[i + 1] - points[i]
	if dir.length() < 0.001:
		return Vector3.FORWARD
	return dir.normalized()


## Spurpunkt bei [s]: lane 0 = rechte Spur; bei Einbahn lane 1 = zweite Spur
## derselben Richtung, bei Zweibahnverkehr lane -1 = Gegenfahrbahn.
func lane_point(s: float, lane: int) -> Vector3:
	var p := point_at(s)
	var right := tangent_at(s).cross(Vector3.UP)
	if right.length() < 0.001:
		return p
	right = right.normalized()
	var lane_w := half_width(kind) * 2.0 / float(lane_count())
	return p + right * (float(lane) * 2.0 + 1.0) * lane_w * 0.5


## Halbe Breite der Fahrbahn je Art.
static func half_width(kind: Kind) -> float:
	return HALF_WIDTHS[clampi(int(kind), 0, HALF_WIDTHS.size() - 1)]


## Zielgeschwindigkeit je Art in m/s.
static func speed(kind: Kind) -> float:
	return SPEEDS[clampi(int(kind), 0, SPEEDS.size() - 1)]


## Spurzahl des Weges je Art.
static func lane_count_of(kind: Kind) -> int:
	return LANES[clampi(int(kind), 0, LANES.size() - 1)]


## Spurzahl dieses Weges.
func lane_count() -> int:
	return lane_count_of(kind)


## Bogenlänge s des Stützpunktes [index] ab Anfang.
func arc_of(index: int) -> float:
	_ensure_cum()
	return _cum[clampi(index, 0, _cum.size() - 1)]


## Kumulierte Längen nach einer Änderung der Punkte verwerfen.
func invalidate() -> void:
	_cum_ready = false


## Kumulierte Längen je Stützpunkt aufbauen (einmalig).
func _ensure_cum() -> void:
	if _cum_ready:
		return
	_cum = PackedFloat64Array()
	_cum.resize(points.size())
	var acc := 0.0
	for i: int in range(points.size()):
		if i > 0:
			acc += points[i].distance_to(points[i - 1])
		_cum[i] = acc
	_cum_ready = true


## Index des Segments, das [s] enthält.
func _segment_of(s: float) -> int:
	var lo := 0
	var hi := _cum.size() - 1
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if _cum[mid] <= s:
			lo = mid
		else:
			hi = mid - 1
	return clampi(lo, 0, maxi(points.size() - 2, 0))
