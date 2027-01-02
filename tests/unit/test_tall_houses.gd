extends "res://tests/test_case.gd"
## Very tall houses in the distance ([TallHouses]).


## Only very tall houses keep the neon of their far stage.
func test_tall_houses_keep_their_neon() -> void:
	for key: String in ["wolkenkratzer/wk_glas", "altstadt/haus_baecker"]:
		var mat := BuildingAssets.far_mesh(key).surface_get_material(0) as ShaderMaterial
		var tall := TallHouses.is_one(key, BuildingAssets.aabb(key).size.y)
		assert_eq(mat.get_shader_parameter(&"keep_neon") == 1.0, tall, key)
		assert_eq(tall, key.begins_with("wolkenkratzer/"), key)
	assert_false(TallHouses.is_one("bruecke/haengebruecke", 90.0))
