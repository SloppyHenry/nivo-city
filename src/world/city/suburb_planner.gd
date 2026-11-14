class_name SuburbPlanner
extends Object
## Bauplan der Vorstadt: kleine Satt-Hauser auf einem feinen Raster von
## Baupunkten innerhalb eines Blockfachrects.
##
## Jeder Punkt wird nur bebaut, wenn der Zufall den Bauplan freigibt. Hauser
## bleiben im Fachrect, damit keine Requisite auf die Strassen laufen. Die
## Hohe liegt im Band zwischen [HOUSE_HEIGHT_MIN] und [HOUSE_HEIGHT_MAX] und
## jedes Haus bekommt ein Sattdach.

const SUBURB_PITCH := 12.0
const HOUSE_HEIGHT_MIN := 3.5
const HOUSE_HEIGHT_MAX := 7.0
const ROOF_DEPTH_MIN := 1.2
const ROOF_DEPTH_MAX := 2.6
const BUILD_CHANCE := 0.75
const HEIGHT_BAND := Vector2(3.5, 7.0)
const ROOF_BAND := Vector2(1.2, 2.6)
const LOT_WIDTH := Vector2(5.0, 10.0)
const LOT_DEPTH := Vector2(5.5, 7.5)
const YARD_SIDE := 1.5
const YARD_FRONT := 2.2
const YARD_BACK := 1.2


## Grundstcksrect um einen Baupunkt herum; mittelt auf dem Punkt.
static func plan(rect: Rect2, rng: RandomNumberGenerator) -> Array[BuildingSpec]:
	var houses: Array[BuildingSpec] = []
	var spots := _spots(rect)
	if spots.is_empty():
		return houses
	for spot: Vector2 in spots:
		if rng.randf() < BUILD_CHANCE:
			houses.append(_house_at(spot, rng))
	return houses


## Baupunkte im Fachrect: Raster im Abstand [SUBURB_PITCH], mittig eingepasst.
static func _spots(rect: Rect2) -> Array[Vector2]:
	var points: Array[Vector2] = []
	var inset := SUBURB_PITCH * 0.5
	var z := rect.position.y + inset
	while z <= rect.end.y - inset:
		var x := rect.position.x + inset
		while x <= rect.end.x - inset:
			points.append(Vector2(x, z))
			x += SUBURB_PITCH
		z += SUBURB_PITCH
	return points


## Ein Satthaus auf dem Grundstck um den Baupunkt: Korper, Farbe, Fenster.
static func _house_at(spot: Vector2, rng: RandomNumberGenerator) -> BuildingSpec:
	var lot := _lot_at(spot, rng)
	var spec := BuildingSpec.new()
	spec.footprint = _footprint(lot)
	spec.lot = lot
	spec.height = _clamped(rng.randf_range(HEIGHT_BAND.x, HEIGHT_BAND.y), HEIGHT_BAND)
	spec.roof_form = BuildingSpec.Roof.GABLE
	spec.roof_ridge_x = false
	spec.roof_depth = _clamped(spec.height * rng.randf_range(0.4, 0.7), ROOF_BAND)
	spec.base_color = _house_color(rng)
	spec.window_density = rng.randf_range(0.25, 0.6)
	spec.window_seed = rng.randf()
	return spec


## Grundstck um den Punkt: Breite und Tiefe aus den Bndern, geklemmt.
static func _lot_at(spot: Vector2, rng: RandomNumberGenerator) -> Rect2:
	var size := Vector2(
		_clamped(rng.randf_range(LOT_WIDTH.x, LOT_WIDTH.y), LOT_WIDTH),
		_clamped(rng.randf_range(LOT_DEPTH.x, LOT_DEPTH.y), LOT_DEPTH)
	)
	return Rect2(spot - size * 0.5, size)


## Hauskorper: links und rechts Hof, vorn der Vorgarten, hinten der Garten.
static func _footprint(lot: Rect2) -> Rect2:
	var corner := lot.position + Vector2(YARD_SIDE, YARD_FRONT)
	var size := lot.size - Vector2(YARD_SIDE * 2.0, YARD_FRONT + YARD_BACK)
	return Rect2(corner, size)


## Hausfarben aus der Palette: zwei Grundfarben, wie bei den Hochhäusern.
static func _house_color(rng: RandomNumberGenerator) -> Color:
	var index := rng.randi_range(0, NeonPalette.BUILDING_BASE.size() - 1)
	return NeonPalette.BUILDING_BASE[index]


## Zahl in ein Band klemmen.
static func _clamped(value: float, band: Vector2) -> float:
	return clampf(value, band.x, band.y)
