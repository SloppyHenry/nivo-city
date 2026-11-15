class_name RuralPlanner
extends Object
## Baupplan des Landes: Feldstreifen ueber dem Blockfach und Hofbauten auf dem
## groben Raster.
##
## Rein und testbar; die Geometrie baut [RuralProps]. Feldstreifen fuellen das
## Fach, Hoefe, Windraeder, Masten und Umspannwerke stehen auf dem Raster und
## laufen nie auf eine Strasse. alles Achsenparallel, damit die Instanzen ohne
## Drehung auskommen.

const RURAL_PITCH := 20.0
const FIELD_MARGIN := 1.0
const FIELD_STRIP := 3.0
const FIELD_HEIGHT := 0.22
const BARN_SPAN := Vector2(6.0, 9.0)
const BARN_DEPTH := Vector2(4.0, 6.0)
const BARN_HEIGHT := Vector2(3.0, 5.0)
const SILO_SPAN := Vector2(3.0, 3.2)
const SILO_HEIGHT := Vector2(7.0, 9.0)
const TOWER_SPAN := Vector2(1.2, 1.6)
const TOWER_HEIGHT := Vector2(14.0, 20.0)
const PYLON_SPAN := Vector2(1.2, 1.2)
const PYLON_HEIGHT := Vector2(9.0, 13.0)
const YARD_SPAN := Vector2(8.0, 10.0)
const YARD_HEIGHT := Vector2(1.2, 2.4)
const TRUNK_SPAN := Vector2(0.45, 0.45)
const TRUNK_HEIGHT := Vector2(2.6, 3.4)
const VACANT_CHANCE := 0.16
const LAMP_CHANCE := 0.5
## Nutzungsarten der Land-Requisite.
enum Kind { FIELD, BARN, SILO, WINDMILL, PYLON, YARD, TREE }


## Daten eines Land-Bauteils; nur Koordinaten, Mae und Art.
class Spec:
	extends RefCounted
	## Art des Bauteils (ein Wert aus [enum Kind]).
	var kind: int = Kind.BARN
	## Mittelpunkt in der xz-Ebene.
	var center: Vector2 = Vector2.ZERO
	## Breite x Hoehe x Tiefe in Weltachsen.
	var size: Vector3 = Vector3(6.0, 4.0, 8.0)
	## Farbe aus der Palette.
	var color: Color = NeonPalette.BARN
	## Phasenversatz des Blinklichts (nur Windrad).
	var beacon_phase: float = 0.0
	## true: ein Hof- oder Windrad-Licht am Bauteil.
	var lamp: bool = false


## Vollstaendiger Plan eines Blockfachrects: Felder zuerst, dann die Bauten.
static func plan(rect: Rect2, rng: RandomNumberGenerator) -> Array[Spec]:
	var specs := fields(rect, rng)
	specs.append_array(buildings(rect, rng))
	return specs


## Feldstreifen ueber dem Fach: eine Streifen-Instanz je Crop-Reihe.
static func fields(rect: Rect2, rng: RandomNumberGenerator) -> Array[Spec]:
	var strips: Array[Spec] = []
	var depth := rect.size.y - FIELD_MARGIN * 2.0
	if depth <= 0.0:
		return strips
	var x := rect.position.x + FIELD_MARGIN
	var z := rect.get_center().y
	while x + FIELD_STRIP <= rect.end.x - FIELD_MARGIN:
		var spec := Spec.new()
		spec.kind = Kind.FIELD
		spec.center = Vector2(x + FIELD_STRIP * 0.5, z)
		spec.size = Vector3(FIELD_STRIP, FIELD_HEIGHT, depth)
		spec.color = _field_color(rng)
		strips.append(spec)
		x += FIELD_STRIP
	return strips


## Baupplan der Hofbauten auf dem Raster; gleiche Seeds ergeben denselben Plan.
static func buildings(rect: Rect2, rng: RandomNumberGenerator) -> Array[Spec]:
	var specs: Array[Spec] = []
	for spot: Vector2 in _spots(rect):
		var kind := _kind(rng)
		if kind < 0:
			continue
		specs.append(_part_at(spot, kind, rng))
	return specs


## Baupunkte im Fach: Raster im Abstand [RURAL_PITCH], mittig eingepasst.
static func _spots(rect: Rect2) -> Array[Vector2]:
	var points: Array[Vector2] = []
	var inset := RURAL_PITCH * 0.5
	var z := rect.position.y + inset
	while z <= rect.end.y - inset:
		var x := rect.position.x + inset
		while x <= rect.end.x - inset:
			points.append(Vector2(x, z))
			x += RURAL_PITCH
		z += RURAL_PITCH
	return points


## Eine Lauffarbe der Feldstreifen: Reihen und Bruch wechseln ab.
static func _field_color(rng: RandomNumberGenerator) -> Color:
	if rng.randf() < 0.4:
		return NeonPalette.FIELD_ROW
	if rng.randf() < 0.5:
		return NeonPalette.FIELD_LOW
	return NeonPalette.FIELD_HIGH


## Nutzungsart per Zufall; -1 bedeutet: der Baupunkt bleibt frei.
static func _kind(rng: RandomNumberGenerator) -> int:
	var roll := rng.randf()
	if roll < VACANT_CHANCE:
		return -1
	if roll < 0.42:
		return Kind.BARN
	if roll < 0.56:
		return Kind.SILO
	if roll < 0.72:
		return Kind.WINDMILL
	if roll < 0.84:
		return Kind.PYLON
	if roll < 0.94:
		return Kind.YARD
	return Kind.TREE


## Bauteil auf einem Baupunkt: Art, Mae, Farbe und Hoflicht.
static func _part_at(spot: Vector2, kind: int, rng: RandomNumberGenerator) -> Spec:
	var spec := Spec.new()
	spec.kind = kind
	spec.center = spot
	match kind:
		Kind.BARN:
			_barn(spec, rng)
		Kind.SILO:
			_silo(spec, rng)
		Kind.WINDMILL:
			_windmill(spec, rng)
		Kind.PYLON:
			_pylon(spec, rng)
		Kind.YARD:
			_yard(spec, rng)
		Kind.TREE:
			_tree(spec, rng)
	spec.lamp = _lamp_for(kind, rng)
	return spec


## Scheune: langer Kasten mit Dach und Hoflicht.
static func _barn(spec: Spec, rng: RandomNumberGenerator) -> void:
	spec.size = Vector3(
		_clamped(rng.randf_range(BARN_SPAN.x, BARN_SPAN.y), BARN_SPAN),
		_clamped(rng.randf_range(BARN_HEIGHT.x, BARN_HEIGHT.y), BARN_HEIGHT),
		_clamped(rng.randf_range(BARN_DEPTH.x, BARN_DEPTH.y), BARN_DEPTH)
	)
	spec.color = NeonPalette.BARN


## Silo: Behaelter als kubischer Kasten.
static func _silo(spec: Spec, rng: RandomNumberGenerator) -> void:
	spec.size = Vector3(
		_clamped(rng.randf_range(SILO_SPAN.x, SILO_SPAN.y), SILO_SPAN),
		_clamped(rng.randf_range(SILO_HEIGHT.x, SILO_HEIGHT.y), SILO_HEIGHT),
		_clamped(rng.randf_range(SILO_SPAN.x, SILO_SPAN.y), SILO_SPAN)
	)
	spec.color = NeonPalette.METAL


## Windrad: hoher Turm mit Blinklicht oben.
static func _windmill(spec: Spec, rng: RandomNumberGenerator) -> void:
	spec.size = Vector3(
		_clamped(rng.randf_range(TOWER_SPAN.x, TOWER_SPAN.y), TOWER_SPAN),
		_clamped(rng.randf_range(TOWER_HEIGHT.x, TOWER_HEIGHT.y), TOWER_HEIGHT),
		_clamped(rng.randf_range(TOWER_SPAN.x, TOWER_SPAN.y), TOWER_SPAN)
	)
	spec.color = NeonPalette.METAL_DARK
	spec.beacon_phase = rng.randf()


## Mast: Leitungsmast mit zwei Querarmen.
static func _pylon(spec: Spec, rng: RandomNumberGenerator) -> void:
	spec.size = Vector3(
		_clamped(rng.randf_range(PYLON_SPAN.x, PYLON_SPAN.y), PYLON_SPAN),
		_clamped(rng.randf_range(PYLON_HEIGHT.x, PYLON_HEIGHT.y), PYLON_HEIGHT),
		_clamped(rng.randf_range(PYLON_SPAN.x, PYLON_SPAN.y), PYLON_SPAN)
	)
	spec.color = NeonPalette.STONE


## Umspannwerk: Plattform mit Transformatoren.
static func _yard(spec: Spec, rng: RandomNumberGenerator) -> void:
	spec.size = Vector3(
		_clamped(rng.randf_range(YARD_SPAN.x, YARD_SPAN.y), YARD_SPAN),
		_clamped(rng.randf_range(YARD_HEIGHT.x, YARD_HEIGHT.y), YARD_HEIGHT),
		_clamped(rng.randf_range(YARD_SPAN.x, YARD_SPAN.y), YARD_SPAN)
	)
	spec.color = NeonPalette.METAL_DARK


## Baum: nur der Stamm; das Blaetterdach baut [RuralProps].
static func _tree(spec: Spec, rng: RandomNumberGenerator) -> void:
	spec.size = Vector3(
		TRUNK_SPAN.x,
		_clamped(rng.randf_range(TRUNK_HEIGHT.x, TRUNK_HEIGHT.y), TRUNK_HEIGHT),
		TRUNK_SPAN.x
	)
	spec.color = NeonPalette.TREE_TRUNK


## Hoflicht nur an Scheune, Umspannwerk und Windrad.
static func _lamp_for(kind: int, rng: RandomNumberGenerator) -> bool:
	if kind != Kind.BARN and kind != Kind.YARD and kind != Kind.WINDMILL:
		return false
	return rng.randf() < LAMP_CHANCE


## Zahl in ein Band klemmen.
static func _clamped(value: float, band: Vector2) -> float:
	return clampf(value, band.x, band.y)
