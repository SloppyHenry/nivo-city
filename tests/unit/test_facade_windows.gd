extends "res://tests/test_case.gd"
## Table of the facade windows: every house with apartments has a line, and its units get the
## windows that belong to them.

const NATIVE := &"FacadeNative"
const TABLE := "res://resources/interiors/fenster.json"
const UNITS := "res://resources/interiors/einheiten.json"
const HOUSE := "stadtbauten/altbau_eck"


func _windows(table: Dictionary, unit: String) -> Array:
	return ClassDB.class_call_static(NATIVE, &"unit_windows", JSON.stringify(table[HOUSE]), 1, unit)


func test_every_house_with_apartments_is_in_the_table() -> void:
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TABLE))
	var units: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(UNITS))
	assert_false(units.is_empty(), "houses")
	for model: String in units:
		assert_true(table.has(model), model)
	assert_eq(table.size(), units.size())


func test_a_unit_gets_its_own_windows() -> void:
	if not ClassDB.class_exists(NATIVE):
		return
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TABLE))
	var windows := _windows(table, "vorn0")
	assert_true(windows.size() >= 2, "windows")
	for w: Dictionary in windows:
		assert_almost_eq((w["n"] as Vector2).length(), 1.0, 0.02)
		assert_true(float(w["width"]) > 0.25 and float(w["height"]) > 0.25, "size")
		assert_eq(w["bars"], Vector2i(1, 1), "cross like on the facade")
	assert_true(_windows(table, "gibt_es_nicht").is_empty(), "unknown unit")
