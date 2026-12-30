extends "res://tests/test_case.gd"
## Video boards on roofs: on top of the house below them, clear of other roof pieces.

const HOUSE := "stadtbauten/kaufhaus"


func _at(key: String, pos: Vector3) -> GlbPlacement:
	var p := GlbPlacement.new()
	p.group = key.get_slice("/", 0)
	p.model = key.get_slice("/", 1)
	p.transform = Transform3D(Basis.IDENTITY, pos)
	return p


func _entry(x: float, z: float, size: String) -> Dictionary:
	return {"typ": RoofBillboards.PROP, "x": x, "z": z, "rot": 90.0, "text": size}


func test_board_stands_on_the_roof_of_the_house_below() -> void:
	var house := _at(HOUSE, Vector3(100.0, 2.0, 50.0))
	var mid := BuildingAssets.rect(HOUSE).get_center() + Vector2(100.0, 50.0)
	var props: Array[Dictionary] = [
		_entry(mid.x, mid.y, "10x6"), _entry(400.0, 0.0, "10x6"), _entry(mid.x, mid.y, "1x1")
	]
	var boards := RoofBillboards.boards_of(props, [house] as Array[GlbPlacement])
	assert_eq(boards.size(), 1, "only the entry with a house and a known size")
	var top := 2.0 + BuildingAssets.aabb(HOUSE).end.y
	assert_almost_eq(boards[0].transform.origin.y, top, 0.001)
	assert_almost_eq((boards[0].transform.basis * Vector3.FORWARD).x, -1.0, 0.001)


## The map of Neontal uses the video boards of the editor instead: each one hangs on the wall or
## stands on the roof of a house that isn't a home.
func test_boards_of_neontal() -> void:
	var map := MapSource.map_for(CityBuildings.PLAN)
	assert_false(
		map.props.any(func(e: Dictionary) -> bool: return e["typ"] == RoofBillboards.PROP),
		"the editor doesn't know these"
	)
	var houses := CityPlan.load_or_plan(CityBuildings.PLAN).placements
	var boards := map.greenery_objects.filter(
		func(o: Dictionary) -> bool: return ScreenBoards.is_board(str(o["key"]))
	)
	assert_true(boards.size() > 200, "%d boards" % boards.size())
	for o: Dictionary in boards:
		var house := _house_at(houses, Vector2(float(o["x"]), float(o["z"])))
		assert_true(house != null, "%s at %s, %s has a house" % [o["key"], o["x"], o["z"]])
		assert_true(ScreenBoards.motif_of(str(o["key"])) != "", str(o["key"]))
		if house != null:
			var top := BuildingAssets.aabb(house.group + "/" + house.model).end.y
			assert_true(float(o["y"]) < house.transform.origin.y + top + 0.5, str(o["key"]))
			assert_true(
				HouseKind.of(house.group + "/" + house.model) != HouseKind.HOME, house.model
			)


## The highest house whose outline, a meter wider, holds [param at].
func _house_at(houses: Array[GlbPlacement], at: Vector2) -> GlbPlacement:
	var best: GlbPlacement = null
	var top := -INF
	for h: GlbPlacement in houses:
		for wide: PackedVector2Array in Geometry2D.offset_polygon(h.footprint, 1.0):
			var high := h.transform.origin.y + BuildingAssets.aabb(h.group + "/" + h.model).end.y
			if high > top and Geometry2D.is_point_in_polygon(at, wide):
				best = h
				top = high
	return best
