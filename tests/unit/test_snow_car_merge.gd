extends "res://tests/test_case.gd"
## Snow of parked cars in one mesh ([method SnowCarCap.merged]): the same as [SurfaceTool] made
## from the meshes, without reading them back from the graphics card.


func test_merged_caps_match_the_surface_tool() -> void:
	var body := VehicleModels.model(&"car_jdm_coupe").body_near
	var surfaces: Array = []
	for s: int in body.get_surface_count():
		surfaces.append(body.surface_get_arrays(s))
	var arrays := SnowCaps.build_arrays(surfaces, SnowCaps.VEHICLE)
	assert_false(arrays.is_empty(), "the car carries snow")
	var cap := ArrayMesh.new()
	cap.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pieces: Array = []
	for i: int in 5:
		var at := Transform3D(Basis(Vector3.UP, i * 1.3), Vector3(i * 7.0, 0.5 * i, -3.0 * i))
		tool.append_from(cap, 0, at)
		pieces.append([arrays, at])
	var want := tool.commit_to_arrays()
	var got := SnowCarCap.merged(pieces)
	var index: Variant = want[Mesh.ARRAY_INDEX]
	var verts: PackedVector3Array = want[Mesh.ARRAY_VERTEX]
	var mine: PackedVector3Array = got[Mesh.ARRAY_VERTEX]
	assert_eq(mine.size(), arrays[Mesh.ARRAY_VERTEX].size() * 5)
	var off := 0
	for i: int in mine.size():
		var k: int = i if index == null else (index as PackedInt32Array)[i]
		var same := verts[k].distance_to(mine[i]) < 0.002
		for slot: int in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
			same = same and (want[slot][k] - got[slot][i]).length() < 0.01
		off += int(not same)
	assert_eq(off, 0, "corners that differ")


func test_snow_settles_and_blows_off_at_high_frame_rates() -> void:
	var cap := SnowCarCap.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(cap)
	for i: int in 120 * 12:
		cap._process(1.0 / 120.0)
	assert_true(is_equal_approx(snappedf(cap.keep, 0.01), 0.22), "standing car collects snow")
	var before := cap.keep
	for i: int in 120:
		# As if the car had come 0.1 m since the last frame (12 m/s).
		cap._last = cap.global_position + Vector3(0.1, 0.0, 0.0)
		cap._process(1.0 / 120.0)
	assert_true(cap.keep < before - 0.05, "driving blows it off")
	cap.free()
