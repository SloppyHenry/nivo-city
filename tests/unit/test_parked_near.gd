extends "res://tests/test_case.gd"
## Near meshes of the parked cars ([ParkedNear], [ParkedCarBake]).


func test_merged_cars_match_the_surface_tool() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var parts: Array = []
	for i: int in 4:
		var arrays := ParkedCarBake.variant(ParkedCarBake.types()[i], i, true)
		var at := Transform3D(Basis(Vector3.UP, i * 1.1), Vector3(i * 6.0, 0.2 * i, -2.0 * i))
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		tool.append_from(mesh, 0, at)
		parts.append([arrays, at])
	var want := _corners(tool.commit_to_arrays())
	var got := _corners(ParkedCarBake.merge_arrays(parts))
	assert_eq(got[0].size(), want[0].size())
	for slot: int in range(1, 4):
		assert_eq(got[slot].size(), want[slot].size())
	var off := 0
	for i: int in mini(got[0].size(), want[0].size()):
		var same: bool = got[0][i].distance_to(want[0][i]) < 0.002
		same = same and got[1][i].distance_to(want[1][i]) < 0.02
		same = same and got[2][i].is_equal_approx(want[2][i])
		same = same and got[3][i].distance_to(want[3][i]) < 0.001
		off += int(not same)
	assert_eq(off, 0, "corners that differ")
	# Tangents are left out on purpose: the plain car shader has no normal map.
	for slot: int in [Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_CUSTOM0]:
		assert_true(tool.commit_to_arrays()[slot] == null, "slot %d would be lost" % slot)


## Position, normal, colour and UV per triangle corner.
func _corners(arrays: Array) -> Array:
	var out: Array = []
	for slot: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV]:
		var list: Array = []
		var index: Variant = arrays[Mesh.ARRAY_INDEX]
		var n: int = arrays[slot].size() if index == null else index.size()
		for i: int in n:
			list.append(arrays[slot][i if index == null else index[i]])
		out.append(list)
	return out


func test_near_cars_only_around_the_camera() -> void:
	var cars := ParkedCars.new()
	cars.build([{"x": 10.0, "z": 10.0, "yaw": 0.0, "art": 0}])
	cars._build_cell(Vector2i.ZERO, cars._todo[Vector2i.ZERO])
	var far := cars.get_node("Fern_0_0") as MeshInstance3D
	cars._near.update(Vector3(500, 0, 0))
	assert_false(cars.has_node("Nah_0_0"))
	assert_eq(far.visibility_range_begin, 0.0)
	cars._near.update(Vector3(60, 0, 10))
	for _i: int in 200:
		if cars.has_node("Nah_0_0"):
			break
		await Engine.get_main_loop().process_frame
		cars._near.update(Vector3(60, 0, 10))
	assert_true(cars.has_node("Nah_0_0"), "merged when the camera comes close")
	assert_eq(far.visibility_range_begin, ParkedCars.NEAR_END)
	cars._near.update(Vector3(500, 0, 0))
	assert_false(cars.has_node("Nah_0_0"))
	assert_eq(far.visibility_range_begin, 0.0)
	cars.free()
