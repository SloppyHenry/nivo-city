extends "res://tests/test_case.gd"
## Tests für ZonePlanner (Kern und Vorstadt, keine weiteren Zonen).

const SEED_A := 7
const SEED_B := 11
const SEED_C := 4300
const LARGE_GRID := 17
const LARGE_HALF := 452.0
const SMALL_GRID := 3
const SMALL_HALF := 104.0
const CELLS_SMALL := 16


## Stadt mit vorgegebenem Seed und Raster.
func _plan(grid: int, half: float, seed_value: int) -> ZoneMap:
	var cfg := CityConfig.new()
	cfg.grid_count = grid
	cfg.half_extent = half
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return ZonePlanner.plan(cfg, rng)


func test_same_seed_gives_same_map() -> void:
	var a := _plan(LARGE_GRID, LARGE_HALF, SEED_A)
	var b := _plan(LARGE_GRID, LARGE_HALF, SEED_A)
	assert_true(a.zones == b.zones, "Gleicher Seed ergibt identische Zonenliste.")


func test_map_does_not_depend_on_seed() -> void:
	var a := _plan(LARGE_GRID, LARGE_HALF, SEED_A)
	var b := _plan(LARGE_GRID, LARGE_HALF, SEED_B)
	assert_true(a.zones == b.zones, "Die Zonenkarte haengt nur vom Raster ab.")


func test_center_is_downtown() -> void:
	var map := _plan(LARGE_GRID, LARGE_HALF, SEED_C)
	assert_eq(map.zone_at(Vector2(0.0, 0.0)), ZoneMap.Zone.DOWNTOWN, "Das Zentrum liegt im Kern.")


func test_ring_between_core_and_edge_is_suburb() -> void:
	var map := _plan(LARGE_GRID, LARGE_HALF, SEED_C)
	assert_eq(
		map.zone_at(Vector2(300.0, 300.0)),
		ZoneMap.Zone.SUBURB,
		"Der Ring um den Kern ist Vorstadt."
	)


func test_far_corner_is_suburb() -> void:
	var map := _plan(LARGE_GRID, LARGE_HALF, SEED_C)
	assert_eq(
		map.zone_at(Vector2(420.0, 420.0)), ZoneMap.Zone.SUBURB, "Auch der Rand ist Vorstadt."
	)


func test_only_two_zones_exist() -> void:
	var map := _plan(LARGE_GRID, LARGE_HALF, SEED_C)
	assert_true(map.cells_of_zone(ZoneMap.Zone.DOWNTOWN).size() > 0, "Es gibt einen Kern.")
	assert_true(map.cells_of_zone(ZoneMap.Zone.SUBURB).size() > 0, "Es gibt Vorstadt.")
	for i: int in map.cell_count():
		assert_true(
			map.zones[i] == ZoneMap.Zone.DOWNTOWN or map.zones[i] == ZoneMap.Zone.SUBURB,
			"Nur Kern oder Vorstadt."
		)


func test_small_map_covers_every_cell() -> void:
	var map := _plan(SMALL_GRID, SMALL_HALF, SEED_A)
	assert_eq(map.cell_count(), CELLS_SMALL, "Ein Fach je Blockfach des 3x3-Rasters.")
	for i: int in map.cell_count():
		assert_true(
			map.zones[i] == ZoneMap.Zone.DOWNTOWN or map.zones[i] == ZoneMap.Zone.SUBURB,
			"Nur Kern oder Vorstadt."
		)
