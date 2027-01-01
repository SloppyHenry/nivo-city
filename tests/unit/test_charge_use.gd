extends "res://tests/test_case.gd"
## Charging stations in the world ([MobilView], [ChargeUse]).

const STATION := {"id": "s1", "name": "Ladepunkt Volt", "x": 10.0, "z": 0.0, "yaw": PI * 0.5}


func _life(x: float) -> Dictionary:
	var car := {"typ": "eauto", "abgestellt": true, "x": x, "z": 0.0, "yaw": 0.0}
	car["akku_max"] = 40000
	return {"fahrzeuge": [car]}


func test_key_charges_the_car_beside_the_station() -> void:
	assert_eq(ChargeUse.verb_at(STATION, _life(20.0), 15.0), "Auto laden")
	assert_eq(ChargeUse.verb_at(STATION, _life(60.0), 15.0), "", "the car is elsewhere")
	assert_eq(ChargeUse.verb_at(STATION, {}, 15.0), "", "no car")


func test_key_ends_the_charge_only_where_it_runs() -> void:
	var life := _life(20.0)
	life["ladung"] = {"saeule": "s1", "wh_ziel": 20000}
	assert_eq(ChargeUse.verb_at(STATION, life, 15.0), "Laden beenden")
	assert_eq(ChargeUse.target(life), 50)
	life["ladung"]["saeule"] = "s2"
	assert_eq(ChargeUse.verb_at(STATION, life, 15.0), "")


func test_station_is_street_furniture_facing_the_road() -> void:
	var spec := MobilView.specs_of([STATION])[0]
	assert_almost_eq(spec.facing.x, -1.0)
	var models := StreetFurniture.placements_of(
		[spec] as Array[StreetFurniturePlanner.FurnitureSpec]
	)
	assert_eq(models.keys(), ["props/e_ladesaeule_neon"])


func test_no_charging_station_as_mere_decoration() -> void:
	var road := StreetPlanData.Poly.new()
	road.cls = StreetPlanData.CLASS_NAMES["MAIN"]
	road.points.assign([Vector3(-900.0, 0.0, 0.0), Vector3(900.0, 0.0, 0.0)])
	var plan := StreetPlanData.new()
	plan.half_extent = 1000.0
	plan.roads.append(road)
	var none: Array[Vector3] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var got := GraphFurniturePlanner.plan(StreetGraph.build(plan), none, rng)
	assert_true(got.size() > 50, "street furniture: %d" % got.size())
	for spec: StreetFurniturePlanner.FurnitureSpec in got:
		assert_false(spec.prop == MobilView.PROP)


func test_nearest_station_in_reach() -> void:
	var view := MobilView.new()
	view.stations = [STATION]
	assert_eq(view.station_near(Vector3(11.0, 5.0, 0.0), 1.6), STATION)
	assert_true(view.station_near(Vector3(13.0, 0.0, 0.0), 1.6).is_empty())
	view.free()
