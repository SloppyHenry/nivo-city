extends "res://tests/test_case.gd"
## Ebenen (E3 S2.9): Straßen, die sich in xz kreuzen, aber übereinander liegen
## (Brücke), bilden keinen Knoten und schneiden einander nicht aus.


func _cross(bridge_y: float) -> StreetGraph:
	var low := {
		"cls": StreetGraph.Class.HIGHWAY, "points": [Vector3(-100, 0, 0), Vector3(100, 0, 0)]
	}
	var high := {
		"cls": StreetGraph.Class.COLLECTOR,
		"points": [Vector3(0, bridge_y, -100), Vector3(0, bridge_y, 100)]
	}
	return StreetGraph.build_from_polys([low, high])


func test_same_level_makes_junction() -> void:
	var g := _cross(0.0)
	assert_eq(g.edges.size(), 4, "Kreuzung teilt beide Straßen")


func test_bridge_makes_no_junction() -> void:
	var g := _cross(8.0)
	assert_eq(g.edges.size(), 2, "Brücke: keine Teilung")
	assert_eq(g.nodes.size(), 4, "nur die Enden")


func test_bridge_does_not_cut_road_below() -> void:
	var g := _cross(8.0)
	var meshes := StreetMesher.build(g, StreetPlanData.new())
	var below := 0.0
	var above := 0.0
	for t: int in range(0, meshes.asphalt.indices.size(), 3):
		var a := meshes.asphalt.verts[meshes.asphalt.indices[t]]
		var b := meshes.asphalt.verts[meshes.asphalt.indices[t + 1]]
		var c := meshes.asphalt.verts[meshes.asphalt.indices[t + 2]]
		var area := absf((b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)) * 0.5
		if a.y < 4.0:
			below += area
		else:
			above += area
	assert_almost_eq(below, 200.0 * 24.0, 1.0, "Autobahn unter der Brücke vollständig")
	assert_almost_eq(above, 200.0 * 9.0, 1.0, "Brücke vollständig")


func test_bridge_gets_walls_and_pillars() -> void:
	var g := _cross(8.0)
	var b := BridgeMesher.build(g, GroundHeight.new())
	var deck: StreetMesher.Surface = b["deck"]
	var glow: StreetMesher.Surface = b["glow"]
	assert_true(deck.tris > 0, "Brückenwände")
	assert_true(glow.tris > 0, "Neonleiste")
	var low := 1e9
	for v: Vector3 in deck.verts:
		low = minf(low, v.y)
	assert_almost_eq(low, 0.0, 1e-4, "Pfeiler stehen auf dem Boden")


func test_ground_road_has_no_bridge() -> void:
	var b := BridgeMesher.build(_cross(0.0), GroundHeight.new())
	assert_eq((b["deck"] as StreetMesher.Surface).tris, 0)
