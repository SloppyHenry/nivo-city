extends "res://tests/test_case.gd"
## Tests für ZonePlanner (Kern, Vorstadt, Cluster, Land).

const SEED_A := 7
const SEED_B := 11
const SEED_C := 4300
const LARGE_GRID := 17
const LARGE_HALF := 452.0
const SMALL_GRID := 3
const SMALL_HALF := 104.0
const CELLS_SMALL := 16


## Region mit vorgegebenem Seed und Raster.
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


func test_different_seed_gives_other_map() -> void:
	var a := _plan(LARGE_GRID, LARGE_HALF, SEED_A)
	var b := _plan(LARGE_GRID, LARGE_HALF, SEED_B)
	assert_true(a.zones != b.zones, "Anderer Seed ergibt eine andere Karte.")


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


func test_far_corner_is_not_a_settlement_zone() -> void:
	var map := _plan(LARGE_GRID, LARGE_HALF, SEED_C)
	var zone := map.zone_at(Vector2(420.0, 420.0))
	assert_true(
		zone != ZoneMap.Zone.DOWNTOWN and zone != ZoneMap.Zone.SUBURB,
		"Der Rand ist Land, Industrie, Park oder Wasser."
	)


func test_clusters_are_present() -> void:
	var map := _plan(LARGE_GRID, LARGE_HALF, SEED_C)
	assert_true(map.cells_of_zone(ZoneMap.Zone.INDUSTRY).size() >= 4, "Ein Industriecluster.")
	assert_true(map.cells_of_zone(ZoneMap.Zone.WATER).size() >= 4, "Ein Wassercluster.")
	assert_true(map.cells_of_zone(ZoneMap.Zone.PARK).size() >= 1, "Mindestens ein Park.")
	assert_true(map.cells_of_zone(ZoneMap.Zone.RURAL).size() >= 1, "Land bleibt uebrig.")


func test_small_map_has_no_edge_clusters() -> void:
	var map := _plan(SMALL_GRID, SMALL_HALF, SEED_A)
	assert_eq(map.cell_count(), CELLS_SMALL, "Ein Fach je Blockfach des 3x3-Rasters.")
	assert_true(map.cells_of_zone(ZoneMap.Zone.WATER).is_empty(), "Ohne Randfach kein Wasser.")
	assert_true(
		map.cells_of_zone(ZoneMap.Zone.INDUSTRY).is_empty(), "Ohne Randfach keine Industrie."
	)


func test_all_cells_have_a_known_zone() -> void:
	var map := _plan(LARGE_GRID, LARGE_HALF, SEED_B)
	for i: int in map.cell_count():
		assert_true(
			map.zones[i] >= ZoneMap.Zone.DOWNTOWN and map.zones[i] <= ZoneMap.Zone.RURAL,
			"Zone-Werte liegen zwischen 0 und 5."
		)
