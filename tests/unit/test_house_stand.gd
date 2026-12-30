extends "res://tests/test_case.gd"
## Shop or home by place ([HouseStand]) and by hand, in the city and in the map editor.

const SHOP := "altstadt/haus_erker"
const HOME := "altstadt/haus_erker_wohnen"

var _city: CityBuildings


func before_each() -> void:
	SnowCapQueue.on_demand = true  # no snow caps: quitting in the middle of one can crash
	SnowCapQueue.wanted = false


func after_each() -> void:
	SnowCapQueue.forget()
	SnowCapQueue.on_demand = false
	SnowCapQueue.wanted = true
	if _city != null:
		_city.free()
		_city = null


func test_place_decides_between_shop_and_home() -> void:
	var plan := StreetPlanData.new()
	assert_eq(_settled(plan, {}), HOME, "quiet place")
	assert_eq(_settled(plan, {"art": "laden"}), SHOP, "set by hand")
	var road := StreetPlanData.Poly.new()
	road.cls = StreetGraph.Class.MAIN
	road.points = [Vector3(-90.0, 0.0, -18.0), Vector3(90.0, 0.0, -18.0)]
	plan.roads.append(road)
	assert_eq(_settled(plan, {}), SHOP, "main street")
	assert_eq(_settled(plan, {"art": "wohnhaus"}), HOME, "set by hand")


func test_squares_and_the_water_draw_shops() -> void:
	var plan := StreetPlanData.new()
	var road := StreetPlanData.Poly.new()
	road.cls = StreetGraph.Class.LANE
	road.points = [Vector3(-90.0, 0.0, -18.0), Vector3(90.0, 0.0, -18.0)]
	plan.roads.append(road)
	assert_eq(_settled(plan, {}), HOME, "lane")
	road.name = "Lindenplatz"
	assert_eq(_settled(plan, {}), SHOP, "street around a square")
	road.name = ""
	var field := HeightField.create(Rect2(-200.0, -200.0, 400.0, 400.0))
	assert_eq(_settled(plan, {}, field), HOME, "dry land")
	field.waters.add_river(PackedFloat32Array([-190, 70, 50, 3, 0, 190, 70, 50, 3, 0]))
	assert_eq(_settled(plan, {}, field), SHOP, "river behind the house")


func _settled(plan: StreetPlanData, changes: Dictionary, field: HeightField = null) -> String:
	var entry := {"key": SHOP, "x": 0.0, "z": 0.0, "rot": 0.0}
	entry[HouseKind.FIELD] = changes
	var p := BuildingOverrides.to_placement(entry, BuildingAssets.rect(SHOP))
	HouseStand.of(plan, field).settle(p)
	return p.group + "/" + p.model


func _editor() -> HouseActions:
	_city = CityBuildings.new()
	var map := MapData.new()
	map.buildings_placed.append({"key": SHOP, "x": 10.0, "z": 5.0, "rot": 0.0})
	var p := BuildingOverrides.to_placement(map.buildings_placed[0], BuildingAssets.rect(SHOP))
	HouseStand.of(StreetPlanData.new()).settle(p)
	_city.placements.append(p)
	var actions := HouseActions.new()
	actions.map = map
	actions.history = BuildHistory.new()
	actions.cells = HouseCells.new()
	actions.cells.setup(_city)
	actions.sync = HouseSync.new()
	actions.sync.setup(actions.cells, map, _city)
	actions.sync.stand_of = func() -> HouseStand: return HouseStand.of(StreetPlanData.new())
	return actions


func test_the_shop_window_turns_a_home_into_a_shop_and_back() -> void:
	var actions := _editor()
	var house := _city.placements[0]
	assert_eq(house.group + "/" + house.model, HOME)
	var edit := ShopEdit.new()
	edit.open_house(actions, house)
	assert_eq(edit.key, SHOP)
	assert_true(edit.is_home())
	edit.set_kind(HouseKind.SHOP)
	assert_eq(actions.map.buildings_placed[0][HouseKind.FIELD], {"art": "laden"})
	assert_true(not edit.is_home(), "still a home")
	assert_true(_city.placements.has(edit.house), "lost from the city")
	edit.set_kind("")
	assert_true(not actions.map.buildings_placed[0].has(HouseKind.FIELD))
	assert_true(edit.is_home(), "place counts again")


func test_the_map_keeps_the_name_of_the_shop() -> void:
	var actions := _editor()
	assert_eq(actions.map.buildings_placed[0]["key"], SHOP)
	for tab: String in HouseCatalog.tabs():
		assert_true(not (HouseCatalog.tabs()[tab] as Array).has(HOME), "card for a home version")
	assert_true(HouseKind.check(SHOP, {"art": "wohnhaus"}).is_empty())
	assert_true(not HouseKind.check("altstadt/haus_schmal", {"art": "laden"}).is_empty())
