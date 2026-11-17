extends "res://tests/test_case.gd"
## Tests fuer WaterPlanner: Flussband am Suedrand und Uferlinie.

const EPSILON := 0.0001
## Halbe Kantenlaenge der Teststadt.
const HALF := 236.0
## Breite des Flussbands.
const RIVER_WIDTH := 12.0


## Das Flussband liegt am Suedrand und ueberquert die ganze x-Achse.
func test_river_band_at_south_edge() -> void:
	var rect := WaterPlanner.river_rect(HALF)
	assert_true(rect.position.y == -HALF, "Band beginnt am Suedrand.")
	assert_almost_eq(rect.size.y, RIVER_WIDTH, EPSILON, "Bandbreite.")
	assert_true(rect.position.x == -HALF, "Band beginnt im Westen.")
	assert_true(rect.end.x == HALF, "Band endet im Osten.")


## Die Uferlinie ist die Nordkante des Bands.
func test_shore_is_band_top() -> void:
	assert_almost_eq(
		WaterPlanner.river_shore(HALF), WaterPlanner.river_rect(HALF).end.y, EPSILON, "Uferlinie."
	)


## Das Straßennetz wird am Ufer ausgeschnitten: kein Rechteck suedlich.
func test_network_carves_river() -> void:
	var cfg := CityConfig.new()
	cfg.grid_count = 9
	cfg.half_extent = HALF
	var net := RoadNetwork.build(cfg)
	var shore := WaterPlanner.river_shore(HALF)
	for slab: Rect2 in net.sidewalk_slabs:
		assert_true(slab.position.y >= shore, "Platte suedlich des Ufers.")
	for lot: Rect2 in net.building_lots:
		assert_true(lot.position.y >= shore, "Baugrund suedlich des Ufers.")
	for line: Rect2 in net.center_lines:
		assert_true(line.position.y >= shore, "Mittellinie suedlich des Ufers.")
	for stripe: Rect2 in net.zebra_stripes:
		assert_true(stripe.position.y >= shore, "Ueberweg suedlich des Ufers.")
