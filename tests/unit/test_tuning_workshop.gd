extends "res://tests/test_case.gd"
## Car workshop: Rust bridge, catalogue, the screen's three levels and the server desk.

const CAR := &"car_jdm_coupe"


func test_bridge_keeps_whole_numbers() -> void:
	if not TuningRules.available():
		return
	var plan := TuningRules.sanitize({"motor": 2, "lack": "#e23b4f"})
	assert_eq(typeof(plan["motor"]), TYPE_INT, "Stufen bleiben ganze Zahlen")
	assert_eq(plan["zoll"], 1, "Fehlende Felder sind Werk")
	assert_eq(plan["hoehe"], 4)
	var dearer := WorkshopCatalog.with(plan, "spoiler", "nc_heck_ducktail")
	assert_eq(TuningRules.cost(plan, dearer), 1400, "Bereinigter Plan rechnet weiter")


func test_plate_text_is_free() -> void:
	if not TuningRules.available():
		return
	var plan := TuningRules.factory()
	assert_eq(TuningRules.cost(plan, WorkshopCatalog.with(plan, "kennzeichen", "NEO 42")), 0)


func test_catalogue_offers_fitting_parts() -> void:
	var body := 2
	var subs := WorkshopCatalog.subs_of(body, CAR)
	assert_true("spoiler" in subs)
	var spoilers := WorkshopCatalog.choices("spoiler", CAR)
	assert_eq(spoilers[0]["wert"], "", "Erste Wahl ist Serie")
	assert_true(spoilers.size() > 4)
	assert_eq(WorkshopCatalog.part_name("nc_heck_schwanenhals"), "Schwanenhals")
	assert_eq(WorkshopCatalog.part_name("part_spoiler_gt_cyan"), "GT Cyan")


func test_every_sub_has_a_view() -> void:
	for field: String in WorkshopCatalog.SUBS:
		var view: int = WorkshopCatalog.SUBS[field][2]
		assert_true(WorkshopStage.VIEWS.has(view), field)


func test_plates_sit_on_the_plate_nodes() -> void:
	var car := PlayerCar.new()
	var lots: Array[Rect2] = []
	car.setup(NeonPalette.NEON_PINK, lots, 100.0)
	for node: String in ["Plate_Front", "Plate_Rear"]:
		var holder := car.parts.scene.find_child(node, true, false)
		assert_true(holder != null, node)
		assert_true(
			holder.get_child_count() > 0 and holder.get_child(0) is Label3D, "text on %s" % node
		)
	car.free()


func test_screen_walks_three_levels() -> void:
	var ui := WorkshopUi.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(ui)
	ui.open({}, {}, Color.RED, 10000)
	assert_eq(ui.view_state()["phase"], WorkshopUi.Phase.AUTO)
	ui.enter()
	ui.step_carousel(2)
	ui.enter()
	var state := ui.view_state()
	assert_eq(state["phase"], WorkshopUi.Phase.UNTER)
	assert_eq(state["titel"], "Karosserie")
	ui.pick(1)
	assert_eq(ui.changes().size(), 1, "Eine offene Änderung")
	ui.back()
	ui.back()
	assert_eq(ui.changes().size(), 0, "Zur Fahrzeugwahl verwirft ungekaufte Teile")
	ui.queue_free()


func test_low_height_needs_coilovers() -> void:
	var ui := WorkshopUi.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(ui)
	ui.open({}, {}, Color.RED, 0)
	ui.enter()
	ui.step_carousel(6)
	ui.enter()
	ui.step_carousel(1)
	ui.pick(0)
	assert_eq(int(ui.view_state()["plan"]["hoehe"]), 2, "Ohne Gewinde nur bis -20 mm")
	ui.queue_free()


## Every car for sale has a name, a model, its own parts for every slot it offers and a
## readable, unique name for each of them.
func test_cars_for_sale_are_complete() -> void:
	if not TuningRules.available():
		return
	var cars := TuningRules.cars()
	assert_eq(cars.size(), 18)
	assert_eq(str(cars[0][0]), String(VehicleModels.PLAYER_TYPE), "first car is free")
	for entry: Array in cars:
		var typ := StringName(str(entry[0]))
		assert_true(WorkshopCars.NAMES.has(String(typ)), "name of %s" % typ)
		assert_true(VehicleModels.model(typ) != null, "model of %s" % typ)
		for field: String in ["haube", "kotfluegel", "ruecklicht", "kofferraum", "felge"]:
			var names := {}
			for choice: Dictionary in WorkshopCatalog.choices(field, typ):
				names[choice["name"]] = true
			# The bulli has its engine in the back: no hood to change.
			if field != "haube" or typ != &"car_retro_bulli":
				assert_true(names.size() >= 2, "%s for %s" % [field, typ])
			assert_eq(names.size(), WorkshopCatalog.choices(field, typ).size(), "unique " + field)


func test_every_offered_part_is_allowed() -> void:
	if not TuningRules.available():
		return
	for entry: Array in TuningRules.cars():
		var typ := StringName(str(entry[0]))
		for field: String in CarParts.SLOTS + ["felge"]:
			for id: String in CarParts.parts_for(typ, [field] as Array[String]):
				var plan := TuningRules.sanitize({"modell": String(typ), field: id})
				assert_eq(TuningRules.problem(plan), "", id)
				assert_true(TuningRules.cost(TuningRules.factory(), plan) > 0, "price of " + id)


## Another car: the first Enter asks, the second one buys; owned cars come out at once.
func test_screen_buys_and_swaps_cars() -> void:
	if not TuningRules.available():
		return
	var ui := WorkshopUi.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(ui)
	var wishes: Array[Dictionary] = []
	ui.buy_requested.connect(func(plan: Dictionary) -> void: wishes.append(plan))
	ui.open({}, {"car_roadster": {"spoiler": "nc_heck_ducktail"}}, Color.RED, 9500)
	ui.step_carousel(1)
	assert_eq(ui.view_state()["typ"], &"car_roadster", "own cars come first")
	ui.enter()
	assert_eq(wishes.size(), 1, "an owned car needs no second Enter")
	assert_eq(str(wishes[0]["spoiler"]), "nc_heck_ducktail", "with its build")
	ui.step_carousel(1)
	assert_eq(ui.view_state()["typ"], &"car_micro_city", "then the cheapest one for sale")
	assert_eq(int(ui.changes()[0][1]), 9000)
	ui.enter()
	assert_eq(wishes.size(), 1, "first Enter only asks")
	ui.enter()
	assert_eq(wishes.size(), 2)
	ui.step_carousel(1)
	ui.enter()
	ui.enter()
	assert_eq(wishes.size(), 2, "too expensive")
	ui.queue_free()


## The server books the price, keeps the old car in the garage and remembers it all.
func test_desk_sells_a_car_and_keeps_the_old_one() -> void:
	if not TuningRules.available():
		return
	var core := ServerCore.new()
	var player := PlayerRecord.new("p1")
	player.leben = {"fahrzeuge": [{"typ": "eauto", "modell": "car_jdm_coupe"}]}
	player.car = TuningRules.sanitize({"spoiler": "nc_heck_ducktail"})
	player.wallet.cash = 10000
	var wish := {"modell": "car_micro_city"}
	TuningDesk.answer(core, TuningMessage.tune(1, "p1", {"modell": "car_neon_coupe"}), player)
	assert_eq(TuningRules.car_type(player.car), VehicleModels.PLAYER_TYPE, "too expensive")
	TuningDesk.answer(core, TuningMessage.tune(2, "p1", wish), player)
	assert_eq(TuningRules.car_type(player.car), &"car_micro_city")
	assert_eq(player.wallet.cash, 1000)
	assert_eq(str(player.leben["fahrzeuge"][0]["modell"]), "car_micro_city")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(player.to_dict()))
	var profile := ServerSections.profile(saved["profil"])
	var old: Dictionary = profile["garage"]["car_jdm_coupe"]
	assert_eq(str(old["spoiler"]), "nc_heck_ducktail", "kept with its parts, also in a save")
	TuningDesk.answer(core, TuningMessage.tune(3, "p1", old), player)
	assert_eq(TuningRules.car_type(player.car), VehicleModels.PLAYER_TYPE)
	assert_eq(player.wallet.cash, 1000, "swapping is free")
	assert_true(player.garage.has("car_micro_city"))


## A vinyl lies over the paint of the body and of painted parts, and comes off again.
func test_vinyl_covers_painted_parts() -> void:
	var car := Node3D.new()
	var model := PlayerCarModel.new()
	model.build(car, NeonPalette.NEON_PINK)
	model.show_plan({"vinyl": 1, "haube": "nc_haube_hutze", "lack": "#e23b4f"})
	var part := model.scene.find_child("Tuning_nc_haube_hutze", true, false) as MeshInstance3D
	var paint: StandardMaterial3D = null
	for s: int in part.mesh.get_surface_count():
		var mat := part.get_surface_override_material(s) as StandardMaterial3D
		if mat != null and mat.next_pass != null:
			paint = mat
	assert_true(paint != null, "vinyl on the hood scoop")
	assert_true(paint.albedo_color.is_equal_approx(Color("#e23b4f")), "in the car's colour")
	model.show_plan({})
	assert_true(paint.next_pass == null, "vinyl off")
	assert_true(model.scene.find_child("Tuning_nc_haube_hutze", true, false) == null)
	car.free()


## A car tuned before the garage existed (its save has no type, whole numbers come as floats)
## stays as it was: same parts, nothing to pay, every part still mounts.
func test_builds_from_before_the_garage_stay_valid() -> void:
	if not TuningRules.available():
		return
	var save := (
		'{"name": "Mia", "auto": {"lack": "#22c7e8", "finish": 2.0, "vinyl": 1.0, "zoll": 3.0,'
		+ '"hoehe": 3.0, "fahrwerk": 1.0, "spoiler": "part_spoiler_gt_cyan", "kennzeichen": "OLD 1",'
		+ '"bumper_vorn": "part_bumper_f_widebody", "bumper_hinten": "nc_heckschuerze_diffusor",'
		+ '"schweller": "part_sideskirt_diffuser_neon", "dachhutze": "part_roofscoop_aero",'
		+ '"felge": "part_wheel_drift_gold", "unterboden": "#ff2fd0"}}'
	)
	var profile := ServerSections.profile(JSON.parse_string(save))
	var plan: Dictionary = profile["auto"]
	assert_false(profile.has("garage"))
	assert_eq(TuningRules.problem(plan), "")
	assert_eq(TuningRules.car_type(plan), VehicleModels.PLAYER_TYPE)
	assert_eq([plan["finish"], plan["zoll"], plan["hoehe"]], [2, 3, 3], "steps kept")
	var worth := TuningRules.cost(TuningRules.factory(), plan)
	assert_true(worth > 10000, "nothing was dropped")
	assert_eq(TuningRules.cost(plan, TuningRules.sanitize(plan)), 0)
	var car := Node3D.new()
	var model := PlayerCarModel.new()
	model.build(car, NeonPalette.NEON_PINK, TuningRules.car_type(plan))
	model.show_plan(plan)
	for slot: String in ["spoiler", "bumper_vorn", "bumper_hinten", "schweller", "dachhutze"]:
		var node := model.scene.find_child("Tuning_" + str(plan[slot]), true, false)
		assert_true(node != null, "%s is mounted" % slot)
	for wheel: Node3D in model.wheels:
		assert_true(wheel.get_node_or_null("Felge") != null, "rim on %s" % wheel.name)
	car.free()


## Other players see the car change: the parked one and the one that is driven.
func test_other_players_see_the_new_car() -> void:
	if not TuningRules.available():
		return
	var parked := RemoteParkedCars.new()
	var other := {"typ": "car_minivan", "farbe": "22c7e8", "x": 9.0, "z": 7.0, "yaw": 0.0}
	parked.set_spot("p2", {"x": 4.0, "z": 7.0, "yaw": 1.0, "fremd": other})
	assert_eq(parked.get_child_count(), 2, "own car and one taken over")
	var plan := {"modell": "car_roadster", "spoiler": "nc_heck_ducktail"}
	parked.set_plan("p2", TuningRules.sanitize(plan))
	var car: Node3D = parked.get_child(parked.get_child_count() - 1)
	var model: PlayerCarModel = car.get_meta(&"model")
	assert_eq(model.model.typ, &"car_roadster")
	assert_eq(Vector2(car.position.x, car.position.z), Vector2(4.0, 7.0), "at the same place")
	assert_true(model.scene.find_child("Tuning_nc_heck_ducktail", true, false) != null)
	assert_eq(parked._cars.size(), 2, "and only once, the other car stays")
	parked.free()
	var driver := RemotePlayer.new()
	driver.setup("p2", "Ben")
	driver.mode = PlayerModeSwitch.Mode.AUTO
	driver.car_plan = TuningRules.sanitize({})
	driver._show_car(true)
	assert_eq(driver.car_model.model.typ, VehicleModels.PLAYER_TYPE)
	driver.car_plan = TuningRules.sanitize(plan)
	driver._show_car(true)
	assert_eq(driver.car_model.model.typ, &"car_roadster")
	assert_true(driver.car_model.scene.find_child("Tuning_nc_heck_ducktail", true, false) != null)
	driver.free()


## Every car shown in the workshop builds a new model: the old one has to go.
func test_a_car_that_is_gone_leaves_nothing_behind() -> void:
	var car := Node3D.new()
	var model := PlayerCarModel.new()
	model.build(car, Color.RED, &"car_micro_city")
	model.show_plan({"modell": "car_micro_city", "vinyl": 1, "spoiler": "nc_dach_finnen"})
	var kept: Array[WeakRef] = [weakref(model), weakref(model.look)]
	car.free()
	model = null
	for ref: WeakRef in kept:
		assert_true(ref.get_ref() == null, "freed with its car")
