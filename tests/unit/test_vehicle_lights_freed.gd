extends "res://tests/test_case.gd"
## Entfernte Autos (Weltstart, Übernahme durch Spieler) stören die Scheinwerfer nicht.


func _lights() -> VehicleLights:
	var lights := VehicleLights.new()
	lights._assigned = [null]
	lights._next = [null]
	lights._switching = [false] as Array[bool]
	return lights


func test_switching_to_a_removed_car() -> void:
	var lights := _lights()
	var spot := SpotLight3D.new()
	var gone := Vehicle.new()
	lights._next[0] = gone
	lights._switching[0] = true
	gone.free()
	lights._fade_spot(spot, 0, 1.0)
	assert_false(lights._switching[0])
	assert_eq(typeof(lights._assigned[0]), TYPE_NIL)
	assert_false(spot.visible)
	spot.free()
	lights.free()


func test_assigned_car_disappears() -> void:
	var lights := _lights()
	var spot := SpotLight3D.new()
	var gone := Vehicle.new()
	lights._assigned[0] = gone
	gone.free()
	lights._fade_spot(spot, 0, 0.1)
	assert_eq(typeof(lights._assigned[0]), TYPE_NIL)
	assert_false(spot.visible)
	spot.free()
	lights.free()
