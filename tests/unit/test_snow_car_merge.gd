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
