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


## In a shown world the ground is cut in steps: the old plates stay until the new ones are all
## there, and these are the same as when cut at once.
func test_cuts_in_steps() -> void:
	var blocks: Array[Rect2] = [Rect2(-300, -300, 600, 600)]
	var mask := {"blocks": blocks}
	var at_once := WorldGround.new()
	at_once.build()
	at_once.cut_for_map(mask)
	var g := WorldGround.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(g)
	var old := g.get_node("Grund")
	g.cut_for_map(mask)
	assert_true(is_instance_valid(old) and g.is_processing(), "alte Platten bleiben")
	var frames := 0
	while g.is_processing() and frames < 1000:
		g._process(0.0)
		frames += 1
	assert_true(frames > 1 and not is_instance_valid(old), "in %d Bildern" % frames)
	assert_eq(g.tri_counts, at_once.tri_counts, "gleiche Dreiecke")
	for n: Node in at_once.get_children():
		assert_true(g.has_node(NodePath(n.name)), n.name)
	g.free()
	at_once.free()
