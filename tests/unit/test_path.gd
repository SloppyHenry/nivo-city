extends "res://tests/test_case.gd"
## Tests rund um path (zusammengelegt aus 2 Dateien).

# --- path_mesher ---------------------------------------------------
# Car-free paths: classes, widths, glowing edges.


func _plan(cls: int, length: float) -> StreetPlanData:
	var plan := StreetPlanData.new()
	var road := StreetPlanData.Poly.new()
	road.cls = cls
	road.points = [Vector3.ZERO, Vector3(length, 0.0, 0.0)]
	plan.roads.append(road)
	return plan


func test_new_classes_have_tables() -> void:
	assert_eq(StreetGraph.ROAD_WIDTH.size(), StreetGraph.Class.size())
	assert_eq(StreetGraph.SIDEWALK_WIDTH.size(), StreetGraph.Class.size())
	assert_eq(StreetGraph.MAX_GRADE.size(), StreetGraph.Class.size())
	assert_eq(StreetPlanData.CLASS_NAMES["GRAVEL"], StreetGraph.Class.GRAVEL)
	assert_eq(StreetPlanData.CLASS_NAMES["FOREST"], StreetGraph.Class.FOREST)


func test_paths_not_in_car_graph() -> void:
	assert_false(StreetGraph.CAR_CLASSES.has(StreetGraph.Class.GRAVEL))
	assert_false(StreetGraph.CAR_CLASSES.has(StreetGraph.Class.FOREST))


func test_gravel_width_and_stones() -> void:
	var out := PathMesher.build(_plan(StreetGraph.Class.GRAVEL, 20.0))
	var surf: StreetMesher.Surface = out[StreetGraph.Class.GRAVEL]["surface"]
	var zs: Array[float] = []
	for v: Vector3 in surf.verts:
		zs.append(absf(v.z))
	assert_almost_eq(zs.max(), 1.75, 1e-4)
	var glow: StreetMesher.Surface = out[StreetGraph.Class.GRAVEL]["glow"]
	assert_eq(glow.tris, 10 * 2 * 2, "10 Takte, beide Seiten, je 2 Dreiecke")


func test_forest_mushrooms_alternate_outside() -> void:
	var out := PathMesher.build(_plan(StreetGraph.Class.FOREST, 20.0))
	var glow: StreetMesher.Surface = out[StreetGraph.Class.FOREST]["glow"]
	assert_eq(glow.tris, 4 * 2, "alle 5 m ein Pilz")
	for v: Vector3 in glow.verts:
		assert_true(absf(v.z) > 1.0, "Pilze stehen neben dem 2-m-Weg")


## A path that climbs away from the street it runs into at an acute angle.
func _uphill() -> StreetPlanData:
	var plan := _plan(StreetGraph.Class.LANE, 60.0)
	var path := StreetPlanData.Poly.new()
	path.cls = StreetGraph.Class.FOREST
	path.points = [Vector3(0.0, 0.0, 0.0), Vector3(30.0, 0.9, 10.0), Vector3(40.0, 0.9, 60.0)]
	plan.roads.append(path)
	return plan


func test_path_stays_below_the_street_it_runs_into() -> void:
	var out := PathMesher.build(_uphill())
	var surf: StreetMesher.Surface = out[StreetGraph.Class.FOREST]["surface"]
	var half := StreetGraph.road_half(StreetGraph.Class.LANE)
	var on := 0
	var top := 0.0
	for v: Vector3 in surf.verts:
		top = maxf(top, v.y)
		if absf(v.z) <= half:
			on += 1
			assert_true(v.y < StreetMesher.Y_OFFSET - 0.01, "above the roadway: %s" % v)
	assert_true(on > 4, "points on the roadway: %d" % on)
	assert_almost_eq(top, 0.9 + PathMesher.LIFT, 1e-4, "beside the street at its own height")


func test_path_over_or_far_from_streets_keeps_its_line() -> void:
	var plan := _uphill()
	var crossings := PathCrossings.create(plan)
	var far: Array[Vector3] = [Vector3(0.0, 0.0, 20.0), Vector3(50.0, 3.0, 20.0)]
	assert_eq(crossings.lowered(far, 1.0), far)
	var bridge: Array[Vector3] = [Vector3(20.0, 5.0, -20.0), Vector3(20.0, 5.0, 20.0)]
	assert_eq(crossings.lowered(bridge, 1.0), bridge)


# --- path_textures -------------------------------------------------
# Gravel and soil patterns: deterministic, glowing grains rare,
# emission only where glowing grains are.


func _rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	return rng


func _glow_count(img: Image) -> int:
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).get_luminance() > 0.01:
				n += 1
	return n


func test_gravel_deterministic() -> void:
	var a := PathTextures.gravel(_rng())
	var b := PathTextures.gravel(_rng())
	assert_eq(a[0].get_data(), b[0].get_data())


func test_glow_is_sparse_and_matches_albedo() -> void:
	for imgs: Array[Image] in [PathTextures.gravel(_rng()), PathTextures.forest(_rng())]:
		var n := _glow_count(imgs[1])
		assert_true(n <= 12, "höchstens wenige Leuchtkörnchen je Kachel: %d" % n)
		for y in PathTextures.SIZE:
			for x in PathTextures.SIZE:
				if imgs[1].get_pixel(x, y).get_luminance() > 0.01:
					assert_eq(imgs[0].get_pixel(x, y), imgs[1].get_pixel(x, y))


func test_forest_has_texture() -> void:
	var img: Image = PathTextures.forest(_rng())[0]
	var colors := {}
	for y in PathTextures.SIZE:
		for x in PathTextures.SIZE:
			colors[img.get_pixel(x, y)] = true
	assert_true(colors.size() >= 4, "Erde, Wurzel, Laub, Sporen")
