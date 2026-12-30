extends "res://tests/test_case.gd"
## Houses follow a change of streets and water in the map editor ([HouseResettle]).

const SHOP := "altstadt/haus_erker"
const HOME := "haus_erker_wohnen"
const FAR := Vector2(900.0, 900.0)

var _city: CityBuildings
var _map: MapData
var _editor: RoadEditor
var _sync: HouseSync
var _resettle: HouseResettle
var _history: BuildHistory


func before_each() -> void:
	SnowCapQueue.on_demand = true  # no snow caps: quitting in the middle of one can crash
	SnowCapQueue.wanted = false
	_city = CityBuildings.new()
	_map = MapData.new()
	_editor = RoadEditor.new()
	_editor.plan = _streets(StreetGraph.Class.LANE)
	_add(Vector2.ZERO, {})
	_add(Vector2(20.0, 0.0), {"art": "laden"})
	_add(Vector2(40.0, 0.0), {"art": "wohnhaus"})
	_add(FAR, {})
	_sync = HouseSync.new()
	var cells := HouseCells.new()
	cells.setup(_city)
	_sync.setup(cells, _map, _city)
	_resettle = HouseResettle.new()
	_history = BuildHistory.new()
	_resettle.setup(_map, _editor, _sync, _history)


func after_each() -> void:
	_resettle.shutdown()
	SnowCapQueue.forget()
	SnowCapQueue.on_demand = false
	SnowCapQueue.wanted = true
	_city.free()


func _add(at: Vector2, changes: Dictionary) -> void:
	var entry := {"key": SHOP, "x": at.x, "z": at.y, "rot": 0.0}
	if not changes.is_empty():
		entry[HouseKind.FIELD] = changes
	_map.buildings_placed.append(entry)
	var p := BuildingOverrides.to_placement(entry, BuildingAssets.rect(SHOP))
	HouseStand.of(_editor.plan).settle(p)
	_city.placements.append(p)


func _streets(cls: StreetGraph.Class) -> StreetPlanData:
	var plan := StreetPlanData.new()
	var road := StreetPlanData.Poly.new()
	road.cls = cls
	road.points = [Vector3(-90.0, 0.0, -18.0), Vector3(90.0, 0.0, -18.0)]
	plan.roads.append(road)
	return plan


func _models() -> Array[String]:
	var out: Array[String] = []
	for p: GlbPlacement in _city.placements:
		out.append(p.model)
	return out


func test_houses_follow_the_street_and_come_back() -> void:
	var quiet := [HOME, "haus_erker", HOME, HOME]
	assert_eq(_models(), quiet)
	_resettle.finish()
	assert_eq(_models(), quiet, "nothing changed yet")
	assert_eq(_resettle.asked, 0, "a loaded map stands right")
	var entries := _map.buildings_placed.duplicate(true)
	_editor.plan = _streets(StreetGraph.Class.MAIN)
	assert_true(_resettle.is_busy())
	_resettle.finish()
	assert_eq(_models(), ["haus_erker", "haus_erker", HOME, HOME], "set by hand stays")
	assert_eq(_resettle.asked, 3, "the house far away is not asked")
	assert_eq(_resettle.changed, 1)
	assert_eq(_map.buildings_placed, entries, "the map itself stays")
	_editor.plan = _streets(StreetGraph.Class.LANE)  # what undo does
	_resettle.finish()
	assert_eq(_models(), quiet)


func test_what_was_built_before_the_first_pass_counts_too() -> void:
	_editor.plan = _streets(StreetGraph.Class.MAIN)
	_history.record("Umbau", {}, {})
	_resettle.finish()
	assert_eq(_resettle.asked, 4)
	assert_eq(_models(), ["haus_erker", "haus_erker", HOME, HOME])


func test_every_entry_finds_its_own_house() -> void:
	for i: int in _city.placements.size():
		assert_eq(_sync.placed(_map.buildings_placed[i]), _city.placements[i])


func test_a_river_behind_the_house_makes_it_a_shop() -> void:
	_resettle.finish()
	var field := HeightField.create(Rect2(-200.0, -200.0, 400.0, 400.0))
	field.waters.add_river(PackedFloat32Array([-190, 70, 50, 3, 0, 190, 70, 50, 3, 0]))
	_editor.follow.field = field
	_map.terrain = {"version": 1}
	_resettle.finish()
	assert_eq(_models(), ["haus_erker", "haus_erker", HOME, HOME])


func test_a_house_brought_back_stands_by_the_streets_of_now() -> void:
	_resettle.finish()
	var with_house := {"buildings_placed": _map.buildings_placed.duplicate(true)}
	with_house["buildings_removed"] = []
	with_house["greenery_objects"] = []
	var without := with_house.duplicate(true)
	(without["buildings_placed"] as Array).pop_front()
	_sync.apply(with_house, without)
	assert_eq(_models().size(), 3)
	_editor.plan = _streets(StreetGraph.Class.MAIN)
	_resettle.finish()
	_sync.apply(without, with_house)
	assert_eq(_models(), ["haus_erker", HOME, HOME, "haus_erker"])
