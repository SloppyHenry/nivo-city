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


## The map of Neontal: every board has a house, stands on its roof and moved nothing.
func test_boards_of_neontal() -> void:
	var plan := CityPlan.load_or_plan(CityBuildings.PLAN)
	var map := MapSource.map_for(CityBuildings.PLAN)
	var wanted := map.props.filter(
		func(e: Dictionary) -> bool: return e["typ"] == RoofBillboards.PROP
	)
	var boards := RoofBillboards.of_map(CityBuildings.PLAN, plan.placements)
	assert_eq(boards.size(), wanted.size())
	assert_true(boards.size() >= 2, "two boards at the opera square")
	for p: GlbPlacement in plan.placements + plan.kit:
		var model := p.group + "/" + p.model
		assert_false(model.begins_with(RoofBillboards.MODELS), "no boards in the simulation")
	for board: GlbPlacement in boards:
		var o := board.transform.origin
		var house := RoofBillboards.house_at(plan.placements, Vector2(o.x, o.z))
		assert_true(house != null)
		for side: float in [-0.5, 0.5]:
			var width := BuildingAssets.aabb(board.group + "/" + board.model).size.x
			var end := board.transform * Vector3(width * side * 0.98, 0.0, 0.0)
			var below := RoofBillboards.house_at(plan.placements, Vector2(end.x, end.z))
			assert_true(below == house, "%s stands over its edge" % board.model)
