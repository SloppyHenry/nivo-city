extends "res://tests/test_case.gd"
## WorldGround: surroundings out to the horizon from the world map.


func test_builds_land_and_water_from_map() -> void:
	var g := WorldGround.new()
	g.build()
	assert_true(int(g.tri_counts.get("Land_field", 0)) > 0, "Felder: %s" % g.tri_counts)
	assert_true(int(g.tri_counts.get("Land_forest", 0)) > 0, "Wälder: %s" % g.tri_counts)
	assert_true(int(g.tri_counts.get("Wasser", 0)) > 100, "Flüsse und Seen: %s" % g.tri_counts)
	assert_true(g.get_node_or_null("Grund") != null, "Grundfläche")
	g.free()


func test_ribbon_has_two_triangles_per_segment() -> void:
	var tris := WorldGround.ribbon_tris([[0, 0], [10, 0], [20, 5]], 4.0, 0.0)
	assert_eq(tris.size(), 12, "2 Segmente x 2 Dreiecke x 3 Ecken")
	assert_almost_eq(tris[0].z, 2.0, 1e-4, "halbe Breite quer zur Richtung")


func test_polygon_tris_square() -> void:
	var tris := WorldGround.polygon_tris([[0, 0], [10, 0], [10, 10], [0, 10]], -0.4)
	assert_eq(tris.size(), 6, "Quadrat = 2 Dreiecke")
	assert_almost_eq(tris[0].y, -0.4, 1e-4, "Höhe der Schicht")


## Cut in steps the old plates stay until the new ones are all there, and these are the same as
## when cut at once.
func test_cuts_in_steps() -> void:
	var land := {"field": WorldGround.ribbon_tris([[-900, 0], [900, 40], [2500, 700]], 600.0, -0.4)}
	var hole := Rect2(-300, -300, 600, 600)
	var mask := {"origin": hole.position, "size": hole.size, "blocks": [hole]}
	var tiles := GroundTiles.merged({}, mask)
	var parents: Array[Node3D] = [Node3D.new(), Node3D.new()]
	var plates: Array[GroundPlates] = []
	for parent: Node3D in parents:
		plates.append(GroundPlates.new(GroundMats.new()))
		plates[-1].start(parent, land, {}, [])
		plates[-1].steps.finish()
		plates[-1].start(parent, land, tiles, [])
	plates[0].steps.finish()
	var old := parents[1].get_node("Grund")
	var frames := 1
	while not plates[1].steps.run(0.0):
		assert_true(is_instance_valid(old), "alte Platten bleiben")
		frames += 1
	assert_true(frames > 4 and not is_instance_valid(old), "in %d Bildern" % frames)
	assert_true(int(plates[0].counts["GrundLoch"]) > 0, "geteilt")
	assert_eq(plates[1].counts, plates[0].counts, "gleiche Dreiecke")
	for n: Node in parents[0].get_children():
		var same := parents[1].get_node(NodePath(n.name)) as MeshInstance3D
		assert_eq(same.mesh.get_faces(), (n as MeshInstance3D).mesh.get_faces(), n.name)
	for parent: Node3D in parents:
		parent.free()
