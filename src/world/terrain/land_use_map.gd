class_name LandUseMap
extends RefCounted
## Raster der Landnutzung in 20-m-Zellen über die ganze Karte (±5000 m).
##
## Rein: keine Nodes. Das Raster wird einmal aus den Kartendaten gefüllt;
## use_at() liest nur die Zelle. Die Sperrzone bleibt ein Flag, ihre Zellen
## behalten ihre eigene Farbe (Auftrag Abschnitt 3).

const CELL := 20.0
const CELLS := 500
const ORIGIN := -5000.0

enum Use { GRASS, FIELD, MEADOW, FOREST, DEAD_FOREST, WASTE, SALT, WATER, DISTRICT, ZONE }

## Die Landnutzungsarten der Karte als Use-Werte; unbekannte Arten bleiben Grün.
const USE_BY_KIND: Dictionary = {
	&"field": Use.FIELD,
	&"meadow": Use.MEADOW,
	&"forest": Use.FOREST,
	&"dead": Use.DEAD_FOREST,
	&"waste": Use.WASTE,
	&"salt": Use.SALT,
}

var _cells: PackedInt32Array = PackedInt32Array()
var _zone_center: Vector2 = Vector2.ZERO
var _zone_radius: float = 0.0


## Füllt das Raster aus den geladenen Kartendaten.
static func from_map(data: WorldMapData) -> LandUseMap:
	var map := LandUseMap.new()
	map._fill(data)
	return map


## Die Landnutzung an (x, z); Punkte außerhalb der Karte klemmt die Randzelle.
func use_at(x: float, z: float) -> int:
	return _cells[_index_of(x, z)]


## Liegt (x, z) im Kreis der Sperrzone Ostwind?
func in_zone(x: float, z: float) -> bool:
	if _zone_radius <= 0.0:
		return false
	return (_zone_center - Vector2(x, z)).length() <= _zone_radius


## Die Zelle (col, row) zu (x, z); außerhalb geklemmt.
func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(_column_of(x), _column_of(z))


## Spaltenweise Ablegung: der Zellindex zu (x, z).
func _index_of(x: float, z: float) -> int:
	return _column_of(x) * CELLS + _column_of(z)


## Der Zellenindex zu einem Koordinatenwert, an die Karte geklemmt.
func _column_of(value: float) -> int:
	return clampi(int((value - ORIGIN) / CELL), 0, CELLS - 1)


## Füllt: zuerst Grün, dann Landnutzung, dann Bezirke, dann Wasser.
func _fill(data: WorldMapData) -> void:
	_cells.resize(CELLS * CELLS)
	if data.exclusion != null:
		_zone_center = data.exclusion.center
		_zone_radius = data.exclusion.radius
	for zone: WorldMapTypes.LandUseZone in data.land_use:
		_paint_polygon(zone.polygon, _use_for(zone.kind))
	for district: WorldMapTypes.District in data.districts:
		_paint_polygon(district.polygon, Use.DISTRICT)
	for lake: WorldMapTypes.Lake in data.lakes:
		_paint_polygon(lake.polygon, Use.WATER)
	for river: WorldMapTypes.River in data.rivers:
		_paint_band(river.points, river.width)


## Der Use-Wert zu einer Landnutzungsart; unbekannte Arten bleiben Grün.
func _use_for(kind: StringName) -> int:
	return int(USE_BY_KIND.get(kind, Use.GRASS))


## Füllt die Zellen innerhalb eines Polygons (even-odd-Füllung, Zeilenscan).
func _paint_polygon(polygon: PackedVector2Array, use: int) -> void:
	if polygon.size() < 3:
		return
	var bounds := _bounds(polygon)
	for row in range(_column_of(bounds.position.y), _column_of(bounds.end.y) + 1):
		var xs := _crossings_at(polygon, _center(row))
		xs.sort()
		for pair in range(int(xs.size()) / 2):
			_paint_row(row, xs[pair * 2], xs[pair * 2 + 1], use)


## Die Schnittpunkte aller Kanten des Polygons mit der Zeile bei [z].
func _crossings_at(polygon: PackedVector2Array, z: float) -> Array:
	var xs: Array = []
	var count := polygon.size()
	for i in range(count):
		var from := polygon[i]
		var to := polygon[(i + 1) % count]
		if (from.y > z) != (to.y > z):
			var t := (z - from.y) / (to.y - from.y)
			xs.append(from.x + t * (to.x - from.x))
	return xs


## Die Begrenzung des Polygons, innerhalb der Karte.
func _bounds(polygon: PackedVector2Array) -> Rect2:
	var low := Vector2(polygon[0].x, polygon[0].y)
	var high := low
	for point: Vector2 in polygon:
		low = Vector2(minf(low.x, point.x), minf(low.y, point.y))
		high = Vector2(maxf(high.x, point.x), maxf(high.y, point.y))
	return Rect2(low, high - low)


## Der Mittelwert einer Zeile oder Spalte in Weltkoordinaten.
func _center(index: int) -> float:
	return ORIGIN + float(index) * CELL + CELL * 0.5


## Füllt eine Zeile von [from_x] bis [to_x] mit [use].
func _paint_row(row: int, from_x: float, to_x: float, use: int) -> void:
	for col in range(_column_of(from_x), _column_of(to_x) + 1):
		_cells[col * CELLS + row] = use


## Das Flussband: je Abschnitt wird ein Kasten um die Mittellinie gefüllt.
func _paint_band(points: PackedVector3Array, width: float) -> void:
	var half := width * 0.5
	for i in range(points.size() - 1):
		var from := points[i]
		var to := points[i + 1]
		var steps := maxi(int((to - from).length() / CELL), 1)
		for step in range(steps + 1):
			var t := float(step) / float(steps)
			_paint_box(from.x + (to.x - from.x) * t, from.z + (to.z - from.z) * t, half)


## Füllt den Kasten um (x, z) mit der halben Breite [half] als Wasser.
func _paint_box(x: float, z: float, half: float) -> void:
	for row in range(_column_of(z - half), _column_of(z + half) + 1):
		for col in range(_column_of(x - half), _column_of(x + half) + 1):
			_cells[col * CELLS + row] = Use.WATER
