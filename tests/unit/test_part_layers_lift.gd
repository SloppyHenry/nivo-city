extends "res://tests/test_case.gd"
## Schichtabstand der Avatar-Teile: feste Stufen, gemeinsame Ecken bleiben zusammen.


func _cube() -> ArrayMesh:
	var box := BoxMesh.new()
	var arrays := box.surface_get_arrays(0)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func test_ranks_follow_layer_order() -> void:
	var parts := {"hose": "jeans"}
	var accs: Array = ["acc_a", "acc_b"]
	var order: Array = ["kopf", "schuhe", "hose", "oberteil", "jacke", "kopfteil_1"]
	order.append_array(["kopfteil_0", "acc_a", "acc_b"])
	for i: int in order.size() - 1:
		var low := PartLayers.rank(parts, order[i], accs)
		var high := PartLayers.rank(parts, order[i + 1], accs)
		assert_true(low < high, "%s unter %s" % [order[i], order[i + 1]])


func test_dress_over_top() -> void:
	var parts := {"hose": "kleid"}
	assert_true(PartLayers.rank(parts, "hose") > PartLayers.rank(parts, "oberteil"))


func test_lift_keeps_shared_corners_together() -> void:
	var cube := _cube()
	var up := PartLayers.lifted(cube, 0.01)
	var before: PackedVector3Array = cube.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var after: PackedVector3Array = up.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var moved := {}
	for i: int in before.size():
		assert_almost_eq(after[i].distance_to(before[i]), 0.01, 1e-4, "Ecke um 1 cm verschoben")
		var k := Vector3i((before[i] * 1000.0).round())
		if moved.has(k):
			assert_true((moved[k] as Vector3).is_equal_approx(after[i]), "keine Spalte")
		moved[k] = after[i]
		assert_true(after[i].length() > before[i].length(), "nach außen")
