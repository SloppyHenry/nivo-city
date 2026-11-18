class_name TrackMesher
extends RefCounted
## Gleise (E3 S3.4) aus [member StreetPlanData.tracks]: Schotterbett mit
## Neonkante, Schwellen und zwei Schienen (Normalspur). Reine Geometrie.

## Halbe Bettbreite, Höhe des Betts über Boden und Breite der Neonkante (m).
const BED_HALF := 1.8
const BED_Y := 0.05
const GLOW_W := 0.08
## Halbe Spurweite (Schienenmitte), halbe Schienenbreite, Schienenhöhe (m).
const GAUGE_HALF := 0.72
const RAIL_HALF := 0.04
const RAIL_H := 0.18
## Schwellen: halbe Länge, halbe Breite, Abstand (m).
const SLEEPER_HALF := 1.3
const SLEEPER_W := 0.13
const SLEEPER_STEP := 0.65
## Schrittweite entlang des Gleises (m).
const STEP := 2.0


## {"bed": Surface, "sleeper": Surface, "rail": Surface, "glow": Surface}.
static func build(plan: StreetPlanData) -> Dictionary:
	var out := {}
	for k: String in ["bed", "sleeper", "rail", "glow"]:
		out[k] = StreetMesher.Surface.new()
	for t: StreetPlanData.Poly in plan.tracks:
		if t.points.size() >= 2:
			_track(out, t.points)
	return out


static func _track(out: Dictionary, pts: Array[Vector3]) -> void:
	var length := StreetMesher.path_length(pts)
	var prev: Array = StreetMesher.point_at(pts, 0.0)
	var s := minf(STEP, length)
	while true:
		var at: Array = StreetMesher.point_at(pts, s)
		_segment(out, prev, at)
		prev = at
		if s >= length:
			break
		s = minf(s + STEP, length)
	var q := 0.0
	while q <= length:
		_sleeper(out["sleeper"], StreetMesher.point_at(pts, q))
		q += SLEEPER_STEP


## Bett, Neonkanten und Schienen zwischen den Querschnitten [a] und [b].
static func _segment(out: Dictionary, a: Array, b: Array) -> void:
	var bed: StreetMesher.Surface = out["bed"]
	var up := Vector3.UP * BED_Y
	bed.add_quad(
		_lat(a, -BED_HALF) + up,
		_lat(b, -BED_HALF) + up,
		_lat(b, BED_HALF) + up,
		_lat(a, BED_HALF) + up
	)
	var glow: StreetMesher.Surface = out["glow"]
	var gy := Vector3.UP * (BED_Y + 0.01)
	for side: float in [-1.0, 1.0]:
		var o := BED_HALF * side
		var i := (BED_HALF - GLOW_W) * side
		glow.add_quad(_lat(a, i) + gy, _lat(b, i) + gy, _lat(b, o) + gy, _lat(a, o) + gy)
	var rail: StreetMesher.Surface = out["rail"]
	var top := Vector3.UP * (BED_Y + RAIL_H)
	for side: float in [-1.0, 1.0]:
		var l := GAUGE_HALF * side - RAIL_HALF
		var r := GAUGE_HALF * side + RAIL_HALF
		rail.add_quad(_lat(a, l) + top, _lat(b, l) + top, _lat(b, r) + top, _lat(a, r) + top)
		rail.add_quad(_lat(a, r) + up, _lat(a, r) + top, _lat(b, r) + top, _lat(b, r) + up)
		rail.add_quad(_lat(b, l) + up, _lat(b, l) + top, _lat(a, l) + top, _lat(a, l) + up)


## Flache Schwelle quer zum Gleis knapp über dem Bett.
static func _sleeper(surf: StreetMesher.Surface, at: Array) -> void:
	var d: Vector2 = at[1]
	var f := Vector3(d.x, 0.0, d.y) * SLEEPER_W
	var y := Vector3.UP * (BED_Y + 0.04)
	var l := _lat(at, -SLEEPER_HALF) + y
	var r := _lat(at, SLEEPER_HALF) + y
	surf.add_quad(l - f, l + f, r + f, r - f)


## Punkt [lat] m seitlich der Gleisachse im Querschnitt [at].
static func _lat(at: Array, lat: float) -> Vector3:
	var p: Vector3 = at[0]
	var d: Vector2 = at[1]
	return Vector3(p.x - d.y * lat, p.y, p.z + d.x * lat)
