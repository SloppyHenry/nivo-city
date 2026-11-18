extends "res://tests/test_case.gd"
## Tests für StreetBuilder (S2.4): Meshes je Material, Draw Calls klein.


func test_builds_few_mesh_instances() -> void:
	var builder := StreetBuilder.new()
	builder.build()
	var meshes := 0
	for child: Node in builder.get_children():
		if child is MeshInstance3D:
			meshes += 1
			assert_true(
				(child as MeshInstance3D).mesh.get_surface_count() == 1, "eine Fläche je Mesh"
			)
	printerr("S2.4 tri_counts: ", builder.tri_counts, " MeshInstances: ", meshes)
	assert_true(meshes >= 6 and meshes < 150, "Draw Calls < 150: %d" % meshes)
	assert_true(builder.tri_counts["Asphalt"] > 500, "Asphalt vorhanden")
	assert_true(builder.tri_counts["Pflaster"] > 100, "Pflaster vorhanden")
	builder.free()
