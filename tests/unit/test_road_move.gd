extends "res://tests/test_case.gd"
## B8: Wegearten zeichnen und Knoten verschieben (reine Kartendaten).


## Kreuzung bei (0,0) mit zwei Armen: nach Westen und Osten.
func _map() -> MapData:
	var m := MapData.new()
	m.map_name = "Test"
	RoadEdit.add_polyline(m, PackedVector2Array([Vector2(-100, 0), Vector2.ZERO]), "GRID")
	RoadEdit.add_polyline(m, PackedVector2Array([Vector2.ZERO, Vector2(100, 0)]), "GRID")
	return m


func _move(m: MapData, from: Vector2, to: Vector2) -> Dictionary:
	var id := RoadMove.pick(m, from, 3.0)
	var target := RoadMove.snap(m, id, to, 3.0)
	return RoadMove.apply(m, id, target, RoadMove.evaluate(m, id, target["pos"]))


func test_path_classes_are_parkways() -> void:
	var m := _map()
	for cls: String in ["FOOTPATH", "GRAVEL", "FOREST"]:
		var z := 50.0 + 20.0 * m.segments.size()
		RoadEdit.add_polyline(m, PackedVector2Array([Vector2(0, z), Vector2(40, z)]), cls)
		assert_eq(str(m.segments[-1]["kind"]), "parkweg", cls)
	var id := int(m.segments[-1]["id"])
	RoadEdit.set_class(m, id, "RAMP")
	assert_eq(str(RoadEdit.segment_by_id(m, id)["kind"]), "strasse")
	assert_true(MapValidator.validate(MapCodec.to_dict(m)).is_empty())


func test_every_type_builds_a_plan() -> void:
	for t: Array in RoadRules.TYPES:
		var m := _map()
		var line := PackedVector2Array([Vector2(0, 40), Vector2(200, 40)])
		RoadEdit.add_polyline(m, line, str(t[0]))
		var plan := MapPlan.to_plan(m, GroundHeight.new())
		assert_false(RoadSurfaces.build_plan(plan, GroundHeight.new()).is_empty(), str(t[0]))


func test_move_node_takes_arms_along() -> void:
	var m := _map()
	var res := _move(m, Vector2.ZERO, Vector2(0, 30))
	assert_false(res.is_empty())
	assert_true(RoadEdit.node_at(m, Vector2(0, 30)) >= 0)
	assert_eq(RoadEdit.node_at(m, Vector2.ZERO), -1)
	assert_eq(m.segments.size(), 2)
	assert_true(MapValidator.validate(MapCodec.to_dict(m)).is_empty())


func test_curve_deforms_to_fixed_end() -> void:
	var line := PackedVector2Array([Vector2.ZERO, Vector2(50, 0), Vector2(100, 0)])
	var out := RoadMove.reshape(line, true, Vector2(0, 20))
	assert_eq(out[0], Vector2(0, 20))
	assert_eq(out[1], Vector2(50, 10))
	assert_eq(out[2], Vector2(100, 0))


func test_drop_on_node_merges() -> void:
	var m := _map()
	_move(m, Vector2(100, 0), Vector2(-100, 0.5))
	assert_eq(m.segments.size(), 2)
	assert_eq(m.nodes.size(), 2)


func test_drop_on_street_splits_it() -> void:
	var m := _map()
	RoadEdit.add_polyline(m, PackedVector2Array([Vector2(-50, 60), Vector2(50, 60)]), "GRID")
	_move(m, Vector2(100, 0), Vector2(0, 59))
	assert_eq(m.segments.size(), 4)
	var n := RoadEdit.node_at(m, Vector2(0, 60))
	assert_eq(RoadMove.segments_at(m, n).size(), 3)


func test_too_short_is_invalid_and_tracks_stay() -> void:
	var m := _map()
	var id := RoadMove.pick(m, Vector2(100, 0), 3.0)
	assert_false(RoadMove.evaluate(m, id, Vector2(3, 0))["valid"])
	m.segments[1]["kind"] = "gleis"
	assert_eq(RoadMove.pick(m, Vector2(100, 0), 3.0), -1)
