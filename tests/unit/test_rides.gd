extends "res://tests/test_case.gd"
## The rides: the measures of the rules fit the models, the server lets people ride and work the
## desk, and nothing that moves stays behind in the house.

const WHEEL := "fahrgeschaefte/mondrad"
const PLAZA := "fahrgeschaefte/mondrad_uferplatz"
const AT := Vector2(500.0, 100.0)
const STEP := 0.05


func after_each() -> void:
	RideState.forget()


func _core() -> ServerCore:
	var core := ServerCore.new()
	core.handle(GameMessage.hello(1, "anna"))
	var entry := {"key": WHEEL, "x": AT.x, "z": AT.y, "rot": 0.0}
	var placed := [BuildingOverrides.to_placement(entry, BuildingAssets.rect(WHEEL))]
	RidesDesk.place_raw(core, placed.map(WorksState.entry))
	return core


func _put(core: ServerCore, at: Vector3) -> void:
	var p := core.record("anna")
	p.has_position = true
	p.position = AT + Vector2(at.x, at.z)
	p.height = at.y
	p.mode = PlayerModeSwitch.Mode.FUSS


func _state(core: ServerCore) -> Dictionary:
	return RidesDesk._view(RidesDesk._native(core))[0]


func _run(core: ServerCore, seconds: float, until: Callable) -> bool:
	for i: int in int(seconds / STEP):
		RidesDesk.tick(core, STEP)
		if until.call():
			return true
	return false


func test_the_measures_fit_the_models() -> void:
	for key: String in [WHEEL, PLAZA]:
		var plan: Dictionary = RideModel.plans()[key]
		var root := RideModel.open(key)
		var hub := root.find_child("antrieb_01", true, false) as Node3D
		var off := InteriorModel._local_pos(root, hub).distance_to(RideModel.vec(plan["hub"]))
		assert_almost_eq(off, 0.0, 0.05)
		for i: int in int(plan["cabins"]):
			var cabin := root.find_child("traeger_%02d" % (i + 1), true, false) as Node3D
			var way := cabin.position
			assert_almost_eq(way.length(), float(plan["radius_m"]), 0.1, cabin.name)
		root.free()


func test_only_what_stands_still_is_left_of_the_house() -> void:
	var root := RideModel.open(WHEEL)
	RideModel.strip(WHEEL, root)
	for part: String in ["antrieb_01", "mondrad_bedienung", "schranke_01_l", "steigtor_01_ein_l"]:
		assert_true(root.find_child(part, true, false) == null, part)
	assert_true(root.find_child("mondrad_tuer_kasse", true, false) != null, "doors stay")
	root.free()


func test_every_switch_of_the_desk_has_a_text() -> void:
	for s: Dictionary in RideModel.plans()[WHEEL]["switches"]:
		assert_true(WheelDesk.TEXTS.has(str(s["name"])), str(s["name"]))


func test_the_wheel_stops_for_who_waits_and_goes_on() -> void:
	var core := _core()
	assert_true(float(_state(core)["rad"]["speed"]) > -0.01)
	_put(core, Vector3(0.0, 5.0, 5.0))
	assert_true(_run(core, 60.0, func() -> bool: return bool(_state(core)["rad"]["doors_open"])))
	_put(core, Vector3(300.0, 0.0, 0.0))
	var gone := func() -> bool: return float(_state(core)["rad"]["speed"]) > 0.3
	assert_true(_run(core, 60.0, gone))


func test_the_desk_works_only_from_close_by() -> void:
	var core := _core()
	var id: String = _state(core)["id"]
	_put(core, Vector3(60.0, 0.0, 60.0))
	var far := core.handle(RideMessage.work(5, "anna", id, "nothalt"))
	assert_eq(str(far[0]["typ"]), GameMessage.FEHLER)
	var at := Vector3.ZERO
	for s: Dictionary in RideModel.plans()[WHEEL]["switches"]:
		at = RideModel.vec(s["at"]) if s["name"] == "nothalt" else at
	_put(core, Vector3(at.x, 5.0, at.z + 0.8))
	var near := core.handle(RideMessage.work(6, "anna", id, "nothalt"))
	assert_eq(str(near[0]["typ"]), RideMessage.FAHRT_STAND)
	assert_true(bool(_state(core)["rad"]["emergency"]))


func test_the_light_programs_start_as_painted() -> void:
	assert_eq(WheelLook.PROGRAMS.size(), WheelDesk.LIGHTS)
	assert_eq(WheelLook.color_of(0, 3.0), Color.WHITE)


func test_both_need_their_whole_ground() -> void:
	assert_true(BuildingAssets.rect(WHEEL).size.x > 50.0)
	assert_true(BuildingAssets.rect(PLAZA).size.y > 70.0)


func test_no_wheel_comes_by_itself() -> void:
	for quarter: String in HouseCatalog.quarters():
		var found := HouseCatalog.fill_keys(quarter).filter(RideModel.known)
		assert_eq(found.size(), 0, quarter)


## Rim and cabins are there at every distance: no stage of the wheel is empty.
func test_every_stage_of_the_wheel_shows_the_rim() -> void:
	for key: String in [WHEEL, PLAZA]:
		var model := RideModel.open(key)
		var look := WheelLook.new()
		for part: String in ["antrieb_01", "antrieb_01_mitte", "antrieb_01_fern"]:
			var mesh := look.merged(model.find_child(part, true, false) as Node3D)
			assert_true(mesh.get_surface_count() > 0, "%s %s leer" % [key, part])
			assert_true(mesh.get_aabb().size.x > 100.0, "%s %s Kranz" % [key, part])
		model.free()
