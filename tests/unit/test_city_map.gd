extends "res://tests/test_case.gd"
## City map: shapes from the street plan, places with their filter, names, and the picture that
## is only drawn when the view changes.


func _plan() -> StreetPlanData:
	var plan := StreetPlanData.new()
	plan.roads = [
		_road(StreetGraph.Class.MAIN, "Hauptstraße", Vector3.ZERO, Vector3(400, 0, 0)),
		_road(StreetGraph.Class.GRID, "", Vector3(200, 0, -150), Vector3(200, 0, 150)),
		_road(StreetGraph.Class.FOOTPATH, "Pfad", Vector3(0, 0, 50), Vector3(90, 0, 60)),
	]
	var a := StreetPlanData.Area.new()
	a.name = "INDUSTRIE_OST"
	a.rect = Rect2(0, -100, 400, 200)
	plan.areas = [a]
	return plan


func _road(cls: int, title: String, a: Vector3, b: Vector3) -> StreetPlanData.Poly:
	var r := StreetPlanData.Poly.new()
	r.cls = cls
	r.name = title
	r.points = [a, b]
	return r


func test_every_street_class_has_a_style() -> void:
	for cls: String in StreetPlanData.CLASS_NAMES:
		var row := CityMapShapes.row_of(StreetPlanData.CLASS_NAMES[cls])
		assert_true(row >= 0, "Klasse %s fehlt auf der Karte" % cls)
	assert_eq(CityMapShapes.row_of(-1), -1)


func test_reads_a_plan_without_a_map_file() -> void:
	var data := CityMapData.of(_plan())
	assert_eq(data.streets.size(), 3)
	assert_eq(data.bounds, Rect2(0, -150, 400, 300))
	assert_true(data.ground != null and data.city != null, "Netze da")
	assert_eq(data.stretches.size(), 15)
	assert_eq(str(data.labels[0]["name"]), "Industrie Ost")
	assert_true(CityMapData.of(null).streets.is_empty(), "ohne Plan leer")
	assert_true(CityMapData.of(StreetPlanData.new()).city == null, "leere Karte ohne Netz")


func test_edited_map_keeps_the_marks_of_the_game() -> void:
	var old := CityMapData.of(_plan())
	old.add_spots(&"taxi", [{"x": 5, "z": 6}])
	old.add_spots(&"metro", [{"x": 7, "z": 8, "name": "U1"}])
	var plan := _plan()
	plan.roads.append(_road(StreetGraph.Class.LANE, "Neu", Vector3.ZERO, Vector3(0, 0, 700)))
	var fresh := BuildCityMap.renewed(old, plan, null, null)
	assert_eq(fresh.streets.size(), 4)
	assert_eq(fresh.bounds.end.y, 700.0)
	assert_eq(fresh.places.size(), 1, "Taxistand bleibt, U-Bahn kommt aus der Karte")


func test_bridges_and_tunnels_leave_the_plain_streets() -> void:
	var plan := _plan()
	plan.roads[0].forced = StreetKind.BRIDGE
	plan.roads[1].forced = StreetKind.TUNNEL
	var shapes := CityMapShapes.new(plan, null, CityMapData.new())
	var big := CityMapShapes.STREETS.size() - 1
	assert_eq(shapes._rows[big].size(), 0)
	assert_eq(shapes._bridges[big].size(), 1)
	assert_eq(shapes._tunnels[CityMapShapes.row_of(StreetGraph.Class.GRID)].size(), 1)


func test_places_join_and_follow_the_filter() -> void:
	var places: Array[Dictionary] = [
		{"kind": &"laden", "name": "Blumen", "at": Vector2(0, 0)},
		{"kind": &"laden", "name": "Obst", "at": Vector2(6, 0)},
		{"kind": &"saeule", "name": "", "at": Vector2(100, 0)},
		{"kind": &"automat", "name": "", "at": Vector2(50, 0)},
	]
	var area := Rect2(-10, -10, 200, 20)
	var joined := MapPins.groups(places, 1.0, true)
	var pins := MapPins.layout(joined, Transform2D.IDENTITY, area, [])
	assert_eq(pins.size(), 2, "Automaten sind zu Beginn aus, Läden stehen zusammen")
	var shops := MapPins.at(pins, Vector2(3, 0))
	assert_eq(int(shops["count"]), 2)
	assert_eq(MapPins.group_title(shops), "2 × " + MapWords.of("laden"))
	assert_eq(MapPins.group_title(MapPins.at(pins, Vector2(101, 1))), MapWords.of("saeule"))
	assert_true(MapPins.at(pins, Vector2(60, 0)).is_empty())
	assert_eq(MapPins.groups(places, 4.0, true).size(), 3, "nah stehen sie einzeln")
	MapPins.toggle(&"laden")
	assert_eq(MapPins.groups(places, 1.0, true).size(), 1)
	MapPins.toggle(&"laden")
	var under: Array[Rect2] = [Rect2(90, -5, 20, 10)]
	assert_eq(MapPins.layout(joined, Transform2D.IDENTITY, area, under).size(), 1)


func test_district_names_read_well() -> void:
	assert_eq(CityMapNames.pretty("SUEDSTADT"), "Südstadt")
	assert_eq(CityMapNames.pretty("VELAHAFEN"), "Velahafen")
	assert_eq(CityMapNames.pretty("Alter Hafen"), "Alter Hafen")


func test_names_use_the_visible_part_of_a_street() -> void:
	var box := Rect2(0, 0, 100, 50)
	var part := CityMapLabels.inside(Vector2(-100, 25), Vector2(300, 25), box)
	assert_eq(part, PackedVector2Array([Vector2(0, 25), Vector2(100, 25)]))
	assert_true(CityMapLabels.inside(Vector2(-10, 80), Vector2(200, 80), box).is_empty())


func test_the_picture_is_kept_until_the_view_changes() -> void:
	var surface := CityMapSurface.new()
	surface.use(CityMapData.of(_plan()))
	assert_true(surface.show_view(Vector2.ZERO, 1.0, Vector2i(64, 64), 1.0))
	assert_false(surface.show_view(Vector2.ZERO, 1.0, Vector2i(64, 64), 1.0))
	assert_true(surface.show_view(Vector2.ZERO, 2.0, Vector2i(64, 64), 1.0))
	assert_eq(surface.drawn, 2)
	surface.free()


func test_words_in_both_languages() -> void:
	var before := TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	assert_eq(MapWords.of("laden"), "Shops")
	assert_eq(MapWords.distance(1840.0), "1.8 km")
	TranslationServer.set_locale("de")
	assert_eq(MapWords.of("laden"), "Läden")
	assert_eq(MapWords.distance(1840.0), "1,8 km")
	assert_eq(MapWords.distance(123.0), "120 m")
	for id: String in MapWords.WORDS:
		assert_eq((MapWords.WORDS[id] as Array).size(), 2, id)
	for kind: StringName in MapPins.KINDS:
		assert_true(MapWords.WORDS.has(str(kind)), "Wort für %s" % kind)
		assert_true(UiIcon.has_icon(MapPins.KINDS[kind][0]), "Symbol für %s" % kind)
	TranslationServer.set_locale(before)


## Between a Broadway square and the next junction the game leaves the street out and houses
## stand there: the map must not draw it either.
func test_shows_only_streets_that_are_built() -> void:
	var plan := StreetPlanData.load_file(StreetBuilder.PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	var data := CityMapData.of(plan, [], [], null, graph)
	var gone := 0
	for i: int in data.streets.size():
		if not StreetGraph.GRAPH_CLASSES.has(data.classes[i]):
			continue
		var line := data.streets[i]
		for k: int in line.size() - 1:
			var steps := maxi(1, roundi(line[k].distance_to(line[k + 1]) / 4.0))
			for s: int in steps:
				var at := line[k].lerp(line[k + 1], (s + 0.5) / steps)
				gone += 0 if _on_network(graph, at) else 1
	assert_eq(gone, 0, "Stellen ohne Straße")
	var at_podium := CityMapGaps.new(plan, graph).built(
		PackedVector2Array([Vector2(18, -44), Vector2(220, -44)]), StreetGraph.Class.GRID
	)
	assert_eq(at_podium.size(), 1)
	assert_almost_eq(at_podium[0][0].x, 88.0, 0.5)
	assert_almost_eq(at_podium[0][-1].x, 220.0, 0.5)


func _on_network(graph: StreetGraph, at: Vector2) -> bool:
	for e: StreetGraph.Edge in graph.edges:
		if StreetGraph.polyline_distance(at, e.points) < 4.0:
			return true
	return false
