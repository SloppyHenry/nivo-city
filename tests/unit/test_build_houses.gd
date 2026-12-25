extends "res://tests/test_case.gd"
## Houses and green in build mode – save/load round trip, matching the scene with the
## map data (place, remove, undo), brush density, cell rebuild.

const KEY := "altstadt/eckhaus_63"

var _nodes: Array[Node] = []


func after_each() -> void:
	for n: Node in _nodes:
		n.free()
	_nodes.clear()
	TestTmp.clean()


func _map() -> MapData:
	var m := MapData.new()
	m.map_name = "t"
	m.nodes = [
		{"id": 0, "x": -200.0, "z": 0.0, "y": 0.0},
		{"id": 1, "x": 200.0, "z": 0.0, "y": 0.0},
	]
	m.segments = [
		{"id": 0, "a": 0, "b": 1, "class": "GRID", "kind": "strasse", "name": "", "points": []}
	]
	return m


## Mini city without a scene: a [CityBuildings] with one generator house at (50, 50).
func _world() -> Dictionary:
	var city := CityBuildings.new()
	_nodes.append(city)
	var auto := BuildingOverrides.to_placement(
		{"key": KEY, "x": 50.0, "z": 50.0, "rot": 0.0}, BuildingAssets.rect(KEY)
	)
	auto.area_name = "ALTSTADT"
	city.placements.append(auto)
	var far := FarTiles.new()
	_nodes.append(far)
	far.build(city.placements)
	var cells := HouseCells.new()
	cells.setup(city, far)
	var m := _map()
	var sync := HouseSync.new()
	sync.setup(cells, m, city)
	return {"city": city, "cells": cells, "sync": sync, "map": m, "auto": auto, "far": far}


func test_roundtrip_buildings_green_districts() -> void:
	var m := _map()
	m.buildings_placed = [{"key": KEY, "x": 10.5, "z": -20.25, "rot": 90.0}]
	m.buildings_removed = [{"x": 3.0, "z": 4.0}]
	m.greenery_objects = [{"key": "baeume/ahorn", "x": 1.5, "z": 2.5, "rot": 33.0, "scale": 1.1}]
	m.greenery_areas = [{"points": [[0.0, 0.0], [10.0, 0.0], [10.0, 10.0]], "preset": "park"}]
	m.districts = [{"name": "ALTSTADT", "x": 5.0, "z": 6.0}]
	var dir := "user://karten_test/_test_b4"
	assert_true(MapStore.save_map(m, dir))
	var back := MapStore.load_map(dir)
	assert_true(back != null)
	if back == null:
		return
	assert_eq(back.buildings_placed, m.buildings_placed)
	assert_eq(back.buildings_removed, m.buildings_removed)
	assert_eq(back.greenery_objects, m.greenery_objects)
	assert_eq(back.districts, m.districts)
	assert_eq(back.greenery_areas.size(), 1)


func test_sync_places_and_removes_house() -> void:
	var w := _world()
	var cells: HouseCells = w["cells"]
	var sync: HouseSync = w["sync"]
	var city: CityBuildings = w["city"]
	var before := MapState.capture(w["map"])
	var e := {"key": KEY, "x": -80.0, "z": 30.0, "rot": 0.0}
	(w["map"] as MapData).buildings_placed.append(e)
	var after := MapState.capture(w["map"])
	sync.apply(before, after)
	assert_eq(city.placements.size(), 2)
	assert_true(cells.house_at(Vector2(-80.0, 30.0)) != null)
	var label := HouseCells.label_of("altstadt/eckhaus_63@-1,0")
	assert_true(city.get_node_or_null(label) != null, "Stapel der Zelle gebaut")
	sync.apply(after, before)
	assert_eq(city.placements.size(), 1)
	assert_true(cells.house_at(Vector2(-80.0, 30.0)) == null)
	assert_true(city.get_node_or_null(label) == null, "Stapel der Zelle weg")


func test_sync_hides_and_revives_generator_house() -> void:
	var w := _world()
	var cells: HouseCells = w["cells"]
	var sync: HouseSync = w["sync"]
	var auto: GlbPlacement = w["auto"]
	var before := MapState.capture(w["map"])
	var c := BuildingOverrides.centroid_of(auto.footprint)
	(w["map"] as MapData).buildings_removed.append(
		{"x": snappedf(c.x, 0.01), "z": snappedf(c.y, 0.01)}
	)
	var after := MapState.capture(w["map"])
	sync.apply(before, after)
	assert_true(cells.house_at(Vector2(50.0, 50.0)) == null, "Haus entfernt")
	assert_eq((w["city"] as CityBuildings).placements.size(), 0)
	sync.apply(after, before)
	assert_true(cells.house_at(Vector2(50.0, 50.0)) == auto, "dasselbe Haus wieder da")


func test_sync_green_objects() -> void:
	var w := _world()
	var sync: HouseSync = w["sync"]
	var before := MapState.capture(w["map"])
	(w["map"] as MapData).greenery_objects.append(
		{"key": "baeume/ahorn", "x": 70.0, "z": -40.0, "rot": 0.0, "scale": 1.0}
	)
	var after := MapState.capture(w["map"])
	sync.apply(before, after)
	assert_eq((w["city"] as CityBuildings).kit.size(), 1)
	sync.apply(after, before)
	assert_eq((w["city"] as CityBuildings).kit.size(), 0)


func test_brush_never_denser_than_density() -> void:
	var w := _world()
	var m: MapData = w["map"]
	var editor := RoadEditor.new()
	editor.map = m
	editor.plan = MapPlan.to_plan(m, GroundHeight.new())
	var actions := HouseActions.new()
	actions.setup(m, BuildHistory.new(), w["cells"], w["sync"], editor)
	var g := GreenTool.new()
	g.actions = actions
	g.cells = w["cells"]
	g.set_preset("park")
	g.density = 1.0
	g.radius = 20.0
	g._pos = Vector2(0.0, 120.0)
	var first := g.stamp()
	var again := g.stamp()
	var cap := int(1.0 * PI * 20.0 * 20.0 / 100.0)
	assert_true(first > 0 and first <= cap, "erster Abdruck füllt bis zur Dichte (%d)" % first)
	assert_eq(again, 0, "zweiter Abdruck füllt nichts nach")
	assert_eq(actions.erase_green(g._pos, g.radius), first, "Entfernen räumt den Kreis")
	assert_eq(m.greenery_objects.size(), 0)
	actions.band_cache.get_bands(true)


func test_house_browser_init_and_unready_guards() -> void:
	var bar := HouseBar.new()
	bar.browser.set_cities(["Nivo"], 0)
	bar.browser.set_tabs(["Altstadt"], 0)
	bar.browser.set_models([KEY], 0)
	bar.browser.mark_tab(0)
	bar.browser.mark(0)
	var host := Control.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(host)
	host.add_child(bar.browser)
	host.add_child(bar)
	bar.browser._ready()
	bar._ready()
	assert_true(bar.browser._city != null, "HouseBrowser baut Stadtauswahl")
	assert_true(bar.browser._city.item_count > 0, "HouseBrowser erhält Städte beim Start")
	assert_true(bar.browser._tab.item_count > 0, "HouseBrowser erhält Tabs beim Start")
	root.remove_child(host)
	host.free()


## The terrain lifts a tree beside a flat planned street, not one on stored heights, whether
## that street lies above or below 0.
func test_a_tree_on_stored_heights_stays_there() -> void:
	var cells: HouseCells = _world()["cells"]
	cells.ground = _Slope.new()
	for y: float in [6.0, 0.0, -3.0]:
		for stored: bool in [true, false]:
			var p := GlbPlacement.new()
			p.group = "baeume"
			p.model = StreetTreePlanner.TREES[0].get_file()
			p.area_name = StreetTreePlanner.AREA
			p.transform.origin = Vector3(12, y if stored else 0.0, 5)
			p.on_profile = stored
			cells.add_kit(p)
			assert_almost_eq(p.transform.origin.y, y if stored else 6.0, 0.001, "%s" % stored)
			cells.lift_area(Rect2(0, 0, 40, 40))
			assert_almost_eq(p.transform.origin.y, y if stored else 6.0, 0.001, "lifted again")


class _Slope:
	extends GroundHeight

	func height_at(x: float, _z: float) -> float:
		return x * 0.5
