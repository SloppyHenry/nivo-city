extends "res://tests/test_case.gd"
## B6-C: Spielerstart in der Karte, Rundreise und Auswahl des Spielerautos.

const TMP := "user://karten_b6_start_test"


func before_each() -> void:
	MapLibrary.root = TMP
	MapSource.active_dir = ""
	_clear(TMP)


func after_each() -> void:
	_clear(TMP)
	MapLibrary.root = MapStore.USER_ROOT


func _clear(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for sub: String in DirAccess.get_directories_at(dir):
		_clear(dir.path_join(sub))
	DirAccess.remove_absolute(dir)


func test_start_roundtrip_keeps_flag_and_angle() -> void:
	var m := MapTemplates.create(&"hauptachsen", 1, 7, "Startkarte")
	m.player_start = {"x": 12.5, "z": -44.0, "rot": 91.0, "gesetzt": true}
	var d := MapCodec.to_dict(m)
	assert_true(MapValidator.validate(d).is_empty(), str(MapValidator.validate(d)))
	assert_false(MapCheck.has_errors(MapCheck.run(m, 100)))
	var dir := MapLibrary.user_dir("Startkarte")
	assert_true(MapStore.save_map(m, dir))
	var loaded := MapStore.load_map(dir)
	assert_true(bool(loaded.player_start.get("gesetzt", false)))
	assert_almost_eq(float(loaded.player_start.get("x", 0.0)), 12.5, 0.001)
	assert_almost_eq(float(loaded.player_start.get("rot", 0.0)), 91.0, 0.001)


func test_history_restores_start() -> void:
	var m := MapTemplates.create(&"hauptachsen", 1, 7, "Startkarte")
	m.player_start = {"x": 0.0, "z": 0.0, "rot": 0.0}
	var before := MapState.capture(m)
	m.player_start = {"x": 8.0, "z": 8.0, "rot": 45.0, "gesetzt": true}
	var after := MapState.capture(m)
	var history := BuildHistory.new()
	history.record("Start", before, after)
	assert_true(history.can_undo())
	MapState.restore(m, history.undo())
	assert_false(bool(m.player_start.get("gesetzt", false)))
	MapState.restore(m, history.redo())
	assert_true(bool(m.player_start.get("gesetzt", false)))


func test_start_point_prefers_saved_start() -> void:
	var m := MapTemplates.create(&"hauptachsen", 1, 7, "Startkarte")
	m.player_start = {"x": 12.0, "z": -7.0, "rot": 90.0, "gesetzt": true}
	assert_eq(BuildPlayer.start_point(m, Vector2(99.0, 99.0)), Vector2(12.0, -7.0))
	m.player_start = {"x": 0.0, "z": 0.0, "rot": 0.0}
	assert_eq(BuildPlayer.start_point(m, Vector2(99.0, 99.0)), Vector2(99.0, 99.0))


func test_tool_rejects_click_without_camera() -> void:
	var m := MapTemplates.create(&"hauptachsen", 1, 7, "Startkarte")
	m.player_start = {"x": 0.0, "z": 0.0, "rot": 0.0}
	var t := PlayerStartTool.new()
	t.map = m
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = true
	t.active = true
	assert_false(t.input(mb))
	assert_false(bool(m.player_start.get("gesetzt", false)))
