extends "res://tests/test_case.gd"
## Tests für WorldMapData: Anzahl der Objekte, Punktgrenzen, Vela, Sperrzone.

const DATA := preload("res://src/world/region/world_map_data.gd")
const MAP_PATH := "res://resources/world/world_map.json"
const DISTRICT_KINDS: Array[StringName] = [
	&"core",
	&"center",
	&"docks",
	&"industry",
	&"slum",
	&"housing",
	&"suburb",
	&"rich",
]


## Das geladene Kartenmaterial (shared, nur gelesen).
func _data() -> WorldMapData:
	return DATA.load_file(MAP_PATH)


## Alle Objektzahlen aus dem Auftrag: 5 Gewässer, 7 Seen, 25 Bezirke, 12 Dörfer,
## 20 pois, 20 Straßen-Linien, 22 Landnutzungsflächen.
func test_counts_match() -> void:
	var data: WorldMapData = _data()
	assert_true(data != null, "Weltkarte konnte nicht geladen werden.")
	assert_eq(data.rivers.size(), 5)
	assert_eq(data.lakes.size(), 7)
	assert_eq(data.districts.size(), 25)
	assert_eq(data.settlements.size(), 12)
	assert_eq(data.pois.size(), 20)
	assert_eq(data.roads.size(), 20)
	assert_eq(data.land_use.size(), 22)


## Das flache Raster-Gebiet der Stadt: innen bis ±452, außen darüber hinaus.
func test_inside_flat_grid() -> void:
	var data: WorldMapData = _data()
	assert_true(data.is_inside_flat(0.0, 0.0), "Zentrum liegt nicht im Raster-Gebiet.")
	assert_true(data.is_inside_flat(451.0, -451.0), "Rand innen liegt nicht im Raster-Gebiet.")
	assert_false(data.is_inside_flat(453.0, 0.0), "Rand außen liegt im Raster-Gebiet.")
	assert_false(data.is_inside_flat(0.0, -453.0), "Rand außen liegt im Raster-Gebiet.")


## Straßen, Gewässer, Bezirke, Dörfer und pois liegen alle innerhalb ±5000.
func test_lines_and_points_inside_extent() -> void:
	var data: WorldMapData = _data()
	for river: WorldMapTypes.River in data.rivers:
		for point: Vector3 in river.points:
			assert_within(data, point.x, "x")
			assert_within(data, point.z, "z")
	for road: WorldMapTypes.RoadLine in data.roads:
		for point: Vector3 in road.points:
			assert_within(data, point.x, "x")
			assert_within(data, point.z, "z")
	for lake: WorldMapTypes.Lake in data.lakes:
		for point: Vector2 in lake.polygon:
			assert_within(data, point.x, "x")
			assert_within(data, point.y, "z")
	for district: WorldMapTypes.District in data.districts:
		for point: Vector2 in district.polygon:
			assert_within(data, point.x, "x")
			assert_within(data, point.y, "z")
		assert_within(data, district.center.x, "x")
		assert_within(data, district.center.y, "z")
	for village: WorldMapTypes.Settlement in data.settlements:
		assert_within(data, village.pos.x, "x")
		assert_within(data, village.pos.y, "z")
	for poi: WorldMapTypes.Poi in data.pois:
		assert_within(data, poi.pos.x, "x")
		assert_within(data, poi.pos.y, "z")


## Die Landnutzungsflächen ragen über die Karte hinaus (bis 5225 m): W1 schneidet sie
## auf die Kartengrenze zurück; deshalb wird hier nur die Randgrenze geprüft.
func test_land_use_within_spill_margin() -> void:
	var data: WorldMapData = _data()
	var margin := data.extent_max + 250.0
	for zone: WorldMapTypes.LandUseZone in data.land_use:
		for point: Vector2 in zone.polygon:
			assert_true(
				-abs(margin) <= point.x and point.x <= margin,
				"x außerhalb der Randgrenze (%f)." % point.x
			)
			assert_true(
				-abs(margin) <= point.y and point.y <= margin,
				"z außerhalb der Randgrenze (%f)." % point.y
			)


## Der erste Vela-Punkt ist Quelle an der Staumauer: (x, pegel, z).
func test_first_vela_point() -> void:
	var data: WorldMapData = _data()
	var vela := data.rivers[0]
	assert_eq(vela.id, &"vela")
	assert_eq(vela.points[0], Vector3(880.0, 880.0, -4380.0))


## Der Schleierfall: Position, Ober- und Unterkante aus dem JSON.
func test_waterfall() -> void:
	var data: WorldMapData = _data()
	assert_true(data.waterfall != null, "Wasserfall fehlt im geladenen Datensatz.")
	assert_eq(data.waterfall.name, &"Schleierfall")
	assert_eq(data.waterfall.pos, Vector2(-1850.0, -1250.0))
	assert_almost_eq(data.waterfall.top, 283.0, 0.01)
	assert_almost_eq(data.waterfall.bottom, 205.2, 0.01)


## Zentrum und Radius der Sperrzone Ostwind.
func test_exclusion_zone() -> void:
	var data: WorldMapData = _data()
	assert_true(data.exclusion != null, "Sperrzone fehlt im geladenen Datensatz.")
	assert_eq(data.exclusion.center, Vector2(3800.0, 3900.0))
	assert_almost_eq(data.exclusion.radius, 1500.0, 0.001)


## Jeder Bezirk hat eine der acht Arten und mindestens drei Polygonpunkte.
func test_district_kinds() -> void:
	var data: WorldMapData = _data()
	for district: WorldMapTypes.District in data.districts:
		assert_true(
			DISTRICT_KINDS.has(district.kind), "Bezirksart %s ist unbekannt." % district.kind
		)
		assert_true(district.polygon.size() >= 3, "Bezirk %s hat zu wenige Punkte." % district.name)


## Die Straßen-Arten: 1 highway, 11 road, 2 closed, 3 track, 2 rail, 1 cable.
func test_road_kinds() -> void:
	var data: WorldMapData = _data()
	var counts := {}
	for road: WorldMapTypes.RoadLine in data.roads:
		counts[road.kind] = int(counts.get(road.kind, 0)) + 1
	assert_eq(int(counts.get(&"highway", 0)), 1)
	assert_eq(int(counts.get(&"road", 0)), 11)
	assert_eq(int(counts.get(&"closed", 0)), 2)
	assert_eq(int(counts.get(&"track", 0)), 3)
	assert_eq(int(counts.get(&"rail", 0)), 2)
	assert_eq(int(counts.get(&"cable", 0)), 1)


## [value] muss innerhalb der Kartengrenzen liegen; [label] nennt die Achse im Fehlertext.
func assert_within(data: WorldMapData, value: float, label: String) -> void:
	assert_true(
		data.extent_min <= value and value <= data.extent_max,
		"%s außerhalb der Kartengrenze (%f)." % [label, value]
	)
