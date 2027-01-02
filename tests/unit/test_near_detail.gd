extends "res://tests/test_case.gd"
## Houses keep their full model long enough ([NearDetail]).


func test_houses_stay_detailed_close_by() -> void:
	var house := NearDetail.least(Vector3(12.0, 14.0, 10.0), NearDetail.LINES)
	assert_eq(house, NearDetail.HOUSE)
	assert_eq(NearDetail.least(Vector3.ONE, NearDetail.LINES), NearDetail.SMALL)
	assert_true(NearDetail.least(Vector3(12.0, 14.0, 10.0), 360.0) < house, "coarse picture")
	assert_true(NearDetail.least(Vector3(12.0, 14.0, 10.0), 1080.0) > house, "fine picture")


## Two houses 100 m apart: the full models show while one of them is close, and always exactly one
## of the two halves shows.
func test_a_stack_counts_from_its_closest_house() -> void:
	var lod := LodSwitch.new()
	var near := Node3D.new()
	var mid := Node3D.new()
	var at := PackedVector3Array([Vector3(-50.0, 0.0, 0.0), Vector3(50.0, 0.0, 0.0)])
	for half: Node3D in [near, mid]:
		half.set_meta(NearDetail.META_AT, at)
		half.set_meta(NearDetail.META_UNTIL, 60.0)
	lod.add_band(mid, Vector3.ZERO, 85.0, 400.0)
	lod.add(near, Vector3.ZERO, 85.0, false)
	for step: int in 60:
		var x := 50.0 + 4.0 * absf(30.0 - step)
		lod.update(Vector3(x, 0.0, 0.0))
		assert_true(near.visible != mid.visible, "one half at %.0f m" % x)
		if x < 50.0 + 60.0 - LodSwitch.HYSTERESIS:
			assert_true(near.visible, "close house at %.0f m" % x)
		elif x > 50.0 + 60.0 + LodSwitch.HYSTERESIS:
			assert_true(mid.visible, "no house close at %.0f m" % x)
	lod.update(Vector3(0.0, 0.0, 105.0))
	assert_true(mid.visible, "in the middle, both houses far")
	for node: Node in [lod, near, mid]:
		node.free()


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
