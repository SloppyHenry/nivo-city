extends "res://tests/test_case.gd"
## Grass on hillsides ([GrassSlope]): laid along the slope, no rows, fewer where it is steep.

const STEP := 0.75


func after_each() -> void:
	DrawnGround.clear()


## Tile that rises by [param slope] per m in x.
func _hill(slope: float) -> void:
	var f := HeightField.create(Rect2(0.0, 0.0, 512.0, 512.0))
	for iz: int in f.rows:
		for ix: int in f.cols:
			f.heights[f.idx(ix, iz)] = f.center_of(ix, iz).x * slope
	DrawnGround.set_tile(f, Vector2i.ZERO, TerrainTileMesher.build(f, Vector2i.ZERO, 2, f)[0])


## Patches on the level grid as Rust hands them out, 30 x 30 m.
func _grid() -> PackedFloat32Array:
	var rows := PackedFloat32Array()
	for iz: int in 40:
		for ix: int in 40:
			var p := Vector2(60.0 + ix * STEP, 60.0 + iz * STEP)
			rows.append_array([0.6, 0.0, 0.8, p.x, 0.0, 0.3, 0.0, 0.0, -0.8, 0.0, 0.6, p.y])
	return rows


func _count(rows: PackedFloat32Array) -> int:
	return rows.size() / GrassField.ROW


func test_level_ground_stays_as_it_was() -> void:
	_hill(0.05)
	assert_eq(GrassSlope.scatter(_grid(), null)[0], _grid())


func test_never_more_and_fewer_with_the_slope() -> void:
	if TerrainGround.mix() == null:
		return
	var before := _count(_grid())
	var last := before
	for slope: float in [0.2, 0.5, 1.0, 2.0]:
		_hill(slope)
		var n := _count(GrassSlope.scatter(_grid(), null)[0])
		assert_true(n <= last, "%.1f: %d patches, before %d" % [slope, n, last])
		last = n
		if slope == 1.0:
			assert_true(n > before * 0.04 and n < before * 0.3, "1:1 slope keeps %d" % n)
	assert_eq(last, 0, "bare on a cliff")


func test_no_rows_on_a_slope() -> void:
	_hill(0.45)
	var rows: PackedFloat32Array = GrassSlope.scatter(_grid(), null)[0]
	# Place across the rows as a share of the grid step: all shares about equally often.
	var bins := PackedInt32Array()
	bins.resize(5)
	for i: int in range(0, rows.size(), GrassField.ROW):
		var off := fposmod((rows[i + 3] - 60.0) / STEP + 0.5, 1.0)
		bins[mini(int(off * 5.0), 4)] += 1
	for n: int in bins:
		assert_true(n > _count(rows) * 0.08, "places across the rows: %s" % bins)


func test_ground_below_a_moved_patch_is_known() -> void:
	_hill(0.45)
	var laid := GrassSlope.scatter(_grid(), null)
	var rows: PackedFloat32Array = laid[0]
	var planes: PackedVector3Array = laid[1]
	assert_eq(planes.size(), _count(rows))
	for i: int in range(0, planes.size(), 37):
		var at := i * GrassField.ROW
		var y := DrawnGround.height_at(rows[at + 3], rows[at + 11])
		assert_almost_eq(planes[i].z, y, 0.001)


func test_patches_lie_along_the_slope() -> void:
	_hill(0.5)
	var row := _grid().slice(0, GrassField.ROW)
	var plane := DrawnGround.plane_at(row[3], row[11])
	assert_almost_eq(plane.x, 0.5, 0.001)
	GrassSlope.lay(row, 0, Vector2(plane.x, plane.y))
	for foot: Vector2 in [Vector2(0.5, 0.0), Vector2(-0.2, 0.4), Vector2(0.0, -0.5)]:
		var x := row[0] * foot.x + row[2] * foot.y
		var y := row[4] * foot.x + row[6] * foot.y
		assert_almost_eq(y, 0.5 * x, 0.001, "every blade foot is on the slope")
	assert_almost_eq(row[5], 0.3, 0.001, "blades stay upright")
