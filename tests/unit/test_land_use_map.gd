extends "res://tests/test_case.gd"
## Tests für LandUseMap: die Prüf-Punkte aus dem Auftrag, Sperrzone und Klemmen.

const MAP_PATH := "res://resources/world/world_map.json"

var _raster: LandUseMap = null


## Das Raster der Karte; wird einmal gebaut und dann nur gelesen.
func _map() -> LandUseMap:
	if _raster == null:
		_raster = LandUseMap.from_map(WorldMapData.load_file(MAP_PATH))
	return _raster


## Die gemessenen Prüf-Punkte: Spiegelsee, Dunkelwald, Kornebene, Mitte.
func test_sample_points() -> void:
	var map := _map()
	assert_eq(
		map.use_at(2633.5, -909.6), LandUseMap.Use.WATER, "Spiegelsee-Mittel ist kein Wasser."
	)
	assert_eq(
		map.use_at(4000.0, -1000.0),
		LandUseMap.Use.FOREST,
		"Dunkelwald bei (4000, -1000) ist kein Wald."
	)
	assert_eq(
		map.use_at(3200.0, 2200.0),
		LandUseMap.Use.FIELD,
		"Kornebene bei (3200, 2200) ist kein Feld."
	)
	assert_eq(map.use_at(0.0, 0.0), LandUseMap.Use.DISTRICT, "Mitte (0, 0) ist kein Bezirk.")


## Die Sperrzone ist ein Flag; ihre Zellen behalten ihre eigene Farbe.
func test_zone_flag() -> void:
	var map := _map()
	assert_true(map.in_zone(3800.0, 3900.0), "Zentrum der Sperrzone fehlt.")
	assert_true(map.in_zone(3800.0, 5300.0), "1400 m unter dem Zentrum fehlt in der Sperrzone.")
	assert_false(map.in_zone(3800.0, 5500.0), "1600 m unter dem Zentrum gehört zur Sperrzone.")
	assert_false(map.in_zone(0.0, 0.0), "Das Stadt-Raster liegt in der Sperrzone.")
	assert_eq(map.use_at(3800.0, 3900.0), LandUseMap.Use.GRASS, "Sperrzone hat eine eigene Farbe.")


## Punkte ohne Polygon bleiben Grün.
func test_grass_outside_polygons() -> void:
	var map := _map()
	assert_eq(map.use_at(-4600.0, 1000.0), LandUseMap.Use.GRASS, "Freie Fläche ist nicht Grün.")


## Wasser überschreibt den Bezirk: die Vela liegt im Bezirk Velahafen.
func test_water_over_district() -> void:
	var map := _map()
	assert_eq(
		map.use_at(-549.2, -504.3),
		LandUseMap.Use.WATER,
		"Die Vela im Bezirk Velahafen ist kein Wasser."
	)


## cell_of und use_at klemmen nach außen auf die Randzelle.
func test_cell_of_and_clamping() -> void:
	var map := _map()
	assert_eq(map.cell_of(-5000.0, -5000.0), Vector2i(0, 0), "Ursprung der Karte ist nicht (0, 0).")
	assert_eq(
		map.cell_of(5000.0, 5000.0), Vector2i(499, 499), "Rand der Karte ist nicht (499, 499)."
	)
	assert_eq(map.cell_of(6000.0, 6000.0), Vector2i(499, 499), "Rand außerhalb ist nicht geklemmt.")
	assert_eq(map.use_at(-6000.0, -6000.0), map.use_at(-5000.0, -5000.0), "Klemmen fehlt.")


## jede Zelle hat einen Wert aus dem Enum; ZONE wird nie gesetzt.
func test_all_cells_have_a_known_use() -> void:
	var map := _map()
	var water := 0
	var district := 0
	var unknown := 0
	for row: int in range(LandUseMap.CELLS):
		for col: int in range(LandUseMap.CELLS):
			var use := map.use_at(
				LandUseMap.ORIGIN + float(col) * LandUseMap.CELL,
				LandUseMap.ORIGIN + float(row) * LandUseMap.CELL
			)
			if (
				use < LandUseMap.Use.GRASS
				or use > LandUseMap.Use.DISTRICT
				or use == LandUseMap.Use.ZONE
			):
				unknown += 1
			if use == LandUseMap.Use.WATER:
				water += 1
			if use == LandUseMap.Use.DISTRICT:
				district += 1
	assert_eq(unknown, 0, "Zellen mit unbekannter Landnutzung: %d." % unknown)
	assert_true(water > 0, "Kein Wasser im Raster gefunden.")
	assert_true(district > 0, "Kein Bezirk im Raster gefunden.")
