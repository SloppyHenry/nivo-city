extends RefCounted
## Basisklasse für Unit-Tests.
##
## Testdateien liegen in res://tests/unit/, heißen test_*.gd und beginnen mit
## [code]extends "res://tests/test_case.gd"[/code]. Jede Methode, deren Name mit
## [code]test_[/code] beginnt, wird vom Runner ausgeführt.

var _failures: PackedStringArray = []


## Wird vor jedem Test aufgerufen. Bei Bedarf überschreiben.
func before_each() -> void:
	pass


## Wird nach jedem Test aufgerufen. Bei Bedarf überschreiben.
func after_each() -> void:
	pass


func assert_true(condition: bool, message: String = "") -> void:
	if not condition:
		_failures.append("assert_true fehlgeschlagen. %s" % message)


func assert_false(condition: bool, message: String = "") -> void:
	if condition:
		_failures.append("assert_false fehlgeschlagen. %s" % message)


## Vergleicht Typ UND Wert (int 1 ist nicht gleich float 1.0).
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
