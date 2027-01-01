extends "res://tests/test_case.gd"
## Tests for the player car's model type and its driver's view.


func _car(typ: StringName = VehicleModels.PLAYER_TYPE) -> PlayerCar:
	var car := PlayerCar.new()
	var lots: Array[Rect2] = []
	car.setup(NeonPalette.NEON_CYAN, lots, 100.0, typ)
	return car


## A taken-over car keeps its type instead of turning into the tuned player car.
func test_keeps_vehicle_type() -> void:
	var car := _car(&"car_city_compact")
	assert_eq(car.model.typ, &"car_city_compact", "Typ des übernommenen Autos")
	car.free()


## Without a type (or an unknown one) the tuned player car is used.
func test_unknown_type_falls_back() -> void:
	var car := _car(&"")
	assert_eq(car.model.typ, VehicleModels.PLAYER_TYPE, "leerer Typ -> getunt")
	car.free()


## Every car type knows its steering wheel, so the driver's view has an eye.
func test_every_type_has_steering_wheel() -> void:
	var types: Array[StringName] = VehicleModels.AI_TYPES.duplicate()
	types.append(VehicleModels.PLAYER_TYPE)
	for typ: StringName in types:
		var m := VehicleModels.model(typ)
		assert_true(m.lenkrad_m != Vector3.INF, "%s hat ein Lenkrad" % typ)


## Driver's view: camera on the seat behind the wheel, looking ahead; back outside
## it is behind the car again.
func test_inside_view_sits_behind_wheel() -> void:
	var car := _car(&"car_city_suv")
	car.place(Vector2.ZERO, 0.0)
	car.set_inside(true)
	var eye := car.eye_local()
	assert_almost_eq(car.camera.position.x, eye.x, 0.001, "Sitz seitlich")
	assert_true(eye.z < car.model.lenkrad_m.z, "Auge hinter dem Lenkrad")
	var look := -car.camera.transform.basis.z
	assert_true(look.z > 0.9, "Blick nach vorn (+z)")
	car.set_inside(false)
	assert_true(car.camera.position.z < -5.0, "Außen: Kamera hinter dem Auto")
	car.free()


## Open cars have a low windscreen: the eye moves up to it and stays below its frame.
func test_eye_looks_through_a_low_windscreen() -> void:
	for typ: StringName in [&"car_convertible", &"car_roadster"]:
		var car := _car(typ)
		var behind := car.model.lenkrad_m.z - car.eye_local().z
		assert_true(behind > 0.05 and behind < 0.2, "%s: %.2f m behind the wheel" % [typ, behind])
		car.free()


## Lights on the boot lid open with it; those of the body stay.
func test_lights_on_the_boot_lid_move_with_it() -> void:
	for typ: StringName in [&"car_jdm_coupe", &"emg_police_patrol", &"util_pickup_truck"]:
		var car := Node3D.new()
		var model := PlayerCarModel.new()
		model.build(car, Color.WHITE, typ)
		var lid: Node3D = null
		for name: String in WorkshopStage.LIDS:
			if lid == null:
				lid = model.scene.find_child(name, true, false) as Node3D
		assert_true(lid != null, "%s has a lid" % typ)
		var groups := {"brake": model.brake_lights, "left": model._blink_l, "right": model._blink_r}
		for kind: String in groups:
			var parts: Array = groups[kind]
			var on_lid := parts.filter(func(p: Node3D) -> bool: return lid.is_ancestor_of(p))
			assert_eq(on_lid.size(), 1, "%s %s on the lid" % [typ, kind])
			assert_eq(parts.size(), 2, "%s %s in all" % [typ, kind])
		car.free()
