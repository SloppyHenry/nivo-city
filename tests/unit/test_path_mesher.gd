extends "res://tests/test_case.gd"
## Wege ohne Autos (E3 S2.6): Klassen, Breiten, Leuchtränder.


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
