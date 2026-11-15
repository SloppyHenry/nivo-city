extends "res://tests/test_case.gd"
## Tests für BuildingPlanner und BuildingSpec.

const SEED_PLAN := 1337
const SEED_A := 1
const SEED_B := 2
## Toleranz für reine Vergleichungen (keine Toleranz im Sinne der Vorgaben).
const EPSILON := 0.0001
## Untergrenze für die Anzahl der Gebäude der Teststadt.
const MIN_BUILDINGS := 100
## Höhenband der Kerngebäude (NEAR_HEIGHT + TALL_EXTRA + CENTER_BONUS).
const NEAR_MIN: float = 6.0
const NEAR_MAX: float = 56.0
## Höhenband der Gebäude im Umland.
const FAR_MIN: float = 10.0
const FAR_MAX: float = 45.0


## Baugrundstücke der Standardstadt (3x3-Raster).
func _lots() -> Array[Rect2]:
	var cfg := CityConfig.new()
	return RoadNetwork.build(cfg).building_lots


## Baupläne der Stadt mit vorgegebenem Seed.
func _plan(seed_value: int) -> Array[BuildingSpec]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return BuildingPlanner.plan(_lots(), rng)


## Gleicher Seed ergibt denselben Plan (Anzahl und Höhen).
func test_plan_is_deterministic() -> void:
	var a: Array[BuildingSpec] = _plan(SEED_PLAN)
	var b: Array[BuildingSpec] = _plan(SEED_PLAN)
	assert_eq(a.size(), b.size(), "Anzahl der Gebäude muss gleich sein.")
	assert_true(not a.is_empty(), "Mindestens ein Gebäude erwartet.")
	var last: int = a.size() - 1
	assert_almost_eq(a[0].height, b[0].height, EPSILON, "Erste Höhe.")
	assert_almost_eq(a[last].height, b[last].height, EPSILON, "Letzte Höhe.")


## Unterschiedliche Seeds führen zu anderen Höhen.
func test_different_seed_differs() -> void:
	var a: Array[BuildingSpec] = _plan(SEED_A)
	var b: Array[BuildingSpec] = _plan(SEED_B)
	assert_true(not a.is_empty() and not b.is_empty(), "Plan ist leer.")
	var diff: float = absf(a[0].height - b[0].height)
	assert_true(diff > EPSILON, "Erste Höhe muss sich unterscheiden.")


## Jedes Gebäude bleibt in seinem Baugrundstück.
func test_buildings_stay_inside_lots() -> void:
	var lots: Array[Rect2] = _lots()
	assert_true(not lots.is_empty(), "Baugrundstücke fehlen.")
	for spec: BuildingSpec in _plan(SEED_PLAN):
		var inside: bool = false
		for lot: Rect2 in lots:
			if lot.grow(EPSILON).encloses(spec.footprint):
				inside = true
		assert_true(inside, "Gebäude liegt außerhalb aller Grundstücke.")


## Die Höhen halten die vorgegebenen Bänder ein; Kran und Tankstelle sind
## Sonderflchen mit eigenen Hhen.
func test_heights_in_range() -> void:
	for spec: BuildingSpec in _plan(SEED_PLAN):
		if spec.crane or spec.gas:
			continue
		if spec.near:
			assert_true(
				spec.height >= NEAR_MIN and spec.height <= NEAR_MAX,
				"Höhe im Kern außerhalb: %f" % spec.height
			)
		else:
			assert_true(
				spec.height >= FAR_MIN and spec.height <= FAR_MAX,
				"Höhe im Umland außerhalb: %f" % spec.height
			)


## Der Rücksprung liegt in der Grundfläche und setzt die Höhe hoch.
func test_setback_inside_footprint() -> void:
	var count: int = 0
	for spec: BuildingSpec in _plan(SEED_PLAN):
		if not spec.has_setback:
			continue
		count += 1
		assert_true(
			spec.footprint.grow(EPSILON).encloses(spec.setback),
			"Rücksprung außerhalb der Grundfläche."
		)
		assert_true(spec.top_height() > spec.height, "Rücksprung hebt nicht über.")
	assert_true(count > 0, "Mindestens ein Rücksprung erwartet.")


## Die Teststadt wird dicht genug bebaut.
func test_city_has_enough_buildings() -> void:
	var count: int = _plan(SEED_PLAN).size()
	assert_true(count > MIN_BUILDINGS, "Zu wenige Gebäude: %d" % count)


## Dachrequisiten gibt es ausschlieslich im Kern; Kran und Tankstelle im
## Umland bringen ihre eigenen Bauteile mit.
func test_roof_units_only_near() -> void:
	for spec: BuildingSpec in _plan(SEED_PLAN):
		if spec.near or spec.crane or spec.gas:
			continue
		assert_true(spec.roof_units.is_empty(), "Dachbauteile im Umland.")
		assert_true(spec.tanks.is_empty(), "Wassertank im Umland.")


## Mit Zonenkarte werden nur Grundstücke der Innenstadt bebaut.
func test_zone_map_limits_buildings_to_downtown() -> void:
	var cfg := _big_cfg()
	var map := ZonePlanner.plan(cfg, _rng(SEED_A))
	var lots: Array[Rect2] = RoadNetwork.build(cfg).building_lots
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED_PLAN
	var specs: Array[BuildingSpec] = BuildingPlanner.plan(lots, rng, map)
	assert_true(specs.size() > 0, "Ohne Zonenkarte fehlt die Bebauung.")
	for spec: BuildingSpec in specs:
		var zone: int = map.zone_at(spec.footprint.get_center())
		assert_eq(zone, ZoneMap.Zone.DOWNTOWN, "Gebäude außerhalb der Innenstadt.")


## Mit Zonenkarte bleibt die Zahl der Gebäude kleiner als ohne.
func test_zone_map_fewer_buildings_than_without() -> void:
	var cfg := _big_cfg()
	var map := ZonePlanner.plan(cfg, _rng(SEED_A))
	var lots: Array[Rect2] = RoadNetwork.build(cfg).building_lots
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED_PLAN
	var zoned: Array[BuildingSpec] = BuildingPlanner.plan(lots, rng, map)
	var open_rng := RandomNumberGenerator.new()
	open_rng.seed = SEED_PLAN
	var open: Array[BuildingSpec] = BuildingPlanner.plan(lots, open_rng)
	assert_true(zoned.size() < open.size(), "Die Zonenkarte muss die Bebauung verkleinern.")


## Ohne Zonenkarte bleibt die alte Rundum-Bebauung erhalten.
func test_plan_without_zone_map_fills_all_lots() -> void:
	var specs: Array[BuildingSpec] = _plan(SEED_PLAN)
	assert_true(specs.size() > MIN_BUILDINGS, "Ohne Zonenkarte zu wenig Gebäude.")


## Zufallsgeber für die Zonenkarte mit vorgegebenem Seed.
func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


## Test-Karte wie im Spiel: großes Raster mit Rand für andre Zonen.
func _big_cfg() -> CityConfig:
	var cfg := CityConfig.new()
	cfg.grid_count = 17
	cfg.half_extent = 452.0
	return cfg
