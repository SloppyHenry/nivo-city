extends "res://tests/test_case.gd"
## Tests fuer ParkPlanner: Teich, Weg, Baeume, Baen und Laternen im Fach.

const SEED_PLAN := 1337
const SEED_A := 3
const SEED_B := 9
const EPSILON := 0.0001
## Ein Blockfach der Teststadt: 40 x 40 mm um die Mitte.
const CELL := Rect2(Vector2(-20.0, -20.0), Vector2(40.0, 40.0))
## Randabstand des Weges im Fach.
const PATH_MARGIN := 3.0


## Park-Bau eines Blockfachrects mit vorgegebenem Seed.
func _specs(seed_value: int) -> Array[ParkPlanner.Spec]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return ParkPlanner.plan(CELL, rng)


## Gleicher Seed ergibt denselben Plan.
func test_plan_is_deterministic() -> void:
	var a := _specs(SEED_PLAN)
	var b := _specs(SEED_PLAN)
	assert_eq(a.size(), b.size(), "Anzahl der Bauteile muss gleich sein.")
	assert_true(not a.is_empty(), "Mindestens ein Bauteil erwartet.")
	assert_almost_eq(
		a[0].rect.position.x, b[0].rect.position.x, EPSILON, "Teichlage muss gleich sein."
	)


## Teich und Weg erscheinen zuerst, dann Baeume, Baen und Laternen.
func test_pond_and_path_lead() -> void:
	var specs := _specs(SEED_PLAN)
	assert_eq(specs[0].kind, ParkPlanner.Kind.POND, "Teich zuerst.")
	assert_eq(specs[1].kind, ParkPlanner.Kind.PATH, "Weg danach.")


## Laterne und Bodenfleck: der Teich bleibt 7,4 m innerhalb der Fachkante,
## Laterne und Bodenfleck: der Teich bleibt 7,4 m innerhalb der Fachkante,
## damit der 3-m-Bodenfleck der Laterne (4,35 m inside) nie auf dem Wasser liegt.
const LAMP_CLEAR := 7.4


## Uber 20 Seeds bleibt der Teich mindestens LAMP_CLEAR von jeder Fachkante.
func test_pond_clears_lamp_patch() -> void:
	for seed: int in 20:
		var pond := _specs(seed)[0].rect
		var clear := Vector2(pond.position.x - CELL.position.x, pond.position.y - CELL.position.y)
		var edge := Vector2(CELL.end.x - pond.end.x, CELL.end.y - pond.end.y)
		var dist := minf(minf(clear.x, clear.y), minf(edge.x, edge.y))
		assert_true(dist >= LAMP_CLEAR - EPSILON, "Teich zu nah an der Fachkante.")


## Teich und Weg bleiben im Fach und der Weg quert die volle Achse.
func test_pond_and_path_inside_cell() -> void:
	var specs := _specs(SEED_PLAN)
	var pond := specs[0].rect
	var path := specs[1].rect
	assert_true(
		pond.position.x >= CELL.position.x and pond.end.x <= CELL.end.x, "Teich ostlich westlich."
	)
	assert_true(path.position.x >= CELL.position.x + PATH_MARGIN - EPSILON, "Weg zu weit westlich.")
	assert_true(path.end.x <= CELL.end.x - PATH_MARGIN + EPSILON, "Weg zu weit ostlich.")


## Kein Baum steht auf Teich oder Weg.
func test_trees_outside_pond_and_path() -> void:
	var specs := _specs(SEED_PLAN)
	var pond := specs[0].rect
	var path := specs[1].rect
	for spec: ParkPlanner.Spec in specs:
		if spec.kind != ParkPlanner.Kind.TREE:
			continue
		assert_true(not pond.has_point(spec.center), "Baum im Teich.")
		assert_true(not path.grow(1.0).has_point(spec.center), "Baum auf dem Weg.")


## Baen und Laternen liegen im Fach und nicht auf dem Weg.
func test_side_parts_beside_path() -> void:
	var specs := _specs(SEED_PLAN)
	var path := specs[1].rect
	for spec: ParkPlanner.Spec in specs:
		if spec.kind != ParkPlanner.Kind.BENCH and spec.kind != ParkPlanner.Kind.LAMP:
			continue
		assert_true(CELL.has_point(spec.center), "Seitenstiick außerhalb des Fachs.")
		assert_true(not path.has_point(spec.center), "Seitenstiick auf dem Weg.")


## Der Weg wechselt die Achse je Seed, und beide Achsen treten auf.
func test_path_axis_varies_with_seed() -> void:
	var axes := {}
	for seed_value: int in [SEED_A, SEED_B, SEED_PLAN, 7, 11, 23]:
		var path := _specs(seed_value)[1]
		axes[path.axis] = true
	assert_true(axes.size() >= 2, "Beide Wegachsen müssen vorkommen.")


## Der Seed verschiebt den Teich.
func test_seed_moves_pond() -> void:
	var a := _specs(SEED_A)[0].rect
	var b := _specs(SEED_B)[0].rect
	assert_true(
		absf(a.get_center().x - b.get_center().x) > EPSILON, "Seed muss den Teich verschieben."
	)
