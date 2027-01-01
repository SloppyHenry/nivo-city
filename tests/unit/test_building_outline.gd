extends "res://tests/test_case.gd"
## Large models block with what they have on the ground, not with the box around them
## ([BuildingOutline]); everything else keeps its footprint.

const CABLE_CAR := "koeln_wahrzeichen/rheinseilbahn"


func _placed(key: String, at := Transform3D.IDENTITY) -> GlbPlacement:
	var p := GlbPlacement.new()
	p.group = key.get_slice("/", 0)
	p.model = key.get_slice("/", 1)
	p.transform = at
	p.footprint = BuildingOverrides.footprint_of(at, BuildingAssets.rect(key))
	return p


static func _in(parts: Array[PackedVector2Array], at: Vector2) -> bool:
	return parts.any(
		func(part: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(at, part)
	)


func test_ground_below_the_cable_car_is_free() -> void:
	var parts := _placed(CABLE_CAR).outlines()
	assert_true(parts.size() > 1, "Stationen und Stützen einzeln")
	for x: int in range(-400, 401, 10):
		if absi(x) < 210 or absi(x) > 235:  # its pylons
			assert_false(_in(parts, Vector2(x, 0.0)), "frei bei x=%d" % x)
	assert_true(_in(parts, Vector2(-453.0, 0.5)), "Station ist fest")


func test_parts_turn_with_the_house() -> void:
	var turned := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(100.0, 0.0, 50.0))
	var flat := _placed(CABLE_CAR).outlines()
	var parts := _placed(CABLE_CAR, turned).outlines()
	assert_eq(parts.size(), flat.size())
	var want := turned * Vector3(flat[0][0].x, 0.0, flat[0][0].y)
	assert_true(parts[0][0].distance_to(Vector2(want.x, want.z)) < 0.01)


func test_normal_houses_keep_their_footprint() -> void:
	var large := 0
	for key: String in BuildingMeta.keys():
		if BuildingOutline.of(key).is_empty():
			continue
		large += 1
		var b: Array = BuildingMeta.stored(key)["aabb"]
		assert_true(maxf(b[3], b[5]) >= BuildingOutline.LARGE, "%s ist klein" % key)
	assert_true(large > 20, "%d große Modelle mit Teilen" % large)
	var p := _placed("aemter/abendschule")
	assert_eq(p.outlines(), [p.footprint] as Array[PackedVector2Array])


## Parts stay on the footprint and are simple polygons.
func test_parts_are_sound() -> void:
	for key: String in BuildingMeta.keys():
		var parts := BuildingOutline.of(key)
		if parts.is_empty():
			continue
		var box := BuildingAssets.rect(key).grow(0.05)
		var out := 0
		for part: PackedVector2Array in parts:
			for v: Vector2 in part:
				out += int(not box.has_point(v))
			assert_false(Geometry2D.triangulate_polygon(part).is_empty(), "%s überkreuzt" % key)
		assert_eq(out, 0, "%s reicht über sich hinaus" % key)
