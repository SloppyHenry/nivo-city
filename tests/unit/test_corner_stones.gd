extends "res://tests/test_case.gd"
## [CornerStones]: the table fits the models; the stones reach the near mesh, closed and facing out.

const CORNER := [2.0, 3.0, 1, -1, 0.5, 0.33, 0.33, ".01"]
const ROW := {"size": 0, "materials": ["vx_a", "vx_b"], "corners": [CORNER]}


func _stones(row: Dictionary) -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array()
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray()
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array()
	var tints := {"vx_a": NeonPalette.NEON_PINK, "vx_b": NeonPalette.NEON_CYAN}
	CornerStones.append(arrays, row, tints, {"vx_b": Vector2(4, 0)})
	return arrays


func test_table_fits_the_models() -> void:
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CornerStones.TABLE))
	assert_true(table.size() > 50)
	for key: String in table:
		assert_true(BuildingAssets.exists(key), key)
		var hint := "%s changed: run tools/facades/corners.py again" % key
		assert_true(CornerStones.fits(key, table[key]), hint)


func test_stones_sit_at_the_corner_in_their_colours() -> void:
	var a := _stones(ROW)
	var box := AABB(a[Mesh.ARRAY_VERTEX][0], Vector3.ZERO)
	for v: Vector3 in a[Mesh.ARRAY_VERTEX] as PackedVector3Array:
		box = box.expand(v)
	assert_true(box.position.is_equal_approx(Vector3(1.67, 1.015, 2.945)), str(box))
	assert_true(box.end.is_equal_approx(Vector3(2.055, 1.985, 3.33)), str(box))
	var tints: PackedColorArray = a[Mesh.ARRAY_COLOR]
	assert_eq(tints.count(Color(NeonPalette.NEON_PINK, 0.0)), tints.size() / 2)
	assert_eq((a[Mesh.ARRAY_TEX_UV] as PackedVector2Array).count(Vector2(4, 0)), tints.size() / 2)


func test_faces_look_outwards_at_every_corner() -> void:
	for side: Vector2i in [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		var corner := CORNER.duplicate()
		corner[2] = side.x
		corner[3] = side.y
		var a := _stones({"materials": ["vx_a", "vx_b"], "corners": [corner]})
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for i: int in range(0, index.size(), 3):
			var p := v[index[i]]
			var across := (v[index[i + 1]] - p).cross(v[index[i + 2]] - p)
			var normal: Vector3 = a[Mesh.ARRAY_NORMAL][index[i]]
			assert_true(across.dot(normal) < 0.0, "%s triangle %d" % [side, i / 3])


func test_a_real_house_gets_its_stones() -> void:
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CornerStones.TABLE))
	var key: String = table.keys()[0]
	var mesh := BuildingAssets.near_mesh(key)
	var stone: Array = table[key]["corners"][0]
	var hits := 0
	for v: Vector3 in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
		var off := Vector2(v.x - stone[0], v.z - stone[1]) * Vector2(stone[2], stone[3])
		hits += int(
			absf(maxf(off.x, off.y) - CornerStones.PROUD_M.x) < 0.001 and off.length() < 0.4
		)
	assert_true(hits > 0, key)
