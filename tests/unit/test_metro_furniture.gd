extends "res://tests/test_case.gd"
## The board over a platform lists the trains that leave from that side, with their waits.


func test_rows_name_the_last_station_and_the_wait() -> void:
	var line := MetroLayout.Line.new()
	line.name = "U1"
	line.calls = PackedFloat64Array([7.0, 1.0, 9.0, 7.0, -1.0, 8.0, 6.0, 1.0, 9.0])
	var waits := [PackedFloat64Array([61.0, 0.0, 5.0])]
	var names := {8: "Hafen", 9: "Zoo"}
	var right := MetroFurniture.rows([line], waits, 7, 1.0, names)
	assert_eq(right, PackedStringArray(["U1 → Zoo   2 min"]), "right side")
	var left := MetroFurniture.rows([line], waits, 7, -1.0, names)
	assert_eq(left, PackedStringArray(["U1 → Hafen   jetzt"]), "left side")
