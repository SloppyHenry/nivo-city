extends "res://tests/test_case.gd"
## Growth brush rules (native scatter): reed only at the shore, rock only on steep ground,
## nothing on streets, houses or in the water, stable spots; plants are greenery objects.


## Lake in the west (cells x < 64 m), flat shore, cliff from x = 192 m.
func _field() -> HeightField:
	var f := HeightField.create(Rect2(0, 0, 320, 160))
	for iz: int in f.rows:
		for ix: int in f.cols:
			var x := f.center_of(ix, iz).x
			f.heights[f.idx(ix, iz)] = 2.0 if x < 192.0 else 2.0 + (x - 192.0) * 0.9
			f.water[f.idx(ix, iz)] = 1 if x < 64.0 else 0
	return f


func _scatter(
	f: HeightField, polys: Array[PackedVector2Array], lines: Array[PackedVector3Array], mix: Array
) -> PackedFloat32Array:
	return ClassDB.class_call_static(
		&"GreeneryScatterNative",
		&"scatter",
		f.heights,
		Vector2i(f.cols, f.rows),
		f.origin,
		f.cell,
		GrowthBrush.water_cells(f),
		f.waters.rivers,
		polys,
		lines,
		Vector3.ZERO,
		f.area(),
		2.0,
		PackedFloat32Array(mix),
		GrowthBrush.SEED
	)


func test_kernel_present() -> void:
	assert_true(GrowthBrush.available(), "GreeneryScatterNative geladen")


func test_rules_by_kind() -> void:
	var f := _field()
	var none: Array[PackedVector2Array] = []
	var no_lines: Array[PackedVector3Array] = []
	var s := _scatter(f, none, no_lines, [1, 1, 1, 1, 1])
	var kinds := {}
	for i: int in range(0, s.size(), 3):
		var x := s[i]
		var k := int(s[i + 2])
		kinds[k] = true
		assert_true(
			x > (59.0 if k == 4 else 60.0), "nichts im See außer Schilf am Rand (x %.1f)" % x
		)
		if k == 4:
			assert_true(x < 80.5, "Schilf nur am Ufer (x %.1f)" % x)
		if k == 3:
			assert_true(x > 180.0, "Fels nur am Steilhang (x %.1f)" % x)
	assert_eq(kinds.size(), 5, "alle fünf Arten kommen vor: %s" % str(kinds.keys()))


func test_streets_and_houses_stay_free_and_spots_repeat() -> void:
	var f := _field()
	var house: Array[PackedVector2Array] = [
		PackedVector2Array([Vector2(100, 20), Vector2(140, 20), Vector2(140, 60), Vector2(100, 60)])
	]
	var road: Array[PackedVector3Array] = [
		PackedVector3Array([Vector3(80, 100, 5.0), Vector3(180, 100, 5.0)])
	]
	var s := _scatter(f, house, road, [1, 1, 1, 0, 0])
	for i: int in range(0, s.size(), 3):
		var p := Vector2(s[i], s[i + 1])
		assert_false(Rect2(100, 20, 40, 40).has_point(p), "kein Baum im Haus %s" % str(p))
		var on_road := p.x >= 80.0 and p.x <= 180.0 and absf(p.y - 100.0) < 5.0
		assert_false(on_road, "kein Baum auf der Straße %s" % str(p))
	assert_eq(_scatter(f, house, road, [1, 1, 1, 0, 0]), s, "gleiche Stellen beim zweiten Mal")


func test_plant_is_a_greenery_object() -> void:
	var o := GrowthBrush.plant(Vector2(10.04, 20.0), 0)
	assert_false(o.is_empty(), "Baum")
	assert_true(str(o["key"]).begins_with("baeume/"), str(o))
	assert_eq(GrowthBrush.plant(Vector2(10.04, 20.0), 0), o, "fest je Stelle")
	assert_true(float(o["scale"]) >= 0.8 and float(o["scale"]) <= 1.2)
	var f := _field()
	f.waters.add_lake(f, Vector2(150, 80), 5.0, PackedInt32Array([f.idx(18, 10)]))
	assert_eq(GrowthBrush.water_cells(f)[f.idx(18, 10)], 1, "See zählt als Wasser")
