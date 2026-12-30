extends "res://tests/test_case.gd"
## Round HUD minimap: projection and route display (display only).


func test_heading_points_up() -> void:
	# Facing +z (yaw 0): a point 10 m ahead lies straight above the centre.
	var at := Minimap.to_map(Vector2(0, 10), Vector2.ZERO, 0.0, 1.0)
	assert_true(at.is_equal_approx(Vector2(0, -10)), "ahead is up: %s" % at)
	# Facing +x: a point at +x is ahead, a point at +z lies to the right.
	var ahead := Minimap.to_map(Vector2(5, 0), Vector2.ZERO, PI / 2, 2.0)
	assert_true(ahead.is_equal_approx(Vector2(0, -10)), "ahead after turning: %s" % ahead)
	var side := Minimap.to_map(Vector2(0, 5), Vector2.ZERO, PI / 2, 1.0)
	assert_true(side.is_equal_approx(Vector2(5, 0)), "right side: %s" % side)


func test_step_text() -> void:
	assert_eq(Minimap.step_text({}), "")
	assert_eq(Minimap.step_text({"art": "rechts", "in_m": 123}), "→ 120 m")
	assert_eq(Minimap.step_text({"art": "links", "in_m": 2400}), "← 2.4 km")


func test_far_goal_sits_on_the_edge() -> void:
	assert_true(Minimap.on_edge(Vector2(300, 400), 50.0).is_equal_approx(Vector2(30, 40)))
	assert_true(Minimap.on_edge(Vector2(3, 4), 50.0).is_equal_approx(Vector2(3, 4)))


func test_reads_route() -> void:
	var map := Minimap.new()
	assert_false(map.visible, "ohne Stadt keine Karte")
	var data := CityMapData.new()
	data.streets.append(PackedVector2Array([Vector2.ZERO, Vector2(100, 0)]))
	map.set_city(data)
	assert_true(map.visible, "shown without any route")
	var state := ClientState.new()
	state.navi = {
		"ziel": {"x": 400, "z": 400}, "punkte": [[0, 0], [400, 0], [400, 400]], "meter": 800
	}
	map.show_state(state)
	assert_eq(map.route.size(), 3)
	assert_eq(map.goal, Vector2(400, 400))
	state.navi = {}
	map.show_state(state)
	assert_eq(map.route.size(), 0)
	assert_eq(map.goal, Vector2.INF)
	map.free()


func test_status_line_shows_arrival_time() -> void:
	var navi := {
		"ziel": {"name": "Laden"}, "punkte": [[0, 0], [1, 0]], "meter": 1500, "sekunden": 130
	}
	assert_eq(HudInfo.navi_text(navi), "→ Laden 1.5 km · 3 min")


func test_from_map_undoes_to_map() -> void:
	var p := Vector2(130, -40)
	var from := Vector2(20, 10)
	for heading: float in [0.0, 1.0, PI]:
		var px := Minimap.to_map(p, from, heading, 0.7)
		assert_true(
			Minimap.from_map(px, from, heading, 0.7).is_equal_approx(p), "heading %s" % heading
		)


func test_navi_map_is_north_up_and_sets_goals() -> void:
	var mini := Minimap.new()
	var big := NaviMap.new(mini)
	var area := Vector2(400, 400)
	var mid := Vector2(100, 100)
	# Up on the map is -z, right is +x.
	var up := NaviMap.point_at(Vector2(200, 0), area, mid, 200.0)
	assert_true(up.is_equal_approx(Vector2(100, -100)), "up: %s" % up)
	var right := NaviMap.point_at(Vector2(400, 200), area, mid, 200.0)
	assert_true(right.is_equal_approx(Vector2(300, 100)), "right: %s" % right)
	var sent: Array[Dictionary] = []
	big.requested.connect(func(build: Callable) -> void: sent.append(build.call(5, "ich")))
	big._go(Vector2(30, 40), "Kartenpunkt")
	assert_eq(str(sent[0]["typ"]), MobilMessage.NAVI_ZIEL)
	assert_eq(
		[float(sent[0]["x"]), float(sent[0]["z"]), str(sent[0]["name"])],
		[30.0, 40.0, "Kartenpunkt"]
	)
	assert_eq(int(MobilMessage.clear_goal(6, "ich")["loeschen"]), 1)
	big.free()
	mini.free()


func test_names_keep_clear_of_the_panels() -> void:
	var mini := Minimap.new()
	var big := NaviMap.new(mini)
	big.set_anchors_preset(Control.PRESET_TOP_LEFT)
	for screen: Vector2 in [Vector2(640, 360), Vector2(640, 400)]:
		big.size = screen
		big._legend.size = Vector2(MapLegend.WIDTH, 130)
		big._card.size = Vector2(MapGoalCard.WIDTH, 30)
		big._place_panels()
		var boxes := big._board.blocked
		assert_eq(boxes.size(), 4)
		assert_true(boxes[0].encloses(big._legend.get_rect()))
		assert_true(boxes[1].encloses(big._card.get_rect()))
		assert_true(Rect2(Vector2.ZERO, screen).encloses(boxes[1]), "Zielkarte im Bild")
		assert_false(boxes[0].intersects(boxes[1].grow(-3.0)))
		for box: Rect2 in boxes:
			assert_false(big.free_area().intersects(box.grow(-3.0)), "Stadt bleibt frei")
		assert_eq(big._hint_box.get_rect().end, screen - Vector2(10, 10))
	big.free()
	mini.free()


func test_zoom_keeps_the_point_under_the_pointer() -> void:
	var mini := Minimap.new()
	var big := NaviMap.new(mini)
	big.set_anchors_preset(Control.PRESET_TOP_LEFT)
	big.size = Vector2(640, 360)
	var at := Vector2(500, 80)
	var before := big.world_at(at)
	big._zoom(0.5, at)
	for i: int in 60:
		big._zoom_on(1.0 / 60.0)
	assert_almost_eq(big.range_m, 300.0, 0.01)
	assert_true(big.world_at(at).distance_to(before) < 0.1)
	big.free()
	mini.free()


func test_nearest_station() -> void:
	var list := [{"x": 0, "z": 0, "name": "A"}, {"x": 50, "z": 0, "name": "B"}, "kaputt"]
	assert_eq(str(NaviMap.nearest_station(list, Vector2(40, 5))["name"]), "B")
	assert_true(NaviMap.nearest_station([], Vector2.ZERO).is_empty())


func test_home_marker_reads_apartment() -> void:
	var life := {
		"immobilien": [{"typ": "auto", "x": 1, "z": 2}, {"typ": "wohnung", "x": 30, "z": -4}]
	}
	assert_eq(HomeMarker.of(life), Vector2(30, -4))
	assert_eq(HomeMarker.of({}), Vector2.INF)
	var mini := Minimap.new()
	var state := ClientState.new()
	state.life = life
	mini.show_state(state)
	assert_eq(mini.home, Vector2(30, -4))
	mini.free()


## The picture drawn around an anchor land where every single point would be projected.
func test_picture_turns_like_every_point() -> void:
	var mid := Minimap.SIZE * 0.5
	var view := Vector2(120.0, -40.0)
	var anchor := Vector2(105.0, -52.0)
	for heading: float in [0.0, 0.7, -2.4, PI]:
		var frame := MinimapGround.placement(anchor, view, mid, heading, 0.2)
		for p: Vector2 in [Vector2(90.0, -10.0), Vector2(160.0, -75.0)]:
			var want := mid + Minimap.to_map(p, view, heading, 0.2)
			assert_true((frame * ((p - anchor) * 0.2)).distance_to(want) < 0.01)
