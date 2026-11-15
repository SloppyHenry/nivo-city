extends "res://tests/test_case.gd"
## Tests fuer WaterPlanner: Flussband, Teich, Steg und Boot.

const SEED_A := 3
const SEED_B := 9
const SEED_PLAN := 1337
const EPSILON := 0.0001
## Halbe Kantenlange der Teststadt.
const HALF := 236.0
## Ein Blockfach der Teststadt: 40 x 40 mm um die Mitte.
const CELL := Rect2(Vector2(-20.0, -20.0), Vector2(40.0, 40.0))
## Breite des Flussbands.
const RIVER_WIDTH := 12.0


## Wasser-Bau eines Blockfachrects mit vorgegebenem Seed.
func _specs(seed_value: int, cell := CELL) -> Array[WaterPlanner.Spec]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return WaterPlanner.plan(cell, rng)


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


## Gleicher Seed ergibt denselben Plan.
func test_plan_is_deterministic() -> void:
	var a := _specs(SEED_PLAN)
	var b := _specs(SEED_PLAN)
	assert_eq(a.size(), b.size(), "Anzahl der Bauteile muss gleich sein.")
	assert_true(not a.is_empty(), "Mindestens ein Bauteil erwartet.")
	assert_almost_eq(a[0].rect.position.x, b[0].rect.position.x, EPSILON, "erste Position.")


## Teich, Ufer, Steg und Boot erscheinen in dieser Reihenfolge.
func test_spec_kinds_in_order() -> void:
	var specs := _specs(SEED_PLAN)
	assert_eq(specs[0].kind, WaterPlanner.Kind.SHORE, "Ufer zuerst.")
	assert_eq(specs[1].kind, WaterPlanner.Kind.POND, "Teich danach.")
	assert_eq(specs[2].kind, WaterPlanner.Kind.PIER, "Steg danach.")
	assert_eq(specs[3].kind, WaterPlanner.Kind.BOAT, "Boot zuletzt.")


## Der Teich bleibt im Fach und das Ufer umschliesst ihn.
func test_pond_inside_cell_and_shore_around() -> void:
	var specs := _specs(SEED_PLAN)
	var shore := specs[0].rect
	var pond := specs[1].rect
	assert_true(pond.position.x >= CELL.position.x, "Teich zu weit westlich.")
	assert_true(pond.end.x <= CELL.end.x, "Teich zu weit ostlich.")
	assert_true(pond.position.y >= CELL.position.y, "Teich zu weit suedlich.")
	assert_true(pond.end.y <= CELL.end.y, "Teich zu weit nordlich.")
	assert_true(shore.position.x <= pond.position.x, "Ufer fehlt westlich.")
	assert_true(shore.end.y >= pond.end.y, "Ufer fehlt nordlich.")


## Der Steg reicht vom Suedufer in den Teich und bleibt darin.
func test_pier_reaches_into_pond() -> void:
	var specs := _specs(SEED_PLAN)
	var pond := specs[1].rect
	var pier := specs[2].rect
	assert_true(pier.position.y < pond.end.y, "Steg beginnt suedlich des Teichs.")
	assert_true(pier.end.y <= pond.end.y, "Steg ragt uber den Teich hinaus.")
	assert_true(pier.position.x >= pond.position.x, "Steg zu weit westlich.")
	assert_true(pier.end.x <= pond.end.x, "Steg zu weit ostlich.")


## Das Boot liegt im Teich und bleibt in der Nordhalfte.
func test_boat_inside_pond() -> void:
	var specs := _specs(SEED_PLAN)
	var pond := specs[1].rect
	var boat := specs[3].center
	assert_true(boat.x >= pond.position.x and boat.x <= pond.end.x, "Boot westlich oder ostlich.")
	assert_true(boat.y >= pond.position.y and boat.y <= pond.end.y, "Boot suedlich oder nordlich.")


## Das Strassennetz wird am Ufer ausgeschnitten: kein Rechteck suüdlich.
func test_network_carves_river() -> void:
	var cfg := CityConfig.new()
	cfg.grid_count = 9
	cfg.half_extent = HALF
	var net := RoadNetwork.build(cfg)
	var shore := WaterPlanner.river_shore(HALF)
	for slab: Rect2 in net.sidewalk_slabs:
		assert_true(slab.position.y >= shore, "Platte suüdlich des Ufers.")
	for lot: Rect2 in net.building_lots:
		assert_true(lot.position.y >= shore, "Baugrund suüdlich des Ufers.")
	for line: Rect2 in net.center_lines:
		assert_true(line.position.y >= shore, "Mittellinie suüdlich des Ufers.")
	for stripe: Rect2 in net.zebra_stripes:
		assert_true(stripe.position.y >= shore, "Überweg suüdlich des Ufers.")


## Der Seed verschiebt den Teich, aber das Wasser bleibt im Fach.
func test_seed_moves_pond() -> void:
	var a := _specs(SEED_A)[1].rect
	var b := _specs(SEED_B)[1].rect
	assert_true(absf(a.position.x - b.position.x) > EPSILON, "Seed muss den Teich verschieben.")
	assert_true(a.position.x >= CELL.position.x and b.position.x >= CELL.position.x, "Fachgrenze.")
