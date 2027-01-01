extends "res://tests/test_case.gd"
## The terrain ends on the shore line of the city water ([TerrainCityWater]).


func test_last_dry_points_stand_on_the_shore_line() -> void:
	WaterQuery.reset()
	var f := HeightField.create(Rect2(-512, -512, 1024, 1024))
	f.heights[0] = 0.5
	var t := f.cell_of(0, 0) / HeightField.TILE
	var edge_x := f.tile_rect(t).end.x
	# A slanted shore that crosses the shared edge of two tiles.
	var lake := [[-900, -73], [900, 107], [900, 900], [-900, 900]]
	WaterQuery.use_city({"lakes": [{"polygon": lake}]}, 4.0)
	var raw: PackedVector3Array = TerrainTileMesher.build(f, t, 1, f)[0]
	var a: PackedVector3Array = TerrainCityWater.apply(f, TerrainTileMesher.build(f, t, 1, f))[0]
	var next := TerrainTileMesher.build(f, t + Vector2i(1, 0), 1, f)
	var b: PackedVector3Array = TerrainCityWater.apply(f, next)[0]
	var from := Vector2(-900, -73)
	var across := Vector2(900, 107).direction_to(from).orthogonal()
	var moved := 0
	for i: int in a.size():
		var p := Vector2(a[i].x, a[i].z)
		if p.distance_to(Vector2(raw[i].x, raw[i].z)) < 0.01:
			continue
		moved += 1
		assert_almost_eq((p - from).dot(across), 0.0, 0.1, "on the shore: %s" % p)
	assert_true(moved > 10, "%d points moved" % moved)
	var side := roundi(sqrt(float(a.size())))
	for k: int in side:
		var gap := a[k * side + side - 1].distance_to(b[k * side])
		assert_almost_eq(gap, 0.0, 0.001, "no gap between the tiles at x=%.0f" % edge_x)
	WaterQuery.reset()
