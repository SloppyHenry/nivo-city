extends "res://tests/test_case.gd"
## Tests rund um build (zusammengelegt aus 3 Dateien).

# --- build_core ----------------------------------------------------
# Tile assignment, history, map state, far stage rule, street point.


func _placement(x: float, z: float) -> GlbPlacement:
	var p := GlbPlacement.new()
	p.transform = Transform3D(Basis.IDENTITY, Vector3(x, 0.0, z))
	return p


func test_tile_of_handles_negative_and_edges() -> void:
	assert_eq(BuildTiles.tile_of(Vector2(0.0, 0.0)), Vector2i(0, 0))
	assert_eq(BuildTiles.tile_of(Vector2(127.9, 127.9)), Vector2i(0, 0))
	assert_eq(BuildTiles.tile_of(Vector2(128.0, 0.0)), Vector2i(1, 0))
	assert_eq(BuildTiles.tile_of(Vector2(-0.1, -128.1)), Vector2i(-1, -2))
	assert_eq(BuildTiles.center_of(Vector2i(-1, 0)), Vector2(-64.0, 64.0))


func test_group_placements_by_tile() -> void:
	var list: Array[GlbPlacement] = [
		_placement(10.0, 10.0),
		_placement(100.0, 120.0),
		_placement(130.0, 5.0),
		_placement(-5.0, 5.0)
	]
	var g := BuildTiles.group_placements(list)
	assert_eq(g.size(), 3)
	assert_eq((g[Vector2i(0, 0)] as Array).size(), 2)
	assert_eq((g[Vector2i(1, 0)] as Array).size(), 1)
	assert_eq((g[Vector2i(-1, 0)] as Array).size(), 1)


func test_far_rule_has_hysteresis() -> void:
	assert_false(FarRule.is_far(300.0, false))
	assert_false(FarRule.is_far(FarRule.ENTER_HEIGHT - 1.0, false))
	assert_true(FarRule.is_far(FarRule.ENTER_HEIGHT, false))
	assert_true(FarRule.is_far(FarRule.EXIT_HEIGHT + 1.0, true))
	assert_false(FarRule.is_far(FarRule.EXIT_HEIGHT, true))


func test_streets_rule_has_hysteresis() -> void:
	assert_false(FarRule.streets_far(100.0, false))
	assert_true(FarRule.streets_far(FarRule.STREETS_ENTER, false))
	assert_true(FarRule.streets_far(FarRule.STREETS_EXIT + 1.0, true))
	assert_false(FarRule.streets_far(FarRule.STREETS_EXIT, true))


func test_history_undo_redo_order() -> void:
	var h := BuildHistory.new()
	assert_false(h.can_undo())
	assert_eq(h.undo(), {})
	h.record("a", {"v": 0}, {"v": 1})
	h.record("b", {"v": 1}, {"v": 2})
	assert_eq(h.undo_label(), "b")
	assert_eq(h.undo(), {"v": 1})
	assert_eq(h.undo(), {"v": 0})
	assert_false(h.can_undo())
	assert_true(h.can_redo())
	assert_eq(h.redo(), {"v": 1})
	h.record("c", {"v": 1}, {"v": 9})
	assert_false(h.can_redo(), "neuer Schritt löscht Wiederholen")


func test_history_is_capped() -> void:
	var h := BuildHistory.new()
	for i: int in BuildHistory.MAX_ENTRIES + 20:
		h.record("s%d" % i, {"i": i}, {"i": i + 1})
	var n := 0
	while h.can_undo():
		h.undo()
		n += 1
	assert_eq(n, BuildHistory.MAX_ENTRIES)


func test_map_state_roundtrip_is_deep() -> void:
	var m := MapData.new()
	m.props.append({"typ": "bank", "x": 1.0, "z": 2.0, "rot": 0.0})
	var before := MapState.capture(m)
	m.props[0]["x"] = 50.0
	m.props.append({"typ": "lampe", "x": 3.0, "z": 3.0, "rot": 0.0})
	var after := MapState.capture(m)
	MapState.restore(m, before)
	assert_eq(m.props.size(), 1)
	assert_eq(float(m.props[0]["x"]), 1.0)
	MapState.restore(m, after)
	assert_eq(m.props.size(), 2)
	assert_eq(float(m.props[0]["x"]), 50.0)


func test_history_drives_map_state() -> void:
	var m := MapData.new()
	var h := BuildHistory.new()
	var before := MapState.capture(m)
	m.buildings_placed.append({"key": "a/b", "x": 0.0, "z": 0.0, "rot": 0.0})
	h.record("Haus", before, MapState.capture(m))
	MapState.restore(m, h.undo())
	assert_eq(m.buildings_placed.size(), 0)
	MapState.restore(m, h.redo())
	assert_eq(m.buildings_placed.size(), 1)


func test_nearest_street_skips_tracks() -> void:
	var m := MapData.new()
	m.nodes.assign(
		[{"id": 0, "x": 0.0, "z": 0.0, "y": 0.0}, {"id": 1, "x": 100.0, "z": 0.0, "y": 0.0}]
	)
	(
		m
		. segments
		. assign(
			[
				{"id": 0, "a": 0, "b": 1, "class": "GRID", "kind": "strasse", "points": []},
				{"id": 1, "a": 0, "b": 1, "class": "", "kind": "gleis", "points": []},
			]
		)
	)
	var r := MapGeometry.nearest_street(m, Vector2(40.0, 30.0))
	assert_almost_eq((r["pos"] as Vector2).x, 40.0, 0.01)
	assert_almost_eq((r["pos"] as Vector2).y, 0.0, 0.01)
	assert_eq(r["dir"], Vector2(1.0, 0.0))
	assert_eq(MapGeometry.nearest_street(MapData.new(), Vector2.ZERO), {})


func test_width_by_class() -> void:
	assert_eq(MapGeometry.width_of({"kind": "strasse", "class": "MAIN"}), 16.0)
	assert_eq(MapGeometry.width_of({"kind": "gleis", "class": ""}), 3.0)


func test_switch_rules() -> void:
	assert_eq(BuildSwitch.toggled(BuildSwitch.Mode.BAUEN), BuildSwitch.Mode.SPIELEN)
	assert_eq(BuildSwitch.toggled(BuildSwitch.Mode.SPIELEN), BuildSwitch.Mode.BAUEN)
	assert_true(BuildSwitch.play_runs(BuildSwitch.Mode.SPIELEN))
	assert_false(BuildSwitch.play_runs(BuildSwitch.Mode.BAUEN))
	assert_true(BuildSwitch.build_ui(BuildSwitch.Mode.BAUEN))
	assert_false(BuildSwitch.build_ui(BuildSwitch.Mode.SPIELEN))


func test_far_streets_per_tile() -> void:
	var m := MapData.new()
	m.nodes.assign(
		[{"id": 0, "x": 10.0, "z": 10.0, "y": 0.0}, {"id": 1, "x": 300.0, "z": 10.0, "y": 0.0}]
	)
	m.segments.assign([{"id": 0, "a": 0, "b": 1, "class": "MAIN", "kind": "strasse", "points": []}])
	var fs := FarStreets.new()
	# Eine gerade Kante: Mittelpunkt in Kachel (1, 0); Asphalt, 2 Kanten, Mittellinie = 4 Streifen.
	assert_eq(fs.build(m), 1)
	assert_eq(fs.triangle_count, 8)
	fs.free()


func test_far_streets_normals_and_colors() -> void:
	var n := FarStreets.normals(PackedVector2Array([Vector2(0, 0), Vector2(10, 0)]))
	assert_eq(n[0], Vector2(0, 1))
	assert_eq(n.size(), 2)
	assert_eq(FarStreets.colors_of({"kind": "gleis"})[1], NeonPalette.NEON_ORANGE)


# --- build_counters ------------------------------------------------
# Tests for the build counters: build_usec_last/build_usec_max of the builders
# that work in _process (QuarterBatchNode).

const QuarterBatchScript := preload("res://src/world/voxel/quarter_batch.gd")


func test_counters_start_at_zero() -> void:
	for script: GDScript in _scripts():
		var node: Node = script.new()
		assert_eq(node.get("build_usec_last"), 0)
		assert_eq(node.get("build_usec_max"), 0)


func test_record_build_updates_last_and_max() -> void:
	for script: GDScript in _scripts():
		var node: Object = script.new()
		node.call("_record_build", 500)
		assert_eq(node.get("build_usec_last"), 500)
		assert_eq(node.get("build_usec_max"), 500)
		node.call("_record_build", 200)
		assert_eq(node.get("build_usec_last"), 200)
		assert_eq(node.get("build_usec_max"), 500)
		node.call("_record_build", 900)
		assert_eq(node.get("build_usec_last"), 900)
		assert_eq(node.get("build_usec_max"), 900)


func _scripts() -> Array[GDScript]:
	return [QuarterBatchScript]


# --- build_pad -----------------------------------------------------
# Pure functions of the gamepad path (dead zone, tool cycle).


func test_deadzone_ignores_small_values() -> void:
	assert_eq(BuildPad.axis_value(0.0), 0.0)
	assert_eq(BuildPad.axis_value(0.19), 0.0)
	assert_eq(BuildPad.axis_value(-0.2), 0.0)


func test_deadzone_scales_remainder() -> void:
	assert_almost_eq(BuildPad.axis_value(1.0), 1.0)
	assert_almost_eq(BuildPad.axis_value(-1.0), -1.0)
	assert_almost_eq(BuildPad.axis_value(0.6), 0.5)
	assert_almost_eq(BuildPad.axis_value(-0.6), -0.5)


func test_tool_cycle_uses_dock_order() -> void:
	var disabled := {}
	assert_eq(BuildPad.next_tool(&"select", 1, disabled), &"street")
	assert_eq(BuildPad.next_tool(&"street", -1, disabled), &"select")
	assert_eq(BuildPad.next_tool(&"demolish", 1, disabled), &"select")


func test_tool_cycle_skips_disabled() -> void:
	var disabled := {&"street": true, &"house": true, &"district": true}
	assert_eq(BuildPad.next_tool(&"select", 1, disabled), &"green")
	assert_eq(BuildPad.next_tool(&"select", -1, disabled), &"demolish")


func test_to_window_keeps_viewport_position_headless() -> void:
	var p := Vector2(320.0, 180.0)
	assert_eq(PadMath.to_window(p, Vector2(640.0, 360.0)), p)
	assert_eq(PadMath.to_window(p, Vector2.ZERO), p)
