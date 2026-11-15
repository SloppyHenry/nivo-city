class_name WaterPlanner
extends Object
## Baupplan des Wasser: Flussband am Suedrand der Karte und Teich mit Steg und
## Boot in einem Blockfach.
##
## Rein und testbar; die Geometrie baut [WaterProps]. Das Band liegt am
## Auenrand, damit die Fahrbahnlinien es queren koennen. Teiche bleiben im
## Fachrect und laufen nie auf eine Strasse.

const RIVER_WIDTH := 12.0
const WATER_TOP := -0.45
const WATER_BOTTOM := -1.4
## Oberkante der Teiche: die Gehwegplatten bedecken die Fächer, darum steht das
## Wasser ueber ihnen.
const POND_TOP := 0.2
const SHORE_TOP := 0.24
const PIER_TOP := 0.3
const BOAT_TOP := 0.5
const POND_MARGIN := 5.0
const POND_SPAN := Vector2(12.0, 24.0)
const POND_JITTER := 2.0
const SHORE_MARGIN := 1.2
const PIER_WIDTH := 1.6
const PIER_LEN := 6.0
const BOAT_SIZE := Vector2(2.6, 1.4)
const HALF := 0.5
## Nutzungsarten der Wasser-Requisite.
enum Kind { POND, SHORE, PIER, BOAT }


## Daten eines Wasser-Bauteils: Flche oder Punkt, dazu die Farbe.
class Spec:
	extends RefCounted
	## Art des Bauteils (ein Wert aus [enum Kind]).
	var kind: int = Kind.POND
	## Rechteck fur Teich, Ufer und Steg.
	var rect: Rect2 = Rect2(0.0, 0.0, 0.0, 0.0)
	## Punkt fur das Boot in der xz-Ebene.
	var center: Vector2 = Vector2.ZERO
	## Farbe aus der Palette.
	var color: Color = NeonPalette.WATER


## Flussband am Suedrand: von -half bis -half + RIVER_WIDTH, ueber die ganze x-Achse.
static func river_rect(half: float) -> Rect2:
	return Rect2(Vector2(-half, -half), Vector2(half * 2.0, RIVER_WIDTH))


## Nordkante des Flussbands: die Oberkante des Ufers.
static func river_shore(half: float) -> float:
	return river_rect(half).end.y


## Bebauung eines Blockfachrects: Teich, Ufer, Steg und Boot.
static func plan(rect: Rect2, rng: RandomNumberGenerator) -> Array[Spec]:
	var pond := _pond(rect, rng)
	var specs: Array[Spec] = []
	specs.append(_spec(Kind.SHORE, pond.grow(SHORE_MARGIN), NeonPalette.SAND))
	specs.append(_spec(Kind.POND, pond, NeonPalette.WATER))
	specs.append(_spec(Kind.PIER, _pier(pond, rng), NeonPalette.STONE))
	var boat := _boat(pond, rng)
	specs.append(
		_spec(
			Kind.BOAT,
			Rect2(boat - _boat_size(pond) * HALF, _boat_size(pond)),
			NeonPalette.METAL,
			boat
		)
	)
	return specs


## Teich im Fach: mittig eingepasst, mit kleinem Verschieben.
static func _pond(rect: Rect2, rng: RandomNumberGenerator) -> Rect2:
	var inset := rect.grow(-POND_MARGIN)
	var size := Vector2(
		minf(_clamped(rng.randf_range(POND_SPAN.x, POND_SPAN.y), POND_SPAN), inset.size.x),
		minf(_clamped(rng.randf_range(POND_SPAN.x, POND_SPAN.y), POND_SPAN), inset.size.y)
	)
	var jitter := Vector2(
		rng.randf_range(-POND_JITTER, POND_JITTER), rng.randf_range(-POND_JITTER, POND_JITTER)
	)
	var corner := inset.get_center() + jitter - size * HALF
	var low := inset.position
	var high := inset.end - size
	return Rect2(corner.clamp(low, high), size)


## Steg ab dem Suedufer des Teichs, in den Teich hinein.
static func _pier(pond: Rect2, rng: RandomNumberGenerator) -> Rect2:
	var reach := minf(PIER_LEN, pond.size.y - 2.0) + SHORE_MARGIN
	var x := pond.get_center().x + rng.randf_range(-1.0, 1.0) * pond.size.x * 0.25
	return Rect2(
		Vector2(x - PIER_WIDTH * HALF, pond.position.y - SHORE_MARGIN), Vector2(PIER_WIDTH, reach)
	)


## Boot auf dem Teich, in der Nordhalfte abseits des Stegs.
static func _boat(pond: Rect2, rng: RandomNumberGenerator) -> Vector2:
	var x := pond.get_center().x + rng.randf_range(-1.0, 1.0) * pond.size.x * 0.3
	var z := pond.position.y + pond.size.y * rng.randf_range(0.45, 0.8)
	return Vector2(x, z)


## Bootgrossen: Breite x Tiefe, passend zum Teich.
static func _boat_size(pond: Rect2) -> Vector2:
	return Vector2(minf(BOAT_SIZE.x, pond.size.x), minf(BOAT_SIZE.y, pond.size.y))


## Ein Spec mit Rechteck und Farbe.
static func _spec(kind: int, rect: Rect2, color: Color, center := Vector2.ZERO) -> Spec:
	var spec := Spec.new()
	spec.kind = kind
	spec.rect = rect
	spec.center = center
	spec.color = color
	return spec


## Zahl in ein Band klemmen.
static func _clamped(value: float, band: Vector2) -> float:
	return clampf(value, band.x, band.y)
