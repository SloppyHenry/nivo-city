extends "res://tests/test_case.gd"
## Verifies that street trees, street furniture, and parked cars stand on the visible street or
## terrain surface (never double-lifted or floating on slopes).


class HillGround:
	extends GroundHeight

	func height_at(x: float, _z: float) -> float:
		return clampf(x * 0.10, 0.0, 20.0)


func test_street_trees_on_hill_are_not_double_lifted() -> void:
	var g := HillGround.new()
	var plan := StreetPlanData.new()
	var poly := StreetPlanData.Poly.new()
	poly.cls = StreetGraph.Class.MAIN
	poly.points = [Vector3(0.0, 0.0, 0.0), Vector3(120.0, 12.0, 0.0)]
	plan.roads.append(poly)
	var graph := StreetGraph.build(plan)
	var trees := StreetTreePlanner.plan(graph, DoorClearance.new(), null, StoredHeights.of(plan))
	assert_true(trees.size() >= 4, "planned %d street trees" % trees.size())
	var lifted := ParkingGround.all_lifted(trees, g, false)
	var want_off := StreetMesher.Y_OFFSET + StreetMesher.SIDEWALK_LIFT
	for p: GlbPlacement in lifted:
		var o := p.transform.origin
		var expected := g.height_at(o.x, o.z) + want_off
		assert_almost_eq(o.y, expected, 0.05, "tree at (%.1f, %.1f)" % [o.x, o.z])


func test_furniture_snaps_to_visible_sloped_sidewalk() -> void:
	var g := HillGround.new()
	var plan := StreetPlanData.new()
	var poly := StreetPlanData.Poly.new()
	poly.cls = StreetGraph.Class.MAIN
	poly.points = [Vector3(0.0, 0.0, 0.0), Vector3(120.0, 12.0, 0.0)]
	plan.roads.append(poly)
	var graph := StreetGraph.build(plan)
	var surfs := RoadSurfaces.build_all(plan, graph, g)
	var rh := RoadHeight.new()
	rh.use_surfaces(surfs, g)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var specs := GraphFurniturePlanner.plan(graph, [] as Array[Vector3], rng)
	assert_true(specs.size() > 0, "furniture planned")
	var count_before := specs.size()
	StreetFurniture.snap_to_ground(specs, rh)
	assert_eq(specs.size(), count_before, "furniture count unchanged")
	for f: StreetFurniturePlanner.FurnitureSpec in specs:
		var vis := rh.height_at(f.position.x, f.position.z, INF)
		var expected := rh.ground_at(f.position.x, f.position.z) if is_nan(vis) else vis
		assert_almost_eq(
			f.position.y,
			expected,
			0.05,
			"%s at (%.1f, %.1f)" % [f.prop, f.position.x, f.position.z]
		)


func test_neontal_trees_furniture_and_parked_cars_stand_on_ground() -> void:
	var before := MapSource.active_dir
	MapSource.active_dir = MapSource.NEONTAL_DIR
	MapSource.reset()
	var basis := PlanBasis.of(CityBuildings.PLAN)
	var surfs := RoadSurfaces.build_all(basis.plan, basis.graph, basis.ground)
	var rh := RoadHeight.new()
	rh.use_surfaces(surfs, basis.ground)
	var trees := StreetTreePlanner.plan(
		basis.graph, DoorClearance.new(), null, StoredHeights.of(basis.plan)
	)
	var lifted := ParkingGround.all_lifted(trees, basis.ground, false)
	for i: int in range(0, lifted.size(), 5):
		var o := lifted[i].transform.origin
		var vis := rh.height_at(o.x, o.z, INF)
		var ground_y := rh.ground_at(o.x, o.z) if is_nan(vis) else vis
		assert_almost_eq(o.y, ground_y, 0.15, "tree %d" % i)
	var rng := RandomNumberGenerator.new()
	rng.seed = CityLife.SEED
	var specs := GraphFurniturePlanner.plan(basis.graph, [] as Array[Vector3], rng)
	StreetFurniture.snap_to_ground(specs, rh)
	for i: int in range(0, specs.size(), 5):
		var f := specs[i]
		var vis := rh.height_at(f.position.x, f.position.z, INF)
		var ground_y := rh.ground_at(f.position.x, f.position.z) if is_nan(vis) else vis
		assert_almost_eq(f.position.y, ground_y, 0.05, "furniture %d" % i)
	# Verify parked car pose on streets.
	for i: int in range(0, basis.plan.roads.size(), 15):
		var r := basis.plan.roads[i]
		if r.cls < 0 or r.points.size() < 2:
			continue
		var p := r.points[r.points.size() / 2]
		var tilt := CarPose.solve(rh, Vector2(p.x, p.z), 0.0, INF)
		var vis := rh.height_at(p.x, p.z, INF)
		var ground_y := rh.ground_at(p.x, p.z) if is_nan(vis) else vis
		assert_almost_eq(tilt.x, ground_y, 0.16, "parked car %d" % i)
	MapSource.active_dir = before
	MapSource.reset()
