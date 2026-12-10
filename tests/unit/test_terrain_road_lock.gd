extends "res://tests/test_case.gd"
## Terrain brush leaves the ground under streets alone (like Cities: Skylines).


func _setup() -> Array:
	var f := HeightField.create(Rect2(0, 0, 200, 200))
	var plan := StreetPlanData.new()
	var r := StreetPlanData.Poly.new()
	r.cls = 0
	r.points = [Vector3(0, 0, 100), Vector3(200, 0, 100)]
	plan.roads.append(r)
	var b := TerrainBrush.new()
	b.field = f
	b.radius = 60.0
	b.locked = TerrainBrush.road_mask(f, plan)
	return [f, b]


func test_raise_skips_street_cells() -> void:
	var s := _setup()
	var f: HeightField = s[0]
	var b: TerrainBrush = s[1]
	b.stamp(Vector2(100, 100))
	assert_eq(f.height_at(100, 100), 0.0, "under the street stays flat")
	assert_true(f.height_at(100, 150) > 0.0, "beside it rises")


func test_soil_still_paints_under_street() -> void:
	var s := _setup()
	var f: HeightField = s[0]
	var b: TerrainBrush = s[1]
	b.mode = TerrainBrush.Mode.BODEN
	b.soil_kind = 2
	b.stamp(Vector2(100, 100))
	assert_eq(f.soil_at(100, 100), 2)


func test_level_takes_start_height() -> void:
	var f := HeightField.create(Rect2(0, 0, 200, 200))
	for i: int in f.heights.size():
		f.heights[i] = 10.0
	var b := TerrainBrush.new()
	b.field = f
	b.radius = 40.0
	b.mode = TerrainBrush.Mode.ANGLEICHEN
	b.target = 3.0
	b.stamp(Vector2(100, 100))
	assert_almost_eq(f.height_at(100, 100), 3.0, 0.01)
	assert_almost_eq(f.height_at(115, 100), 3.0, 0.01)
	assert_eq(f.height_at(180, 100), 10.0, "outside the radius untouched")
