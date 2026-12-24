extends "res://tests/test_case.gd"
## Both cinema buildings: house light, doors and seats of the large one, the yard of the
## drive-in ([YardModels]) with its floors, solid parts and bays.

const LUMO := "freizeit/xxl_kino"
const YARD := "freizeit/autokino"


func after_each() -> void:
	YardModels.use([])


func _yard(at := Vector2(100.0, 50.0), rot: float = 90.0) -> GlbPlacement:
	var entry := {"key": YARD, "x": at.x, "z": at.y, "rot": rot}
	return BuildingOverrides.to_placement(entry, BuildingAssets.rect(YARD))


func _model() -> InteriorModel:
	var catalog := InteriorCatalog.load_file()
	var scene := load(BuildingAssets.path(LUMO)) as PackedScene
	return InteriorModel.from_scene(LUMO, scene, catalog.entry(LUMO))


func test_the_large_cinema_is_one_house_with_two_floors() -> void:
	var catalog := InteriorCatalog.load_file()
	assert_true(catalog.has(LUMO))
	var m := _model()
	assert_eq(m.floors, 1)
	assert_eq(m.stair_levels(), 2)
	var names := m.leaves.map(func(d: Dictionary) -> String: return d["name"])
	for leaf: String in ["tuer_saal_2_l", "tuer_saal_5_r", "tuer_wc_damen", "kabine_85_6"]:
		assert_true(names.has("xxl_kino_" + leaf), leaf)
	for d: Dictionary in m.leaves:
		assert_eq(
			d.get("zu", false),
			not ("tuer_" in d["name"] or "kabine" in d["name"]) or "aufzug" in d["name"],
			d["name"]
		)


func test_every_hall_has_a_light_of_its_own() -> void:
	var m := _model()
	var lamps := {}
	for g: Dictionary in m.pieces:
		if int(g["saal"]) > 0:
			lamps[int(g["saal"])] = true
			assert_true("leuchte" in str(g["teil"]), str(g["teil"]))
	assert_eq(lamps.size(), 5)
	var lights := {}
	for l: Dictionary in m.floor_data(0, false)["lichter"]:
		lights[int(l.get("saal", 0))] = true
	for hall: int in 6:
		assert_true(lights.has(hall), "Licht für Saal %d" % hall)


func test_lights_below_a_hall_stay_small() -> void:
	for l: Dictionary in _model().floor_data(0, false)["lichter"]:
		var pos: Vector3 = l["pos"]
		if pos.z > 15.0 and pos.z < 24.0 and pos.y < 3.0 and pos.x < -2.0:
			assert_eq(l["weite"], HallLights.REACH_MIN, str(pos))


func test_the_house_light_follows_the_film() -> void:
	assert_eq(CinemaLight.number_of("saal_3_paerchen"), 3)
	assert_eq(CinemaLight.number_of("autokino"), 0)
	assert_eq(CinemaLight.wanted_for({}), 1.0)
	assert_eq(CinemaLight.wanted_for({"film": {"video": "a"}, "laeuft": true}), 0.0)
	assert_eq(CinemaLight.wanted_for({"film": {"video": "a"}}), CinemaLight.PAUSED)


func test_only_the_hall_one_is_in_is_lit() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	assert_eq(_hall_light(3), 0.0)
	assert_eq(_hall_light(0), 2.0)
	HallLights.follow(tree, 3, HallLights.ENTER)
	assert_almost_eq(_hall_light(3), 2.0, 0.001)
	assert_eq(_hall_light(0), 0.0)
	HallLights.dim(tree, 3, 0.5)
	assert_almost_eq(_hall_light(3), 1.0, 0.001)
	HallLights.dim(tree, 3, 1.0)
	HallLights.follow(tree, 0, HallLights.ENTER)
	assert_eq(_hall_light(3), 0.0)
	assert_eq(_hall_light(0), 2.0)


## Energy of a light of strength 2 in hall [param hall] as it is lit now.
func _hall_light(hall: int) -> float:
	var light := OmniLight3D.new()
	light.light_energy = 2.0
	HallLights.join(light, {HallLights.FIELD: hall})
	var energy := light.light_energy
	light.free()
	return energy


func test_the_forecourt_is_paved_and_keeps_the_entrance_in_view() -> void:
	var entry := {"key": LUMO, "x": 100.0, "z": 50.0, "rot": 90.0}
	var house := BuildingOverrides.to_placement(entry, BuildingAssets.rect(LUMO))
	var courts := Forecourts.of([house] as Array[GlbPlacement])
	assert_eq(courts.size(), 1)
	var kit: Array[GlbPlacement] = []
	for at: Vector3 in [Vector3(20, 0, -4), Vector3(0, 0, -13), Vector3(20, 0, -13)]:
		var tree := GlbPlacement.new()
		tree.transform = house.transform * Transform3D(Basis(), at)
		kit.append(tree)
	var front := kit[0].transform.origin
	assert_true(Geometry2D.is_point_in_polygon(Vector2(front.x, front.z), courts[0]))
	assert_eq(
		Forecourts.keep_off(kit, [house] as Array[GlbPlacement]), [kit[2]] as Array[GlbPlacement]
	)
	assert_eq(Forecourts.keep_off(kit, [] as Array[GlbPlacement]).size(), 3)


func test_sign_and_panes_of_the_facade_glow_softly() -> void:
	var mesh := ArrayMesh.new()
	var arrays := (BoxMesh.new()).get_mesh_arrays()
	for label: String in ["vx_neon_ffe6b8", "vx_glaslicht_c79a66", "vx_neon_ff4fa3"]:
		var mat := StandardMaterial3D.new()
		mat.resource_name = label
		mat.emission_enabled = true
		mat.emission_energy_multiplier = 3.0
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	BuildingAssets.brighten_windows(mesh, LUMO)
	var glow := range(3).map(
		func(i: int) -> float:
			return (mesh.surface_get_material(i) as StandardMaterial3D).emission_energy_multiplier
	)
	assert_true(glow[0] < 1.0 and glow[1] < BuildingAssets.WINDOW_ENERGY, str(glow))
	assert_eq(glow[2], 3.0)


func test_people_recline_where_the_model_says_so() -> void:
	var kinds := {}
	for s: Dictionary in BuildingPlaces.seats(LUMO):
		kinds[s["art"]] = int(kinds.get(s["art"], 0)) + 1
	assert_eq(kinds.get(BuildingPlaces.RECLINED, 0), 132)
	assert_eq(kinds.get(BuildingPlaces.BED, 0), 0)
	assert_eq(kinds.get(BuildingPlaces.SEAT, 0), 847)


func test_a_yard_is_open_but_has_floors() -> void:
	var p := _yard()
	YardModels.use([p])
	var lane := p.transform * Vector3(-25.8, 0.0, 0.0)
	var terrace := p.transform * Vector3(14.0, 0.0, -25.0)
	assert_almost_eq(YardModels.height_at(lane.x, lane.z), 0.25, 0.001)
	assert_almost_eq(YardModels.height_at(terrace.x, terrace.z), 0.4, 0.001)
	assert_true(is_nan(YardModels.height_at(lane.x + 60.0, lane.z + 60.0)))
	assert_true(is_nan(YardModels.height_at(lane.x, lane.z, 12.0)))
	assert_false(FootprintGrid.from([], [p]).blocks(lane + Vector3.UP * 0.5))
	assert_true(CityLife.building_rects([p]).is_empty())


func test_cars_pass_the_lanes_and_reach_every_bay() -> void:
	var solids := SolidWorld.create()
	if solids == null:
		return
	var p := _yard()
	solids.add_placed([p])
	assert_true(solids.count() > 40, "%d Teile" % solids.count())
	var half := Vector2(1.0, 2.4)
	for z: float in range(-34, 28, 2):
		for x: float in [-25.8, 25.8]:
			assert_true(_free(solids, p, Vector2(x, z), 0.0, half), "Spur %s, %s" % [x, z])
	var sites: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://native/rust/src/parking/parking_sites.json")
	)
	var bays: Array = sites[YARD]["felder"]
	assert_eq(bays.size(), 24)
	assert_true((sites[YARD]["anlage"]["schranken"] as Array).is_empty())
	for bay: Dictionary in bays:
		var at := Vector2(bay["at"][0], bay["at"][1])
		var yaw := atan2(-float(bay["out"][0]), -float(bay["out"][1]))
		assert_true(_free(solids, p, at, yaw, half), "Platz %s" % bay["id"])


func _free(s: SolidWorld, p: GlbPlacement, at: Vector2, yaw: float, half: Vector2) -> bool:
	var w := p.transform * Vector3(at.x, 0.0, at.y)
	var turn := yaw + p.transform.basis.get_euler().y
	return s.bump(Vector3(w.x, w.z, turn), half, 0.25).is_empty()
