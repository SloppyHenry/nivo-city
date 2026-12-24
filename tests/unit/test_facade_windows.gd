extends "res://tests/test_case.gd"
## Table of the facade windows: every house with apartments has a line, its homes have the
## numbers of their doors, and the plan of an apartment has the windows of its facade.

const NATIVE := &"FacadeNative"
const PLAN := &"InteriorPlanNative"
const TABLE := "res://resources/interiors/fenster.json"
const UNITS := "res://resources/interiors/einheiten.json"
const HOUSES := "res://resources/interiors/gebaeude.json"
const MODELS := "res://assets/models/%s.glb"
const HOUSE := "stadtbauten/altbau_eck"


func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func test_every_house_with_apartments_is_in_the_table() -> void:
	var table := _json(TABLE)
	var units := _json(UNITS)
	assert_false(units.is_empty(), "houses")
	for model: String in units:
		assert_true(table.has(model), model)
		var storeys: Array = table[model]
		for i: int in storeys.size():
			var count := int((units[model] as Array)[mini(i, (units[model] as Array).size() - 1)])
			var line: Variant = storeys[i]
			var known: Dictionary = line if line is Dictionary else storeys[int(line)]
			assert_eq(known.size(), maxi(count, 0) if count >= 0 else 1, "%s %d" % [model, i])
	assert_eq(table.size(), units.size())


func test_the_table_numbers_homes_like_their_doors() -> void:
	if not ClassDB.class_exists(NATIVE):
		return
	var houses := _json(HOUSES)
	var catalog := InteriorCatalog.load_file()
	for key: String in [HOUSE, "hochhaeuser/podium"]:
		var path := MODELS % key
		var model := InteriorModel.from_scene(key, load(path), catalog.entry(key))
		var entry := JSON.stringify(houses[key])
		for storey: int in [1, 3, 4]:
			var doors := FlatDoors.of(model, storey)
			var homes: Array = ClassDB.class_call_static(
				NATIVE, &"homes", ProjectSettings.globalize_path(path), entry, storey
			)
			assert_eq(homes.size(), doors.size(), "%s %d" % [key, storey])
			for i: int in mini(homes.size(), doors.size()):
				var home: Dictionary = homes[i]
				assert_eq(int(home["nr"]), int(doors[i]["nr"]))
				assert_eq(str(home["einheit"]), str(doors[i]["einheit"]))
				assert_true((home["rein"] as Vector3).is_equal_approx(doors[i]["rein"]), key)


func test_a_flat_has_the_windows_of_its_facade() -> void:
	if not ClassDB.class_has_method(PLAN, &"flat"):
		return
	var plan: Dictionary = ClassDB.class_call_static(
		PLAN, &"flat", HOUSE + "@10,20#1.3", Vector2.ZERO
	)
	var windows: Array = plan["windows"]
	assert_true(windows.size() >= 2, "windows")
	for w: Dictionary in windows:
		assert_eq(w["bars"], Vector2i(1, 1), "cross like on the facade")
