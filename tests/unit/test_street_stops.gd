extends "res://tests/test_case.gd"
## Stops marked in the map editor: data round trip, the kerb side, bus shelters and taxi stands.


func _street_map() -> MapData:
	var m := MapTemplates.create(&"hauptachsen", 1, 7, "Haltekarte")
	m.stops.clear()
	return m


func test_side_follows_the_click() -> void:
	# Street along +x: a click at +z is on the right of driving towards +x.
	var right := StreetStops.make("taxi", Vector2(10, 0), Vector2(1, 0), Vector2(12, 5))
	assert_almost_eq(float(right["rot"]), 90.0, 0.01)
	var left := StreetStops.make("bus", Vector2(10, 0), Vector2(1, 0), Vector2(12, -5))
	assert_almost_eq(float(left["rot"]), -90.0, 0.01)
	assert_eq(str(left["art"]), "bus")
	var d := StreetStops.direction(left)
	assert_almost_eq(d.x, -1.0, 0.001)


func test_roundtrip_validator_and_history() -> void:
	var m := _street_map()
	var before := MapState.capture(m)
	m.stops.append({"art": "taxi", "x": 5.0, "z": 0.0, "rot": 90.0})
	var d := MapCodec.to_dict(m)
	assert_true(MapValidator.validate(d).is_empty(), str(MapValidator.validate(d)))
	assert_eq(MapCodec.from_dict(d).stops.size(), 1)
	var bad := d.duplicate(true)
	bad["haltepunkte"] = [{"art": "rakete", "x": 0.0, "z": 0.0, "rot": 0.0}]
	assert_false(MapValidator.validate(bad).is_empty(), "unknown kinds are refused")
	MapState.restore(m, before)
	assert_true(m.stops.is_empty(), "undo takes the stop away")


func test_marked_stops_reach_graph_and_taxi_stands() -> void:
	var m := _street_map()
	var s := MapGeometry.nearest_street(m, Vector2(40, 30))
	var on: Vector2 = s["pos"]
	m.stops.append(StreetStops.make("taxi", on, s["dir"], on + Vector2(3, 3)))
	m.stops.append(StreetStops.make("bus", on, s["dir"], on - Vector2(3, 3)))
	var plan := MapPlan.to_plan(m, null)
	var graph := StreetGraph.build(plan)
	assert_eq(graph.stops.size(), 2)
	assert_true(StreetStops.has_bus(graph))
	var specs := StreetStops.bus_specs(graph, 1.5, 0.0)
	assert_eq(specs.size(), 1, "one shelter")
	var at := Vector2(specs[0].position.x, specs[0].position.z)
	assert_true(at.distance_to(on) > 3.0, "on the sidewalk, not the road")
	var net := MobilNet.of(graph)
	if net == null:
		return  # without the native library
	var stands := net.taxi_stands()
	assert_eq(stands.size(), 1, "the marked stand replaces the automatic ones")
	var first: Dictionary = (stands[0] as Dictionary)["plaetze"][0]
	assert_true(Vector2(float(first["x"]), float(first["z"])).distance_to(on) < 20.0)


func test_random_bus_stops_give_way_to_marked_ones() -> void:
	var m := _street_map()
	var plan := MapPlan.to_plan(m, null)
	var graph := StreetGraph.build(plan)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var none: Array[Vector3] = []
	var random := _count_bus(GraphFurniturePlanner.plan(graph, none, rng))
	var s := MapGeometry.nearest_street(m, Vector2(40, 30))
	graph.stops = [StreetStops.make("bus", s["pos"], s["dir"], Vector2(40, 30))]
	rng.seed = 3
	var marked := _count_bus(GraphFurniturePlanner.plan(graph, none, rng))
	assert_eq(marked, 1, "only the marked stop (random ones were %d)" % random)


func test_tool_sets_and_removes_without_camera_is_inert() -> void:
	var t := StopTool.new()
	t.map = _street_map()
	t.active = true
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = true
	assert_false(t.input(mb))
	assert_true(t.map.stops.is_empty())


func _count_bus(specs: Array[StreetFurniturePlanner.FurnitureSpec]) -> int:
	var n := 0
	for s: StreetFurniturePlanner.FurnitureSpec in specs:
		n += int(s.prop == StreetStops.BUS_PROP)
	return n
