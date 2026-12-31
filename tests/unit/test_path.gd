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
	assert_almost_eq(zs.max(), 1.75 + PathMesher.RIM, 1e-4)
	for i: int in surf.verts.size():
		assert_almost_eq(surf.uvs[i].x, surf.verts[i].z, 1e-4, "UV.x = Abstand zur Wegmitte")
	var glow: StreetMesher.Surface = out[StreetGraph.Class.GRAVEL]["glow"]
	assert_eq(glow.tris, 10 * 2 * 2, "10 Takte, beide Seiten, je 2 Dreiecke")


func test_forest_mushrooms_alternate_outside() -> void:
	var out := PathMesher.build(_plan(StreetGraph.Class.FOREST, 20.0))
	var glow: StreetMesher.Surface = out[StreetGraph.Class.FOREST]["glow"]
	assert_eq(glow.tris, 4 * 2, "alle 5 m ein Pilz")
	for v: Vector3 in glow.verts:
		assert_true(absf(v.z) > 1.0, "Pilze stehen neben dem 2-m-Weg")


# --- path_textures -------------------------------------------------


func test_paths_know_their_width_and_a_yard_has_no_rim() -> void:
	var half := StreetGraph.road_half(StreetGraph.Class.FOREST)
	assert_eq(PathTextures.forest().get_shader_parameter(&"half_width"), half)
	half = StreetGraph.road_half(StreetGraph.Class.GRAVEL)
	assert_eq(PathTextures.gravel().get_shader_parameter(&"half_width"), half)
	assert_eq(PathTextures.yard().get_shader_parameter(&"half_width"), 0.0)


# --- street_covers -------------------------------------------------


func _street(length: float) -> StreetGraph:
	var plan := _plan(StreetGraph.Class.GRID, length)
	return StreetGraph.build(plan)


func test_covers_lie_on_the_asphalt_away_from_the_ends() -> void:
	assert_eq(StreetCovers.build(_street(50.0)).tris, 0, "kurze Strasse bleibt frei")
	var surf := StreetCovers.build(_street(300.0))
	assert_true(surf.tris >= 2 * 2 * 10, "Gullys auf beiden Seiten")
	var half := StreetGraph.road_half(StreetGraph.Class.GRID)
	for v: Vector3 in surf.verts:
		assert_true(v.x > 20.0 and v.x < 280.0, "weg von den Kreuzungen")
		assert_true(absf(v.z) < half + 0.25)
		assert_true(v.y > StreetMesher.Y_OFFSET)
		assert_true(v.y < StreetMesher.Y_OFFSET + StreetMarkings.LINE_LIFT)


func test_covers_are_the_same_every_time_and_name_a_layer() -> void:
	var a := StreetCovers.build(_street(400.0))
	assert_eq(a.verts, StreetCovers.build(_street(400.0)).verts)
	for uv: Vector2 in a.uvs:
		assert_true(int(uv.x * 0.5) < StreetCovers.COVERS.get_layers())
