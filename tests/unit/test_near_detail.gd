extends "res://tests/test_case.gd"
## Houses keep their full model long enough ([NearDetail]).


func test_houses_stay_detailed_close_by() -> void:
	var house := NearDetail.least(Vector3(12.0, 14.0, 10.0), 540.0)
	assert_eq(house, NearDetail.HOUSE)
	assert_eq(NearDetail.least(Vector3.ONE, 540.0), NearDetail.SMALL)
	assert_true(NearDetail.least(Vector3(12.0, 14.0, 10.0), 360.0) < house, "coarse picture")
	assert_true(NearDetail.least(Vector3(12.0, 14.0, 10.0), 1080.0) > house, "fine picture")


func test_a_model_may_ask_for_more() -> void:
	assert_eq(NearDetail.until("altstadt/haus_baecker", 400.0), 400.0)
	assert_true(NearDetail.until("altstadt/haus_baecker", 35.0) >= 60.0, "not at 35 m any more")


## A mid stage without the tiles of its walls shows as a plain grey wall.
func test_mid_stages_keep_their_tiles() -> void:
	for key: String in ["altstadt/haus_baecker", "altstadt/haus_buch"]:
		assert_true(BuildingAssets.exists(key) and FacadeTiles.has(key), key + " has tiles")
		var mid := BuildingAssets.mid_mesh(key)
		assert_true(mid != null, key + " has a mid stage")
		if mid == null:
			continue
		var tiled := false
		for s: int in mid.get_surface_count():
			var uvs: Variant = mid.surface_get_arrays(s)[Mesh.ARRAY_TEX_UV]
			if uvs is PackedVector2Array:
				for uv: Vector2 in uvs as PackedVector2Array:
					tiled = tiled or uv.x + uv.y > 0.5
		assert_true(tiled, key)
