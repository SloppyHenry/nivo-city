class_name HorizonPlanner
extends Object
## Daten des Horizonts: ferne Skyline, Bergkamm und Umlandgrund.
##
## Rein und deterministisch; die Geometrie baut [HorizonProps]. Alle Punkte
## liegen ausserhalb der Kartenhalfte, damit nichts ueber der Stadt steht.

## Radiusband der fernen Skyline um das Zentrum.
const TOWER_BAND := Vector2(680.0, 860.0)
## Anzahl der fernen Skyline-Tuerme.
const TOWER_COUNT := 58
## Groessenband der Ferntuerme in x und z.
const TOWER_SIZE := Vector2(6.0, 16.0)
## Höhenband der Ferntuerme.
const TOWER_HEIGHT := Vector2(26.0, 92.0)
## Wahrscheinlichkeit fuer ein Fensterlicht an einem Fernturm.
const LIGHT_CHANCE := 0.4
## Höhenband der Fensterlichter: Anteil der Turmhöhe.
const LIGHT_HEIGHT := Vector2(0.55, 0.95)
## Radiusband der Bergkamme.
const RIDGE_BAND := Vector2(940.0, 1380.0)
## Anzahl der Berge.
const RIDGE_COUNT := 26
## Groessenband der Berge in x und z.
const RIDGE_SIZE := Vector2(44.0, 96.0)
## Höhenband der Berge.
const RIDGE_HEIGHT := Vector2(36.0, 130.0)
## Sicherheitsabstand zum Kartenrand: der Horizont bleibt ausserhalb der Karte.
const MARGIN := 40.0
## Die Karten-Ecke liegt bei half_extent * DIAGONAL vom Zentrum (Wurzel aus 2).
const DIAGONAL := 1.4142


## Ein Horizontalpunkt: Weltmittelpunkt (y = Bodenkante) und Abmessungen.
class Place:
	extends RefCounted
	## Mittelpunkt in Weltkoordinaten; y liegt auf dem Umlandboden.
	var position: Vector3 = Vector3.ZERO
	## Abmessungen als Kasten (y = Hoehe).
	var size: Vector3 = Vector3.ZERO


## Ein Datenpaket des Horizonts: Skyline, Lichter und Berge.
class Horizon:
	extends RefCounted
	## Die ferne Skyline.
	var towers: Array[Place] = []
	## Kleine Fensterlichter auf den Ferntuermen.
	var lights: Array[Place] = []
	## Die Bergkamme.
	var ridges: Array[Place] = []


## Deterministischer Horizontplan fuer eine Kartenhalfte.
static func plan(half_extent: float, rng: RandomNumberGenerator) -> Horizon:
	var horizon := Horizon.new()
	horizon.towers = _ring(rng, TOWER_BAND, TOWER_COUNT, TOWER_SIZE, TOWER_HEIGHT, half_extent)
	horizon.ridges = _ring(rng, RIDGE_BAND, RIDGE_COUNT, RIDGE_SIZE, RIDGE_HEIGHT, half_extent)
	for tower: Place in horizon.towers:
		if rng.randf() >= LIGHT_CHANCE:
			continue
		horizon.lights.append(_light(tower, rng))
	return horizon


## Punktliste eines Rings: Winkel und Radius per Zufall, jenseits der Karte.
static func _ring(
	rng: RandomNumberGenerator,
	band: Vector2,
	count: int,
	size_band: Vector2,
	height_band: Vector2,
	half_extent: float
) -> Array[Place]:
	var places: Array[Place] = []
	for _i: int in count:
		var angle := rng.randf() * TAU
		var radius := maxf(rng.randf_range(band.x, band.y), half_extent * DIAGONAL + MARGIN)
		var place := Place.new()
		place.position = Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		place.size = Vector3(
			rng.randf_range(size_band.x, size_band.y),
			rng.randf_range(height_band.x, height_band.y),
			rng.randf_range(size_band.x, size_band.y)
		)
		places.append(place)
	return places


## Ein kleines Fensterlicht nahe der Oberkante eines Fernturms.
static func _light(tower: Place, rng: RandomNumberGenerator) -> Place:
	var place := Place.new()
	var height := tower.size.y * rng.randf_range(LIGHT_HEIGHT.x, LIGHT_HEIGHT.y)
	var drift := Vector3(rng.randf_range(-2.0, 2.0), height, rng.randf_range(-2.0, 2.0))
	place.position = tower.position + drift
	place.size = Vector3(1.4, 2.2, 1.4)
	return place
