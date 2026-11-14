class_name IndustryPlanner
extends Object
## Bauplan der Industrie: Hallen, Tanks, Schlote, Kühltürme und Rohre auf
## einem groben Raster in einem Blockfachrect.
##
## Rein und testbar; die Geometrie baut [IndustryProps]. Der Zufall teilt je
## Baupunkt eine Nutzungsart zu, sonst bleibt die Flche frei.

const INDUSTRY_PITCH := 20.0
const HALL_HEIGHT := Vector2(4.0, 7.0)
const HALL_SPAN := Vector2(9.0, 14.0)
const TANK_HEIGHT := Vector2(2.5, 4.5)
const TANK_SPAN := Vector2(4.0, 6.0)
const STACK_HEIGHT := Vector2(9.0, 15.0)
const STACK_SPAN := Vector2(2.0, 2.4)
const COOLING_HEIGHT := Vector2(10.0, 14.0)
const COOLING_SPAN := Vector2(6.0, 8.0)
const PIPE_HEIGHT := Vector2(1.0, 1.4)
const PIPE_SPAN := Vector2(9.0, 13.0)
const YAW_TILT := Vector2(0.0, PI)
const FENCE_HEIGHT := 1.2
const FENCE_DEPTH := 0.15
const FENCE_GAP := 0.8
## Nutzungsarten der Requisiten.
enum Kind { HALL, TANK, STACK, COOLING, PIPE }


## Daten eines Industrie-Bauteils; nur Koordinaten, Mae und Art.
class Spec:
	extends RefCounted
	## Art des Bauteils (ein Wert aus [enum Kind]).
	var kind: int = Kind.HALL
	## Mittelpunkt in der xz-Ebene.
	var center: Vector2 = Vector2.ZERO
	## Breite x Hoehe x Tiefe in lokalen Achsen.
	var size: Vector3 = Vector3(10.0, 5.0, 10.0)
	## Drehung um die y-Achse (Grad).
	var yaw: float = 0.0
	## Farbe aus der Palette.
	var color: Color = NeonPalette.BRICK
	## Phasenversatz des Warnlichts (nur Schlot).
	var beacon_phase: float = 0.0


## Bebauung eines Blockfachrects; gleiche Seeds ergeben denselben Plan.
static func plan(rect: Rect2, rng: RandomNumberGenerator) -> Array[Spec]:
	var parts: Array[Spec] = []
	var spots := _spots(rect)
	for spot: Vector2 in spots:
		var kind := _kind(rng)
		if kind < 0:
			continue
		parts.append(_part_at(spot, kind, rng))
	return parts


## Baupunkte im Fach: Raster im Abstand [INDUSTRY_PITCH].
static func _spots(rect: Rect2) -> Array[Vector2]:
	var points: Array[Vector2] = []
	var inset := INDUSTRY_PITCH * 0.5
	var z := rect.position.y + inset
	while z <= rect.end.y - inset:
		var x := rect.position.x + inset
		while x <= rect.end.x - inset:
			points.append(Vector2(x, z))
			x += INDUSTRY_PITCH
		z += INDUSTRY_PITCH
	return points


## Nutzungsart per Zufall; -1 bedeutet: der Punkt bleibt frei.
static func _kind(rng: RandomNumberGenerator) -> int:
	var roll := rng.randf()
	if roll < 0.06:
		return -1
	if roll < 0.42:
		return Kind.HALL
	if roll < 0.58:
		return Kind.TANK
	if roll < 0.76:
		return Kind.STACK
	if roll < 0.88:
		return Kind.COOLING
	return Kind.PIPE


## Bauteil auf einem Baupunkt: Art, Mae, Farbe und Drehung.
static func _part_at(spot: Vector2, kind: int, rng: RandomNumberGenerator) -> Spec:
	var spec := Spec.new()
	spec.kind = kind
	spec.center = spot
	spec.yaw = _yaw(rng)
	match kind:
		Kind.HALL:
			_hall(spec, rng)
		Kind.TANK:
			_tank(spec, rng)
		Kind.STACK:
			_stack(spec, rng)
		Kind.COOLING:
			_cooling(spec, rng)
		Kind.PIPE:
			_pipe(spec, rng)
	return spec


## Drehung: hallenlangs oder quer, Rohre frei im Winkel.
static func _yaw(rng: RandomNumberGenerator) -> float:
	var roll := rng.randf()
	if roll < 0.55:
		return 0.0
	return _clamped(rng.randf_range(YAW_TILT.x, YAW_TILT.y), YAW_TILT)


## Halle: langer Kasten mit Zaun davor.
static func _hall(spec: Spec, rng: RandomNumberGenerator) -> void:
	spec.size = Vector3(
		_clamped(rng.randf_range(HALL_SPAN.x, HALL_SPAN.y), HALL_SPAN),
		_clamped(rng.randf_range(HALL_HEIGHT.x, HALL_HEIGHT.y), HALL_HEIGHT),
		_clamped(rng.randf_range(HALL_SPAN.x, HALL_SPAN.y) * 0.6, HALL_SPAN)
	)
	spec.color = NeonPalette.BRICK


## Tank: kubischer Behaelter.
static func _tank(spec: Spec, rng: RandomNumberGenerator) -> void:
	spec.size = Vector3(
		_clamped(rng.randf_range(TANK_SPAN.x, TANK_SPAN.y), TANK_SPAN),
		_clamped(rng.randf_range(TANK_HEIGHT.x, TANK_HEIGHT.y), TANK_HEIGHT),
		_clamped(rng.randf_range(TANK_SPAN.x, TANK_SPAN.y), TANK_SPAN)
	)
	spec.color = NeonPalette.METAL


## Schlot: dunner Mast mit Warnlicht oben.
static func _stack(spec: Spec, rng: RandomNumberGenerator) -> void:
	spec.size = Vector3(
		_clamped(rng.randf_range(STACK_SPAN.x, STACK_SPAN.y), STACK_SPAN),
		_clamped(rng.randf_range(STACK_HEIGHT.x, STACK_HEIGHT.y), STACK_HEIGHT),
		_clamped(rng.randf_range(STACK_SPAN.x, STACK_SPAN.y), STACK_SPAN)
	)
	spec.color = NeonPalette.METAL_DARK
	spec.beacon_phase = rng.randf()


## Kuehlturm: breiter Kasten mit Dampf.
static func _cooling(spec: Spec, rng: RandomNumberGenerator) -> void:
	spec.size = Vector3(
		_clamped(rng.randf_range(COOLING_SPAN.x, COOLING_SPAN.y), COOLING_SPAN),
		_clamped(rng.randf_range(COOLING_HEIGHT.x, COOLING_HEIGHT.y), COOLING_HEIGHT),
		_clamped(rng.randf_range(COOLING_SPAN.x, COOLING_SPAN.y), COOLING_SPAN)
	)
	spec.color = NeonPalette.STONE


## Rohrleitung: flacher, langer Kasten.
static func _pipe(spec: Spec, rng: RandomNumberGenerator) -> void:
	spec.size = Vector3(
		_clamped(rng.randf_range(PIPE_SPAN.x, PIPE_SPAN.y), PIPE_SPAN),
		_clamped(rng.randf_range(PIPE_HEIGHT.x, PIPE_HEIGHT.y), PIPE_HEIGHT),
		1.1
	)
	spec.color = NeonPalette.METAL


## Zahl in ein Band klemmen.
static func _clamped(value: float, band: Vector2) -> float:
	return clampf(value, band.x, band.y)
