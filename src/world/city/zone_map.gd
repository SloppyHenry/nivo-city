class_name ZoneMap
extends RefCounted
## Zonenkarte der Region: genau eine Zone je Blockfach.
##
## Reine Daten (aus dem [ZonePlanner]); keine Nodes. Indizes: Spalten-zuerst,
## `index = col * rows + row`. Punkte in der xz-Ebene (Vector2: x=x, y=z).

enum Zone { DOWNTOWN, SUBURB, INDUSTRY, PARK, WATER, RURAL }

## Rueckgabe für Fachnummern außerhalb der Karte.
const NO_ZONE := -1

var config: CityConfig
var columns: int = 0
var rows: int = 0
## Fachraender entlang der x-Achse (Straßenmittellinien plus Kartenrand).
var bounds_x: Array[float] = []
## Fachraender entlang der z-Achse.
var bounds_z: Array[float] = []
## Zone-Enum-Wert je Fach (indexgleich mit [cell_of]).
var zones: Array[int] = []


## Fachraender einer Achse: Kartenrand, Straßenmittellinien, Kartenrand.
static func boundaries(lines: Array[float], half: float) -> Array[float]:
	var result: Array[float] = [-half]
	result.append_array(lines)
	result.append(half)
	return result


## Baut die Karte aus einer Zone-Liste; falsche Langen fuellen auf Land auf.
static func from_config(city: CityConfig, zone_list: Array[int]) -> ZoneMap:
	var map := ZoneMap.new()
	map.config = city
	var lines := ZonePlanner.road_lines(city)
	map.bounds_x = boundaries(lines, city.half_extent)
	map.bounds_z = boundaries(lines, city.half_extent)
	map.columns = map.bounds_x.size() - 1
	map.rows = map.bounds_z.size() - 1
	var want: int = map.columns * map.rows
	for i: int in want:
		if i < zone_list.size():
			map.zones.append(zone_list[i])
		else:
			map.zones.append(Zone.RURAL)
	return map


## Fachindex zu einem Punkt; Punkte außerhalb der Karte klemmen an den Rand.
func cell_of(point: Vector2) -> int:
	var col := _index_in(bounds_x, point.x)
	var row := _index_in(bounds_z, point.y)
	return col * rows + row


## Zone des Fachs bei (col, row); außerhalb der Karte [NO_ZONE].
func zone_at_cell(col: int, row: int) -> int:
	if col < 0 or col >= columns or row < 0 or row >= rows:
		return NO_ZONE
	return zones[col * rows + row]


## Zone des Fachs, das den Punkt enthaelt.
func zone_at(point: Vector2) -> int:
	return zones[cell_of(point)]


## Mittelpunkt eines Fachs in der xz-Ebene.
func cell_center(index: int) -> Vector2:
	var col := index / rows
	var row := index % rows
	var x := (bounds_x[col] + bounds_x[col + 1]) * 0.5
	var z := (bounds_z[row] + bounds_z[row + 1]) * 0.5
	return Vector2(x, z)


## Rechteck eines Fachs (min_x/min_z und Breite x Tiefe).
func cell_rect(index: int) -> Rect2:
	var col := index / rows
	var row := index % rows
	var corner := Vector2(bounds_x[col], bounds_z[row])
	var size := Vector2(bounds_x[col + 1], bounds_z[row + 1]) - corner
	return Rect2(corner, size)


func cell_count() -> int:
	return zones.size()


## Alle Fachindizes einer Zone, aufsteigend.
func cells_of_zone(zone: int) -> Array[int]:
	var result: Array[int] = []
	for i: int in zones.size():
		if zones[i] == zone:
			result.append(i)
	return result


## Fachindex innerhalb eines Randarrays; klemmt an das letzte Fach.
func _index_in(bounds: Array[float], value: float) -> int:
	var last := bounds.size() - 2
	var i := 0
	while i < last and bounds[i + 1] <= value:
		i += 1
	return i
