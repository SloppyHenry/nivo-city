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
	var g := StreetGraph.new()
	g.nodes = [Vector3.ZERO, Vector3(10, 1, 0)] as Array[Vector3]
	var e := StreetGraph.Edge.new()
	e.a = 0
	e.b = 1
	e.cls = 2
	e.points = [Vector3.ZERO, Vector3(5, 0.5, 1), Vector3(10, 1, 0)] as Array[Vector3]
	g.edges.append(e)
	g.node_classes = [PackedInt32Array([2]), PackedInt32Array([2])] as Array[PackedInt32Array]
	g.cul_nodes = {1: true}
	out["graph"] = g
	var l := LampLayout.new()
	l.add(Vector3(1, 0, 2), Vector3.RIGHT, LampLayout.Kind.DOUBLE)
	l.add(Vector3(3, 0, 4), Vector3.LEFT, LampLayout.Kind.OLD)
	out["lamps"] = l
	return out


func test_roundtrip_keeps_surfaces() -> void:
	var back := StreetMeshCache._decode(StreetMeshCache._encode(_surfaces()))
	assert_eq(back.size(), StreetMeshCache.NAMES.size() + 2)
	var s: StreetMesher.Surface = back["curb"]
	assert_eq(s.verts[1], Vector3(4, 5, 6))
	assert_eq(s.indices.size(), 3)
	assert_eq(s.tris, 1)
	var g: StreetGraph = back["graph"]
	assert_eq(g.edges[0].points[1], Vector3(5, 0.5, 1))
	assert_eq(g.node_classes[1], PackedInt32Array([2]))
	assert_true(g.cul_nodes.has(1))
	var l: LampLayout = back["lamps"]
	assert_eq(l.kinds[1], LampLayout.Kind.OLD)
	assert_eq(l.colors[1], NeonPalette.LAMP_COOL)


func test_broken_data_gives_empty() -> void:
	assert_true(StreetMeshCache._decode({}).is_empty())
	assert_true(StreetMeshCache._decode({"s": [1, 2]}).is_empty())
