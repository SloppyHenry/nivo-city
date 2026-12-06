extends RefCounted
## Base class for unit tests.
##
## Test files live in res://tests/unit/, are named test_*.gd and start with
## [code]extends "res://tests/test_case.gd"[/code]. Every method whose name starts with
## [code]test_[/code] is run by the runner.

var _failures: PackedStringArray = []


## Called before every test. Override if needed.
func before_each() -> void:
	pass


## Called after every test. Override if needed.
func after_each() -> void:
	pass


func assert_true(condition: bool, message: String = "") -> void:
	if not condition:
		_failures.append("assert_true fehlgeschlagen. %s" % message)


func assert_false(condition: bool, message: String = "") -> void:
	if condition:
		_failures.append("assert_false fehlgeschlagen. %s" % message)


## Compares type AND value (int 1 is not equal to float 1.0).
func assert_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	if typeof(actual) != typeof(expected) or actual != expected:
		_failures.append(
			"assert_eq: erwartet <%s>, erhalten <%s>. %s" % [expected, actual, message]
		)


func assert_almost_eq(
	actual: float, expected: float, tolerance: float = 0.0001, message: String = ""
) -> void:
	if absf(actual - expected) > tolerance:
		var text: String = "assert_almost_eq: erwartet %f ± %f, erhalten %f. %s"
		_failures.append(text % [expected, tolerance, actual, message])


func get_failures() -> PackedStringArray:
	return _failures


func clear_failures() -> void:
	_failures.clear()
