extends "res://tests/test_case.gd"
## Tests fuer HorizonPlanner: ferne Skyline und Bergkamm jenseits der Karte.

const SEED_PLAN := 2026
const EPSILON := 0.0001
## Halfte einer Testkarte in Metern.
const HALF := 452.0
## Tuerme und Berge des Plans.
const TOWERS := HorizonPlanner.TOWER_COUNT
const RIDGES := HorizonPlanner.RIDGE_COUNT
## groesser Abstand zum Kartenrand als der Planner garantiert.
const EDGE := HALF + HorizonPlanner.MARGIN + EPSILON


## Horizontplan mit vorgegebenem Seed.
func _plan(seed_value: int) -> HorizonPlanner.Horizon:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return HorizonPlanner.plan(HALF, rng)


## grosste Achse eines Punkts: die Karte ist ein Quadrat, kein Kreis.
func _clearance(place: HorizonPlanner.Place) -> float:
	return maxf(absf(place.position.x), absf(place.position.z))


## Gleicher Seed ergibt denselben Plan: Anzahl, Position und Groesse.
func test_plan_is_deterministic() -> void:
	var a := _plan(SEED_PLAN)
	var b := _plan(SEED_PLAN)
	assert_eq(a.towers.size(), b.towers.size(), "Turmzahl muss gleich sein.")
	assert_eq(a.ridges.size(), b.ridges.size(), "Bergzahl muss gleich sein.")
	assert_eq(a.lights.size(), b.lights.size(), "Lichtzahl muss gleich sein.")
	assert_eq(a.towers[0].position, b.towers[0].position, "Turmposition muss gleich sein.")
	assert_eq(a.towers[0].size, b.towers[0].size, "Turmgroe muss gleich sein.")
	assert_eq(a.ridges[0].position, b.ridges[0].position, "Bergposition muss gleich sein.")


## Die Anzahl der Punkte folgt den Konstanten des Planners.
func test_counts_match_constants() -> void:
	var plan := _plan(SEED_PLAN)
	assert_eq(plan.towers.size(), TOWERS, "Erwartet die Konstant TOWER_COUNT.")
	assert_eq(plan.ridges.size(), RIDGES, "Erwartet die Konstant RIDGE_COUNT.")
	assert_true(plan.lights.size() < TOWERS, "Nicht jeder Turm bekommt ein Licht.")
	assert_true(not plan.lights.is_empty(), "Mindestens ein Licht erwartet.")


## Alle Punkte liegen ausserhalb der Karte: ueber der Stadt steht nichts.
func test_all_points_beyond_the_map() -> void:
	var plan := _plan(SEED_PLAN)
	for place: HorizonPlanner.Place in plan.towers:
		assert_true(_clearance(place) >= EDGE, "Fernturm liegt zu nahe am Kartenrand.")
	for place: HorizonPlanner.Place in plan.ridges:
		assert_true(_clearance(place) >= EDGE, "Berg liegt zu nahe am Kartenrand.")


## Die Groessen bleiben in den Constant-Bändern des Planners.
func test_sizes_within_bands() -> void:
	var plan := _plan(SEED_PLAN)
	for tower: HorizonPlanner.Place in plan.towers:
		assert_true(tower.size.y >= HorizonPlanner.TOWER_HEIGHT.x, "Fernturm zu niedrig.")
		assert_true(tower.size.y <= HorizonPlanner.TOWER_HEIGHT.y, "Fernturm zu hoch.")
		assert_true(tower.size.x >= HorizonPlanner.TOWER_SIZE.x, "Fernturm zu schmal.")
		assert_true(tower.size.x <= HorizonPlanner.TOWER_SIZE.y, "Fernturm zu breit.")
	for ridge: HorizonPlanner.Place in plan.ridges:
		assert_true(ridge.size.y >= HorizonPlanner.RIDGE_HEIGHT.x, "Berg zu niedrig.")
		assert_true(ridge.size.y <= HorizonPlanner.RIDGE_HEIGHT.y, "Berg zu hoch.")


## Die Lichter sitzen in der Hoehe des Turms und dicht daneben.
func test_lights_sit_on_the_towers() -> void:
	var plan := _plan(SEED_PLAN)
	var lowest := HorizonPlanner.TOWER_HEIGHT.x * HorizonPlanner.LIGHT_HEIGHT.x
	var highest := HorizonPlanner.TOWER_HEIGHT.y * HorizonPlanner.LIGHT_HEIGHT.y
	for light: HorizonPlanner.Place in plan.lights:
		assert_true(light.position.y >= lowest - EPSILON, "Licht zu niedrig.")
		assert_true(light.position.y <= highest + EPSILON, "Licht zu hoch.")
		assert_true(_near_tower(plan.towers, light), "Licht sitzt nicht auf einem Turm.")


## true, wenn ein Licht hoch nahe bei einem Fernturm liegt.
func _near_tower(towers: Array[HorizonPlanner.Place], light: HorizonPlanner.Place) -> bool:
	for tower: HorizonPlanner.Place in towers:
		var drift := light.position - tower.position
		drift.y = 0.0
		if drift.length() <= 2.5:
			return true
	return false
