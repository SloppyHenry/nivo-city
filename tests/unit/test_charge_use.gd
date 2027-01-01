extends "res://tests/test_case.gd"
## Charging stations in the world ([MobilView], [ChargeUse]).

const STATION := {"id": "s1", "name": "Ladepunkt Volt", "x": 10.0, "z": 0.0, "yaw": PI * 0.5}
const MAPS := "res://resources/karten"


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


func test_station_of_somebody_else_is_taken_and_has_a_cable() -> void:
	var view := MobilView.new()
	var spot := {"x": 7.0, "z": 0.0, "yaw": 0.0, "laedt": "s1"}
	view._add_label(STATION, Vector3(10.0, 0.0, 0.0))
	view.set_car("guest", spot)
	assert_true(view.is_taken("s1"))
	assert_true((view._labels["s1"][0] as Label3D).text.ends_with("belegt"))
	assert_eq(view._cables._cables.size(), 1, "cable")
	view.set_car("guest", {"x": 7.0, "z": 0.0, "yaw": 0.0})
	assert_false(view.is_taken("s1"))
	assert_eq(view._cables._cables.size(), 0, "unplugged")
	view.set_car(MobilView.OWN, spot)
	assert_false(view.is_taken("s1"), "the own car takes it from nobody")
	view._cables.free()
	view.free()


func test_cable_runs_from_the_post_to_the_side_of_the_car() -> void:
	var spot := {"x": 7.0, "z": 0.0, "yaw": 0.0}
	var ends := ChargeCables.ends_of(STATION, spot, 2.0, 2.1)
	assert_true(ends[0].distance_to(Vector3(9.8, 2.85, 0.0)) < 0.01, str(ends[0]))
	assert_almost_eq(ends[1].x, 7.0 + ChargeCables.HALF_WIDTH, 0.01, "the near side")
	var line := ChargeCables.hang(ends[0], ends[1], 2.0, 2.1)
	assert_true(line[0].distance_to(ends[0]) < 0.001)
	assert_true(line[line.size() - 1].distance_to(ends[1]) < 0.001)
	for p: Vector3 in line:
		assert_true(p.y > 2.0, "above the ground")
	assert_true(ChargeCables.tube(line).get_aabb().size.x > 1.5)


func test_every_charging_post_of_every_map_charges() -> void:
	if not MobilNet.available():
		return
	var before := MapSource.active_dir
	for dir: String in DirAccess.get_directories_at(MAPS):
		if not FileAccess.file_exists("%s/%s/karte.json" % [MAPS, dir]):
			continue
		MapSource.active_dir = "%s/%s" % [MAPS, dir]
		_check_map(dir)
	MapSource.active_dir = before


func _check_map(dir: String) -> void:
	var plan := StreetPlanData.load_file(MapSource.LEGACY_PLAN, GroundHeight.new())
	var houses := CityBuildings.plan_all(MapSource.LEGACY_PLAN, true, true)
	var net := MobilNet.of(StreetGraph.build(plan), houses, plan, MobilNet.map_objects())
	var stations := net.stations()
	assert_true(stations.size() > 0, "%s has stations" % dir)
	var placed: Array = MobilNet.map_objects() + MapSource.placed_buildings(MapSource.LEGACY_PLAN)
	for o: Dictionary in placed:
		if str(o["key"]).contains("ladesaeule") or str(o["key"]).contains("ev_hub"):
			var at := Vector2(float(o["x"]), float(o["z"]))
			var near := stations.filter(
				func(s: Dictionary) -> bool:
					return s["gesetzt"] and at.distance_to(Vector2(s["x"], s["z"])) < 14.0
			)
			assert_true(near.size() > 0, "%s: %s at %s charges" % [dir, o["key"], at])
	for s: Dictionary in stations:
		if s["gesetzt"]:
			continue
		var ahead := Vector2(0.0, -1.0).rotated(-float(s["yaw"]))
		var front := Vector2(s["x"], s["z"]) + ahead
		for house: GlbPlacement in houses:
			var inside := Geometry2D.is_point_in_polygon(front, house.footprint)
			assert_false(inside, "%s: %s stands free" % [dir, s["name"]])
