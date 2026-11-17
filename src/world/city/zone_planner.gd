class_name ZonePlanner
extends RefCounted
## Legt die Zonen der Stadt fest: Kern, dann Vorstadt bis zum Kartenrand.
##
## Rein und deterministisch. Rueckgabe als [ZoneMap] ueber alle Blockfaecher.
##
## Der Kern ist das urspruengliche Tuermfeld (Radius 236 m); alles andere
## ist Vorstadt. Der [param rng] bleibt in der Signatur, wird aber nicht
## gebraucht: die Karte haengt nur vom Raster ab.

const DOWNTOWN_RADIUS := 236.0


## Straßenmittellinien einer Achse; beide Achsen sind identisch.
static func road_lines(city: CityConfig) -> Array[float]:
	var lines: Array[float] = []
	var half := float(city.grid_count - 1) * 0.5
	for i: int in city.grid_count:
		lines.append((float(i) - half) * city.block_spacing)
	return lines


## Legt die Zone je Fach fest und liefert die fertige Karte.
static func plan(city: CityConfig, _rng: RandomNumberGenerator) -> ZoneMap:
	var lines := road_lines(city)
	var bx := ZoneMap.boundaries(lines, city.half_extent)
	var bz := ZoneMap.boundaries(lines, city.half_extent)
	var columns := bx.size() - 1
	var rows := bz.size() - 1
	var zones: Array[int] = []
	for col: int in columns:
		for row: int in rows:
			zones.append(_base_zone(_center(bx, bz, col, row)))
	return ZoneMap.from_config(city, zones)


## Kern bis Kernradius, sonst Vorstadt.
static func _base_zone(center: Vector2) -> int:
	var square := maxf(absf(center.x), absf(center.y))
	if square <= DOWNTOWN_RADIUS:
		return ZoneMap.Zone.DOWNTOWN
	return ZoneMap.Zone.SUBURB


static func _center(bx: Array[float], bz: Array[float], col: int, row: int) -> Vector2:
	return Vector2((bx[col] + bx[col + 1]) * 0.5, (bz[row] + bz[row + 1]) * 0.5)
