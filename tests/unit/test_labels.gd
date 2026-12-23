extends "res://tests/test_case.gd"
## Labels of bottles and cans: every model uses the one shared material and the atlas has mipmaps.

const LABELS := "res://assets/materials/labels.tres"
const FURNITURE := "res://assets/models/innen/wohnungsmoebel/%s.glb"


func test_the_furniture_shares_one_label_material() -> void:
	var shared := load(LABELS) as StandardMaterial3D
	for teil: String in ["kuehlschrank", "kueche_luxus_insel", "pizzakarton_bier_schrott"]:
		var node := (load(FURNITURE % teil) as PackedScene).instantiate()
		var found := 0
		for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			for s: int in mi.mesh.get_surface_count():
				var mat := mi.mesh.surface_get_material(s)
				if mat.resource_name == shared.resource_name:
					assert_true(mat == shared, "%s: own copy of the material" % teil)
					found += 1
		assert_true(found > 0, "%s has labels" % teil)
		node.free()


func test_the_atlas_does_not_flicker_at_a_distance() -> void:
	var atlas := (load(LABELS) as StandardMaterial3D).albedo_texture
	assert_true(atlas.get_image().has_mipmaps(), "atlas has mipmaps")
