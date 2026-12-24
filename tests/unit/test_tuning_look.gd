extends "res://tests/test_case.gd"
## Paint, finish and vinyl of a tuned car, and choosing them in the workshop.


## Below the swatches any other colour can be mixed; the server takes and charges it.
func test_free_colour_is_mixed_and_kept() -> void:
	var ui := WorkshopUi.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(ui)
	ui.open({"lack": "#123456"}, {}, Color.RED, 5000)
	ui.enter()
	ui.enter()
	var state := ui.view_state()
	assert_eq(state["feld"], "lack")
	assert_true(state["frei"], "a colour that is no swatch shows the bars")
	ui.pick(0)
	assert_false(ui.view_state()["frei"])
	ui.pick((state["wahl"] as Array).size() - 1)
	assert_eq(str(ui.view_state()["plan"]["lack"]), WorkshopCatalog.PAINT[0], "starts from it")
	ui.mixer._move(0, 0.5)
	var plan: Dictionary = ui.view_state()["plan"]
	assert_true(Color(str(plan["lack"])).h > 0.45, "hue follows the bar")
	assert_eq(ui.changes().size(), 1)
	if TuningRules.available():
		assert_eq(TuningRules.problem(TuningRules.sanitize(plan)), "")
	ui.queue_free()


## Matt and gloss are plain paint; the other finishes add one pass, also with a vinyl.
func test_finishes_share_one_pass() -> void:
	assert_eq(WorkshopCatalog.FINISH.size(), CarLook.FINISH_ROUGH.size())
	assert_eq(WorkshopCatalog.FINISH.size(), CarLook.FINISH_METAL.size())
	var car := Node3D.new()
	var model := PlayerCarModel.new()
	model.build(car, NeonPalette.NEON_PINK)
	var paint: StandardMaterial3D = model.look._paint[0]
	for finish: int in WorkshopCatalog.FINISH.size():
		model.show_plan({"finish": finish})
		assert_eq(paint.next_pass != null, finish >= CarVinyl.COATS, "pass of %d" % finish)
		model.show_plan({"finish": finish, "vinyl": 1})
		assert_true(paint.next_pass != null and paint.next_pass.next_pass == null, "only one")
	model.show_plan({})
	assert_true(paint.next_pass == null, "a car without tuning costs nothing")
	car.free()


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
