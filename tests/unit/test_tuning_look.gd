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


## Matt is plain paint; the other finishes add one pass, also with a vinyl.
## The pass over [param mat] besides the light of the street lamps.
static func _vinyl(mat: Material) -> Material:
	return null if LampLight.is_pass(mat.next_pass) else mat.next_pass


func test_finishes_share_one_pass() -> void:
	assert_eq(WorkshopCatalog.FINISH.size(), CarLook.FINISH_ROUGH.size())
	assert_eq(WorkshopCatalog.FINISH.size(), CarLook.FINISH_METAL.size())
	var car := Node3D.new()
	var model := PlayerCarModel.new()
	model.build(car, NeonPalette.NEON_PINK)
	var paint: StandardMaterial3D = model.look._paint[0]
	for finish: int in WorkshopCatalog.FINISH.size():
		model.show_plan({"finish": finish})
		assert_eq(_vinyl(paint) != null, finish >= CarVinyl.COATS, "pass of %d" % finish)
		model.show_plan({"finish": finish, "lagen": [{"motiv": "rallye"}]})
		assert_true(_vinyl(paint) != null and _vinyl(_vinyl(paint)) == null, "only one")
	model.show_plan({})
	assert_true(_vinyl(paint) == null, "a car without tuning costs nothing")
	car.free()


## A vinyl lies over the paint of the body and of painted parts, and comes off again.
func test_vinyl_covers_painted_parts() -> void:
	var car := Node3D.new()
	var model := PlayerCarModel.new()
	model.build(car, NeonPalette.NEON_PINK)
	model.show_plan({"lagen": [{"motiv": "drache"}], "haube": "nc_haube_hutze", "lack": "#e23b4f"})
	var part := model.scene.find_child("Tuning_nc_haube_hutze", true, false) as MeshInstance3D
	var paint: StandardMaterial3D = null
	for s: int in part.mesh.get_surface_count():
		var mat := part.get_surface_override_material(s) as StandardMaterial3D
		if mat != null and _vinyl(mat) != null:
			paint = mat
	assert_true(paint != null, "vinyl on the hood scoop")
	assert_true(paint.albedo_color.is_equal_approx(Color("#e23b4f")), "in the car's colour")
	model.show_plan({})
	assert_true(_vinyl(paint) == null, "vinyl off")
	assert_true(LampLight.is_pass(paint.next_pass), "the street lamps still shine on it")
	assert_true(model.scene.find_child("Tuning_nc_haube_hutze", true, false) == null)
	car.free()


## Three layers of the build plan as fields of the workshop, and what they cost together.
func test_layers_are_chosen_one_by_one() -> void:
	if not TuningRules.available():
		return
	assert_eq(WorkshopLayers.fields({}), ["lage_1"] as Array[String])
	var plan := WorkshopCatalog.with({}, "lage_1", "drache")
	assert_eq(WorkshopLayers.fields(plan).size(), 5, "motif, its three colours, next layer")
	plan = WorkshopCatalog.with(plan, "lage_2", "zahl_42")
	plan = WorkshopCatalog.with(plan, "farbe_1_2", "#112233")
	assert_eq(plan["lagen"][0]["farben"], ["", "#112233"])
	assert_eq(TuningRules.problem(TuningRules.sanitize(plan)), "")
	var build := WorkshopBuild.new()
	build.start(TuningRules.factory())
	build.plan = TuningRules.sanitize(plan)
	assert_eq(build.price("lage_2", "zahl_42"), 250)
	assert_eq(build.price("farbe_1_1", "#445566"), 0, "the first colours come with the motif")
	assert_eq(build.changes(), [["Vinyls", 1800 + 250]])
	build.put("lage_1", "")
	assert_eq(build.value("lage_2"), "zahl_42", "an emptied layer keeps its place")
	assert_eq(TuningRules.sanitize(build.plan)["lagen"].size(), 1, "and goes with the purchase")
	build.put("lage_2", "")
	assert_eq(build.plan["lagen"], [])


## Every motif of the list ends up in the shader, and none reaches beyond the atlas.
func test_every_vinyl_can_be_drawn() -> void:
	if not TuningRules.available():
		return
	var seen := 0
	var size := CarVinyl.atlas().get_size()
	for group: Array in VinylList.groups():
		var ids := VinylList.of_group(group[0])
		assert_true(ids.size() >= 4, "group %s" % group[0])
		for id: String in ids:
			seen += 1
			assert_false(VinylList.named(VinylList.motif(id)).is_empty(), id)
			var shown := VinylList.layers({"lagen": [{"motiv": id}]})
			assert_eq(shown.size(), 1, id)
			var corner: Vector4 = shown[0].get("ecke", Vector4.ZERO)
			assert_true(corner.x + 192 <= size.x and corner.y + 104 <= size.y, id)
			for sign: Vector4 in shown[0].get("zeichen", []):
				assert_true(sign.x + sign.z <= size.x and sign.y + sign.w <= size.y, id)
	assert_true(seen >= 82 + 10 + 100 + 5)


## The list turns through its groups and opens where the layer's motif is.
func test_vinyl_list_in_the_workshop() -> void:
	if not TuningRules.available():
		return
	var ui := WorkshopUi.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(ui)
	ui.open({"lagen": [{"motiv": "koi"}]}, {}, Color.RED, 50000)
	ui.enter()
	ui.step_carousel(1)
	ui.enter()
	assert_true(ui.vinyls.list.size() > 10, "the animals")
	assert_eq(ui.view_state()["wert"], "koi")
	assert_true(int(ui.view_state()["gewaehlt"]) > 0, "opened in its group")
	ui.vinyls.turn(1)
	assert_eq(ui.view_state()["gewaehlt"], -1)
	ui.step_choice(1)
	ui.step_choice(1)
	assert_eq(ui.view_state()["wert"], ui.vinyls.list[1]["wert"])
	assert_eq(ui.changes().size(), 1)
	ui.queue_free()


## Every version of a rim on new, old and factory wheels; spinner blades go on turning.
func test_rim_versions_and_spinner() -> void:
	var car := Node3D.new()
	var model := PlayerCarModel.new()
	model.build(car, NeonPalette.NEON_PINK)
	for id: String in ["", "nc_felge_tiefbett", "nc_felge_mesh"]:
		for kind: int in WorkshopCatalog.RIM_KINDS.size():
			model.show_plan({"felge": id, "felge_art": kind, "felge_farbe": "#d6a648"})
			var rims: CarRims = model.look._rims
			var list: Dictionary = rims._factory if id.is_empty() else rims._bought
			assert_true(not list.is_empty(), "materials of " + id)
			for mat: StandardMaterial3D in list:
				var shown: Material = list[mat]["mi"].get_surface_override_material(list[mat]["s"])
				assert_eq(shown is ShaderMaterial, kind == CarRims.CHROME, "%s %d" % [id, kind])
	model.show_plan({"felge": "nc_felge_spinner"})
	var blades := model.scene.find_children("Spinner", "MeshInstance3D", true, false)
	assert_eq(blades.size(), 4, "one set per wheel")
	for i: int in 60:
		model.look.turn_rims(20.0, 0.0, 0.05)
	var before: float = (blades[0] as Node3D).rotation.x
	model.look.turn_rims(0.0, 0.0, 0.05)
	assert_true(absf((blades[0] as Node3D).rotation.x - before) > 0.1, "turns on")
	car.free()


## Bigger rims fill the tyre but never reach beyond it; sizes up to 21 inches look as before.
func test_rim_sizes_stay_inside_the_tyre() -> void:
	assert_almost_eq(CarRims.wheel_scale(21.0 / 17.0), 1.0 + 4.0 / 17.0 * 0.2, 0.0001)
	var parts := CarParts.meshes_of(CarRims.DIR + "nc_felge_mesh.glb")
	var rim: float = parts["felge"].get_aabb().end.y
	var tyre: float = parts["reifen"].get_aabb().end.y
	var last := 0.0
	for inches: int in range(16, 25):
		var size := inches / 17.0
		assert_true(rim * CarRims.rim_scale(size) < tyre * 0.96, "%d inches" % inches)
		var shown := CarRims.rim_scale(size) * CarRims.wheel_scale(size)
		assert_true(shown > last, "%d is bigger" % inches)
		last = shown


func test_only_sizes_that_fit_are_offered() -> void:
	if not TuningRules.available():
		return
	for entry: Array in TuningRules.cars():
		var typ := StringName(str(entry[0]))
		var steps := WorkshopCatalog.choices("zoll", typ).size()
		assert_true(steps >= 6 and steps <= 9, String(typ))
		var most := TuningRules.sanitize({"modell": String(typ), "zoll": steps - 1})
		assert_eq(TuningRules.problem(most), "")
		if steps < 9:
			assert_true(TuningRules.problem(most.merged({"zoll": steps}, true)) != "")


## The tow hook in front of the rear plate hides no letter: the plate stands above it.
func test_rear_plate_stands_above_the_tow_hook() -> void:
	for typ: StringName in [&"car_station_wagon", &"util_pickup_truck", &"car_jdm_coupe"]:
		var car := Node3D.new()
		var model := PlayerCarModel.new()
		model.build(car, NeonPalette.NEON_PINK, typ)
		var hook := model.scene.find_child(CarLook.HOOK, true, false) as MeshInstance3D
		var plate := model.look._plates[1]
		var low := plate.position.y - CarLook.PLATE_SIZE.y * 0.5
		assert_true(low >= hook.mesh.get_aabb().end.y, String(typ))
		car.free()
