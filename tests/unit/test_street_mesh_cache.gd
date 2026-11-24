extends "res://tests/test_case.gd"
## StreetMeshCache: Kodieren und Dekodieren der Straßenflächen.


func _surfaces() -> Dictionary:
	var out := {}
	for n: String in StreetMeshCache.NAMES:
		var s := StreetMesher.Surface.new()
		s.verts = PackedVector3Array([Vector3(1, 2, 3), Vector3(4, 5, 6), Vector3(7, 8, 9)])
		s.uvs = PackedVector2Array([Vector2.ZERO, Vector2.ONE, Vector2(0.5, 1)])
		s.indices = PackedInt32Array([0, 1, 2])
		s.tris = 1
		out[n] = s
	return out


func test_roundtrip_keeps_surfaces() -> void:
	var back := StreetMeshCache._decode(StreetMeshCache._encode(_surfaces()))
	assert_eq(back.size(), StreetMeshCache.NAMES.size())
	var s: StreetMesher.Surface = back["curb"]
	assert_eq(s.verts[1], Vector3(4, 5, 6))
	assert_eq(s.indices.size(), 3)
	assert_eq(s.tris, 1)


func test_broken_data_gives_empty() -> void:
	assert_true(StreetMeshCache._decode({}).is_empty())
	assert_true(StreetMeshCache._decode({"s": [1, 2]}).is_empty())
