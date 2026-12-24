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
	ui.open({}, Color.RED, 10000)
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
	ui.open({}, Color.RED, 0)
	ui.enter()
	ui.step_carousel(6)
	ui.enter()
	ui.step_carousel(1)
	ui.pick(0)
	assert_eq(int(ui.view_state()["plan"]["hoehe"]), 2, "Ohne Gewinde nur bis -20 mm")
	ui.queue_free()
