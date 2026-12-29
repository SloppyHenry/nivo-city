extends "res://tests/test_case.gd"
## Coarser stages of meshes built at load time ([MeshLods]) and the near parts of plant tiles.

const TREE := "baeume/turmbaum_gruen"


func test_trees_have_coarser_stages() -> void:
	var near := BuildingAssets.near_mesh(TREE)
	var arrays := RenderingServer.mesh_get_surface(near.get_rid(), near.get_surface_count() - 1)
	assert_false((arrays.get("lods", []) as Array).is_empty(), "Baum ohne gröbere Stufen")


func test_stages_keep_shape_material_and_detail() -> void:
	var ball := SphereMesh.new()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ball.get_mesh_arrays())
	var mat := StandardMaterial3D.new()
	mesh.surface_set_material(0, mat)
	var out := MeshLods.auto(mesh)
	assert_true(out != mesh)
	assert_eq(MeshLods.triangles(out, 0), MeshLods.triangles(mesh, 0))
	assert_eq(out.surface_get_material(0), mat)
	assert_true(out.get_aabb().is_equal_approx(mesh.get_aabb()))


func test_small_meshes_stay() -> void:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, BoxMesh.new().get_mesh_arrays())
	assert_eq(MeshLods.auto(mesh), mesh)


func test_far_stage_prefers_the_mid_stage_over_the_near_mesh() -> void:
	var key := "kulturmeile/jazzclub"
	var far := BuildingAssets.far_mesh(key) as ArrayMesh
	assert_true(
		MeshLods.triangles(far, 0) < MeshLods.triangles(BuildingAssets.near_mesh(key), 0) / 4
	)


func test_plant_parts_follow_the_far_stage() -> void:
	var city := Node3D.new()
	var lod := LodSwitch.new()
	var xfs: Array[Transform3D] = []
	for x: float in [5.0, 60.0, 200.0]:
		xfs.append(Transform3D(Basis.IDENTITY, Vector3(x, 0.0, 5.0)))
	BuildingBatch.add(city, lod, TREE + "@0,0", xfs, false)
	var far := city.get_node("baeume_turmbaum_gruen_0_0" + BuildingBatch.FERN)
	var near := city.get_node("baeume_turmbaum_gruen_0_0")
	assert_eq(near.get_child_count(), 2, "Bäume nicht nach Teilen getrennt")
	var reach := LodSwitch.radius_of(xfs, LodSwitch.center_of(xfs))
	var stage := far as MultiMeshInstance3D
	var gone := stage.visibility_range_begin - stage.visibility_range_begin_margin
	assert_true(
		gone > reach + BuildingBatch.PLANT_NEAR - 0.1, "Baum am Rand der Kachel zu früh grob"
	)
	var plants := 0
	for part: Node in near.get_children():
		var mmi := part as MultiMeshInstance3D
		plants += mmi.multimesh.instance_count
		assert_eq(mmi.get_node(mmi.visibility_parent), far)
	assert_eq(plants, xfs.size())
	city.free()
	lod.free()


func test_street_models_switch_inside_one_mesh() -> void:
	var root := (load("res://assets/models/strasse/hydrant.glb") as PackedScene).instantiate()
	var near := GlbFlattener.flatten(root, PackedStringArray([MeshLods.FERN]), true)
	var out := MeshLods.with_fern(root, near)
	assert_eq(out.get_surface_count(), near.get_surface_count())
	var staged := 0
	for s: int in out.get_surface_count():
		assert_eq(MeshLods.triangles(out, s), MeshLods.triangles(near, s))
		assert_eq(out.surface_get_material(s), near.surface_get_material(s))
		staged += (
			(RenderingServer.mesh_get_surface(out.get_rid(), s).get("lods", []) as Array).size()
		)
	assert_eq(staged, 1, "nur die unbeleuchtete Fläche bekommt die grobe Stufe")
	root.free()


## The generated far stages come without an index list: they must get shared corners and coarser
## stages all the same, with every triangle in its place.
func test_far_stage_without_index_gets_stages() -> void:
	var raw := load(FarMatch.generated("altstadt/haus_hoch")) as ArrayMesh
	var out := MeshLods.auto(raw)
	var before := RenderingServer.mesh_get_surface(raw.get_rid(), 0)
	var after := RenderingServer.mesh_get_surface(out.get_rid(), 0)
	assert_true(int(before.get("index_count", 0)) == 0, "the file has no index list")
	assert_true(int(after["vertex_count"]) < int(before["vertex_count"]) * 0.8, "shared corners")
	assert_true((after.get("lods", []) as Array).size() > 0, "coarser stages")
	var a := raw.surface_get_arrays(0)
	var b := out.surface_get_arrays(0)
	var index: PackedInt32Array = b[Mesh.ARRAY_INDEX]
	var want: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	assert_true(index.size() == want.size(), "all triangles at full detail")
	var far_off := 0
	for i: int in want.size():
		if want[i].distance_to((b[Mesh.ARRAY_VERTEX] as PackedVector3Array)[index[i]]) > 0.001:
			far_off += 1
	assert_true(far_off == 0, "corners in place: %d moved" % far_off)


## Voxel houses need stages between all their steps and a bare box, or a street a kilometre away
## costs as much as the one in front of the camera.
func test_far_houses_thin_out_with_the_distance() -> void:
	for key: String in ["altstadt/haus_hoch", "stadtbauten/gruenderzeit"]:
		var data := RenderingServer.mesh_get_surface(BuildingAssets.far_mesh(key).get_rid(), 0)
		var wide := 2 if int(data["vertex_count"]) <= 65536 else 4
		var least := int(data["index_count"])
		for stage: Dictionary in data.get("lods", []):
			if float(stage["edge_length"]) <= 3.01:
				least = mini(least, (stage["index_data"] as PackedByteArray).size() / wide)
		assert_true(least < int(data["index_count"]) / 5, "%s: %d" % [key, least])
