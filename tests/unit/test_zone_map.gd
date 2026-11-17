extends "res://tests/test_case.gd"
## Tests für ZoneMap (Daten und Zugriff).

const GRID := 3
const HALF := 104.0
const ROWS := 4
const COLS := 4
const CELLS := COLS * ROWS


## Kleine Karte: Rand-Array, dann eine Zone je Fach.
func _map() -> ZoneMap:
	var cfg := CityConfig.new()
	cfg.grid_count = GRID
	cfg.half_extent = HALF
	var zones: Array[int] = []
	for i: int in CELLS:
		zones.append(i % 2)
	return ZoneMap.from_config(cfg, zones)


func test_boundaries_include_map_edges() -> void:
	var bounds := ZoneMap.boundaries([-44.0, 0.0, 44.0], HALF)
	assert_eq(bounds.size(), 5, "Rand einer Straße plus zwei Kartenraender.")
	assert_eq(bounds[0], -HALF, "Erster Rand ist der Kartenrand.")
	assert_eq(bounds[4], HALF, "Letzter Rand ist der Kartenrand.")


func test_from_config_fills_missing_with_suburb() -> void:
	var cfg := CityConfig.new()
	cfg.grid_count = GRID
	cfg.half_extent = HALF
	var short: Array[int] = [ZoneMap.Zone.DOWNTOWN]
	var map := ZoneMap.from_config(cfg, short)
	assert_eq(map.cell_count(), CELLS, "Ein Fach je Blockfach der Konfiguration.")
	assert_eq(map.zones[CELLS - 1], ZoneMap.Zone.SUBURB, "Fehlende Eintraege sind Vorstadt.")


func test_cell_of_clamps_outside_points() -> void:
	var map := _map()
	assert_eq(
		map.cell_of(Vector2(1000.0, 1000.0)), CELLS - 1, "Punkt rechts oben klemmt ans letzte Fach."
	)
	assert_eq(map.cell_of(Vector2(-1000.0, -1000.0)), 0, "Punkt links unten klemmt ins erste Fach.")


func test_zone_at_matches_index_of_cell() -> void:
	var map := _map()
	var cell := map.cell_of(Vector2(60.0, -20.0))
	assert_eq(map.zone_at(Vector2(60.0, -20.0)), map.zones[cell], "Zone des Fachs am Punkt.")


func test_zone_at_cell_out_of_range() -> void:
	var map := _map()
	assert_eq(map.zone_at_cell(-1, 0), ZoneMap.NO_ZONE, "Links neben der Karte: kein Zone.")
	assert_eq(map.zone_at_cell(0, ROWS), ZoneMap.NO_ZONE, "Unterhalb der Karte: kein Zone.")


func test_cell_center_and_rect_match() -> void:
	var map := _map()
	var rect := map.cell_rect(5)
	var center := map.cell_center(5)
	assert_almost_eq(center.x, rect.position.x + rect.size.x * 0.5, 0.0001, "Mitte x.")
	assert_almost_eq(center.y, rect.position.y + rect.size.y * 0.5, 0.0001, "Mitte z.")
	assert_almost_eq(rect.size.x, 44.0, 0.0001, "Fachbreite ist Blockabstand.")


func test_cells_of_zone_collects_all() -> void:
	var map := _map()
	var found := map.cells_of_zone(map.zones[2])
	assert_true(found.has(2), "Das Fach selbst gehoelt dazu.")
	assert_true(found.size() >= 1, "Mindestens ein Fach je Zone.")
