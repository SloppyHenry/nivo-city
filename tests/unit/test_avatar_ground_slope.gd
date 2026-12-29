extends "res://tests/test_case.gd"
## Verifies that avatar walking height (AvatarSwim.ground_at) matches visible road, sidewalk,
## footpath, stairs, and slope surfaces within a few centimetres, including after leaving a house.

const TOL_M := 0.04


class SlopeGround:
	extends GroundHeight

	func height_at(x: float, _z: float) -> float:
		return clampf(x * 0.12, 0.0, 24.0)


func test_sloped_sidewalk_footpath_and_house_exit_match_visible_surface() -> void:
	var g := SlopeGround.new()
	var plan := StreetPlanData.new()
	var road_poly := StreetPlanData.Poly.new()
	road_poly.cls = StreetGraph.Class.GRID
	road_poly.points = [Vector3(0.0, 0.0, 0.0), Vector3(100.0, 12.0, 0.0)]
	plan.roads.append(road_poly)
	var path_poly := StreetPlanData.Poly.new()
	path_poly.cls = StreetGraph.Class.FOOTPATH
	path_poly.points = [Vector3(0.0, 0.0, 30.0), Vector3(100.0, 12.0, 30.0)]
	plan.roads.append(path_poly)
	var surfs := RoadSurfaces.build_plan(plan, g)
	var rh := RoadHeight.new()
	rh.use_surfaces(surfs, g)
	# Sample road, sidewalk, and illuminated footpath along the 12% slope.
	var half := StreetGraph.road_half(StreetGraph.Class.GRID) + StreetRules.CURB_WIDTH + 1.0
	for x: float in [20.0, 50.0, 80.0]:
		var vis_road := rh.height_at(x, 0.0, INF)
		var vis_sw := rh.height_at(x, half, INF)
		var vis_path := rh.height_at(x, 30.0, INF)
		assert_false(is_nan(vis_road), "road surface present at x=%.0f" % x)
		assert_false(is_nan(vis_sw), "sidewalk surface present at x=%.0f" % x)
		assert_false(is_nan(vis_path), "footpath surface present at x=%.0f" % x)
		# Even when exiting a house 1.6 m below the uphill sidewalk (or spawning with near=0),
		# AvatarSwim.ground_at must land on the visible surface.
		for near: float in [0.0, vis_sw - 1.6, vis_sw]:
			assert_almost_eq(
				AvatarSwim.ground_at(x, half, near, rh),
				vis_sw,
				TOL_M,
				"sidewalk at x=%.0f near=%.1f" % [x, near]
			)
		assert_almost_eq(
			AvatarSwim.ground_at(x, 30.0, 0.0, rh), vis_path, TOL_M, "footpath at x=%.0f" % x
		)


func test_walking_under_bridge_does_not_snap_up() -> void:
	var surfs := {}
	var deck := StreetMesher.Surface.new()
	deck.add_tri(Vector3(-10.0, 6.0, -10.0), Vector3(10.0, 6.0, -10.0), Vector3(10.0, 6.0, 10.0))
	deck.add_tri(Vector3(-10.0, 6.0, -10.0), Vector3(10.0, 6.0, 10.0), Vector3(-10.0, 6.0, 10.0))
	surfs["Asphalt"] = deck
	var rh := RoadHeight.new()
	rh.use_surfaces(surfs, GroundHeight.new())
	assert_almost_eq(AvatarSwim.ground_at(0.0, 0.0, 0.0, rh), 0.0, TOL_M, "stays under bridge")
	assert_almost_eq(AvatarSwim.ground_at(0.0, 0.0, 6.0, rh), 6.0, TOL_M, "stands on bridge")


func test_neontal_streets_sidewalks_and_entrances_match_visible_surface() -> void:
	var before := MapSource.active_dir
	MapSource.active_dir = MapSource.NEONTAL_DIR
	MapSource.reset()
	var basis := PlanBasis.of(CityBuildings.PLAN)
	var surfs := RoadSurfaces.build_all(basis.plan, basis.graph, basis.ground)
	var rh := RoadHeight.new()
	rh.use_surfaces(surfs, basis.ground)
	var checked := 0
	for i: int in range(0, basis.plan.roads.size(), 8):
		var r := basis.plan.roads[i]
		if r.points.size() < 2:
			continue
		var p := r.points[r.points.size() / 2]
		var vis := rh.height_at(p.x, p.z, INF)
		if is_nan(vis):
			continue
		var walked := AvatarSwim.ground_at(p.x, p.z, vis - 1.5, rh)
		assert_almost_eq(walked, vis, TOL_M, "road %d at (%.1f, %.1f)" % [i, p.x, p.z])
		checked += 1
	MapSource.active_dir = before
	MapSource.reset()
	assert_true(checked >= 20, "checked %d streets/paths on Neontal" % checked)
