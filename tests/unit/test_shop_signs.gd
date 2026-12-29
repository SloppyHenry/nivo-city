extends "res://tests/test_case.gd"
## Shops: their signs in the city, the set-up in the map editor, saving and undo.

const BOOKS := "altstadt/haus_buch"
const HOME := "haeuser/stadthaus_wohnen"
const PINK := {"geschaeft": "buchladen", "vorne": {"farbe": "pink", "text": "Leselicht"}}

var _nodes: Array[Node] = []


func after_each() -> void:
	for n: Node in _nodes:
		n.free()
	_nodes.clear()
	TestTmp.clean()


func _house(key: String, x: float, shop: Dictionary = {}) -> GlbPlacement:
	var entry := {"key": key, "x": x, "z": 5.0, "rot": 0.0, HouseKind.FIELD: shop}
	return BuildingOverrides.to_placement(entry, BuildingAssets.rect(key))


func _signs() -> ShopSigns:
	var signs := ShopSigns.create(CityNeon._sign_material(), ShaderMaterial.new())
	_nodes.append(signs)
	return signs


## House of the map at x = 10 and one of the generator at x = 60.
func _editor() -> HouseActions:
	var city := CityBuildings.new()
	_nodes.append(city)
	var map := MapData.new()
	map.buildings_placed.append({"key": BOOKS, "x": 10.0, "z": 5.0, "rot": 0.0})
	city.placements.append(_house(BOOKS, 10.0))
	var auto := _house(BOOKS, 60.0)
	auto.area_name = "ALTSTADT"
	city.placements.append(auto)
	var actions := HouseActions.new()
	actions.map = map
	actions.history = BuildHistory.new()
	actions.cells = HouseCells.new()
	actions.cells.setup(city)
	actions.sync = HouseSync.new()
	actions.sync.setup(actions.cells, map, city)
	return actions


func test_every_shop_can_carry_both_signs() -> void:
	var both := {"vorne": {"an": true}, "seitlich": {"an": true}}
	var shops := 0
	for key: String in BuildingMeta.keys():
		if not HouseKind.is_shop(key):
			continue
		shops += 1
		var signs := _signs()
		assert_true(signs.sync([_house(key, 0.0, both)]), key)
		assert_eq(signs.light_points().size(), 1, key)
		var box := BuildingAssets.aabb(key)
		for p: Vector3 in signs.light_points():
			assert_true(p.y > 1.0 and p.y < box.end.y + 3.0, "%s: lamp at %s" % [key, p])
	assert_true(shops > 70, str(shops))


func test_only_changed_cells_are_built_again() -> void:
	var signs := _signs()
	var a := _house(BOOKS, 10.0)
	var b := _house(BOOKS, 500.0)
	var home := _house(HOME, 40.0)
	assert_true(signs.sync([a, b, home]))
	assert_eq(signs.get_child_count(), 2, "one cell per shop, none for the home")
	assert_false(signs.sync([a, b, home]), "nothing changed")
	var kept := signs._cells[Vector2i(3, 0)]["node"] as Node
	a.shop = PINK
	assert_true(signs.sync([a, b, home]))
	assert_true(signs._cells[Vector2i(3, 0)]["node"] == kept, "the other cell stays")
	assert_true(signs.sync([b]))
	assert_eq(signs.get_child_count(), 1)


func test_baked_lettering_goes_and_the_measures_stay() -> void:
	assert_true(BuildingAssets.lettering(BOOKS).has_volume())
	assert_false(BuildingAssets.lettering(HOME).has_volume())
	for key: String in BuildingMeta.keys():
		if not HouseKind.is_shop(key):
			continue
		var was: AABB = BuildingMeta.entry(key)["aabb"]
		assert_true(BuildingAssets.aabb(key).is_equal_approx(was), key)


func test_set_up_is_one_step_and_can_be_undone() -> void:
	var actions := _editor()
	var house := actions.cells.house_at(Vector2(10.0, 5.0))
	var before := MapState.capture(actions.map)
	assert_true(ShopFurnish.apply(actions, house, PINK) == house, "the house itself stays")
	assert_eq(actions.map.buildings_placed[0][HouseKind.FIELD], PINK)
	assert_eq(house.shop, PINK)
	var after := MapState.capture(actions.map)
	MapState.restore(actions.map, before)
	actions.sync.apply(after, before)
	assert_eq(house.shop, {})
	assert_false(actions.map.buildings_placed[0].has(HouseKind.FIELD))


func test_a_generated_house_becomes_one_of_the_map() -> void:
	var actions := _editor()
	var house := actions.cells.house_at(Vector2(60.0, 5.0))
	var now := ShopFurnish.apply(actions, house, PINK)
	assert_true(now != null and now != house)
	assert_eq(now.shop, PINK)
	assert_eq(actions.map.buildings_placed.size(), 2)
	assert_eq(actions.map.buildings_removed.size(), 1)
	assert_true(now.transform.is_equal_approx(house.transform), "same place")


func test_the_window_changes_the_house_and_goes_back_to_the_standard() -> void:
	var actions := _editor()
	var panel := ShopPanel.new()
	_nodes.append(panel)
	panel.open_house(actions, actions.cells.house_at(Vector2(10.0, 5.0)))
	for page: String in [ShopPanel.BUSINESS, ShopMotifs.FRONT, ShopMotifs.SIDE]:
		assert_true(panel.find_child(page, true, false) != null, page)
	panel._go(ShopMotifs.FRONT)
	panel.edit.set_sign(ShopMotifs.FRONT, "farbe", "green")
	var stored: Dictionary = actions.map.buildings_placed[0][HouseKind.FIELD]
	assert_eq(stored, {"geschaeft": "buchladen", "vorne": {"farbe": "green"}})
	assert_eq(HouseKind.check(BOOKS, stored).size(), 0)
	panel._switch_sign(false)
	assert_eq(panel.edit.sign_of(ShopMotifs.FRONT), {})
	panel.edit.reset(ShopMotifs.FRONT)
	assert_false(actions.map.buildings_placed[0].has(HouseKind.FIELD), "standard = nothing stored")
	assert_true(panel.close() and panel.visible, "first back to the overview")
	assert_true(panel.close() and not panel.visible)


func test_text_keeps_only_letters_the_signs_have() -> void:
	assert_eq(ShopEdit.clean("  Café 漢 Über Öl  "), "Café  Über Öl")


func test_cards_by_kind_quarter_and_word() -> void:
	var bar := BuildContextBar.new()
	_nodes.append(bar)
	var head := HouseCardHead.new()
	bar.set_head(&"house", head)
	bar.show_tool(&"house", true, true)
	var all := bar._items()
	head.pick_kind(1)
	var shops := all.filter(head.passes)
	assert_true(shops.size() > 60, str(shops.size()))
	assert_true(shops.all(func(it: Dictionary) -> bool: return HouseKind.is_shop(it["key"])))
	head._on_search("buchladen")
	assert_true(all.filter(head.passes).size() >= 1)
	head._on_search("")
	head.pick_kind(2)
	assert_true(
		all.filter(head.passes).all(
			func(it: Dictionary) -> bool: return it["house"] == HouseKind.HOME
		)
	)


func test_the_map_keeps_the_set_up() -> void:
	var m := MapData.new()
	m.map_name = "t"
	m.buildings_placed = [{"key": BOOKS, "x": 1.0, "z": 2.0, "rot": 0.0, HouseKind.FIELD: PINK}]
	var back := MapCodec.from_dict(MapCodec.to_dict(m))
	assert_eq(back.buildings_placed[0][HouseKind.FIELD], PINK)
	var node := EditorBuildingNode.new()
	_nodes.append(node)
	node.apply_entry(back.buildings_placed[0])
	assert_eq(node.to_entry()[HouseKind.FIELD], PINK, "the 3D editor keeps it too")
