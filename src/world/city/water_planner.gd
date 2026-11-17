class_name WaterPlanner
extends Object
## Bauplan des Kanals: Flussband am Südrand der Karte.
##
## Rein und testbar; die Geometrie baut [WaterProps.build_river]. Das Band
## liegt am Auenrand, damit die Fahrbahnlinien es queren koennen.

const RIVER_WIDTH := 12.0
const WATER_TOP := -0.45
const WATER_BOTTOM := -1.4


## Flussband am Südrand: von -half bis -half + RIVER_WIDTH, ueber die ganze x-Achse.
static func river_rect(half: float) -> Rect2:
	return Rect2(Vector2(-half, -half), Vector2(half * 2.0, RIVER_WIDTH))


## Nordkante des Flussbands: die Oberkante des Ufers.
static func river_shore(half: float) -> float:
	return river_rect(half).end.y
