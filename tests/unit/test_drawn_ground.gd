extends "res://tests/test_case.gd"
## Grass beside a street stands on the drawn terrain, not on the hill that was cut away
## ([DrawnGround], [GrassField]).

const HILL := 20.0

var _f: HeightField
var _cut: ConformedHeight


func before_each() -> void:
	_f = HeightField.create(Rect2(-128.0, -128.0, 512.0, 512.0))
	_f.heights.fill(HILL)
	var r := StreetPlanData.Poly.new()
	r.cls = StreetGraph.Class.LANE
	r.points = [Vector3(0.0, 8.0, -100.0), Vector3(0.0, 8.0, 100.0)]
	var plan := StreetPlanData.new()
	plan.roads = [r]
	_cut = ConformedHeight.create(plan, _f)
	DrawnGround.set_tile(_f, Vector2i.ZERO, TerrainTileMesher.build(_f, Vector2i.ZERO, 2, _cut)[0])


func after_each() -> void:
	DrawnGround.clear()
	WaterQuery.reset()


## Between two mesh points (4 m) the triangle bridges the foot of a 1:1 slope by up to 1 m.
func test_height_is_that_of_the_cut() -> void:
	for x: float in [0.0, 6.0, 12.0, 20.0, 60.0]:
		for z: float in [-30.0, 1.5, 40.0]:
			var y := DrawnGround.height_at(x, z)
			assert_almost_eq(y, _cut.height_at(x, z), 1.0, "at %.0f, %.1f" % [x, z])
	assert_almost_eq(DrawnGround.height_at(0.0, 0.0), 8.0, 0.01)
	assert_almost_eq(DrawnGround.height_at(100.0, 0.0), HILL, 0.01)
	assert_true(is_nan(DrawnGround.height_at(300.0, 0.0)), "no tile there")


func test_mesh_points_are_met_exactly() -> void:
	var verts: PackedVector3Array = TerrainTileMesher.build(_f, Vector2i.ZERO, 2, _cut)[0]
	for i: int in range(0, verts.size(), 97):
		var y := DrawnGround.height_at(verts[i].x, verts[i].z)
		if not is_nan(y):
			assert_almost_eq(y, verts[i].y + TerrainMesh.SINK, 0.001)


func test_grass_does_not_hang_over_a_cut() -> void:
	var streets := StreetBuilder.new()
	streets.ground = _f
	var grass := GrassField.new()
	grass.road = RoadHeight.new()
	grass.road.use_streets(streets)
	var rows := PackedFloat32Array()
	for x: int in range(-24, 25):
		rows.append_array([1.0, 0.0, 0.0, x, 0.0, 0.3, 0.0, 0.0, 0.0, 0.0, 1.0, 3.0])
	var set_down := grass._settled(rows, false)
	# On the 1:1 slopes of the cut only some of it is left ([GrassSlope]).
	assert_true(set_down.size() > rows.size() / 3, "grass beside the street")
	for i: int in range(0, set_down.size(), GrassField.ROW):
		var x := set_down[i + 3]
		var y := set_down[i + GrassField.Y_AT]
		assert_almost_eq(y, DrawnGround.height_at(x, set_down[i + 11]), 0.001)
		assert_true(absf(x) > 10.0 or y < HILL - 5.0, "hangs in the air at x = %.0f: %.1f" % [x, y])
	grass.free()
	streets.free()


func test_changes_are_counted_and_quays_left_out() -> void:
	var before := DrawnGround.version
	DrawnGround.set_tile(_f, Vector2i.ZERO, PackedVector3Array())
	assert_true(DrawnGround.version > before)
	assert_true(is_nan(DrawnGround.height_at(0.0, 0.0)))


## Another map: nothing of the old hills stays, and the old view going late takes nothing along.
func test_another_map_starts_empty() -> void:
	var f := HeightField.create(Rect2(-128.0, -128.0, 512.0, 512.0))
	f.heights.fill(3.0)
	var verts: PackedVector3Array = TerrainTileMesher.build(f, Vector2i(1, 0), 2, f)[0]
	DrawnGround.set_tile(f, Vector2i(1, 0), verts)
	assert_true(is_nan(DrawnGround.height_at(0.0, 0.0)), "tile of the old map is gone")
	DrawnGround.release(_f)
	assert_almost_eq(DrawnGround.height_at(200.0, 0.0), 3.0, 0.01)
	DrawnGround.release(f)
	assert_true(is_nan(DrawnGround.height_at(200.0, 0.0)))
