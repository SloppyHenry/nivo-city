extends "res://tests/test_case.gd"
## The observatory: its buttons move the dome and the telescope through the server ([WorksDesk]),
## and what one sees and the lamps follow ([Observatory]).

const KEY := Observatory.KEY
const AT := Vector3(500, 0, 100)


func after_each() -> void:
	WorksState.forget()


func _site() -> String:
	return WorksState.id_of(KEY, AT)


func _core() -> ServerCore:
	var core := ServerCore.new()
	core.handle(GameMessage.hello(1, "anna"))
	var at := GlbPlacement.new()
	at.group = KEY.get_slice("/", 0)
	at.model = KEY.get_slice("/", 1)
	at.transform = Transform3D(Basis(), AT)
	WorksDesk.place_raw(core, [WorksState.entry(at)])
	return core


## Presses [param device] with the figure in front of it; returns the answer of the server.
func _press(core: ServerCore, device: String) -> Dictionary:
	var place := Vector3.ZERO
	for plan: Dictionary in WorksState.plans(KEY):
		if str(plan["name"]) == device:
			place = AT + WorksState.vec(plan["at"])
	var p := core.record("anna")
	p.has_position = true
	p.position = Vector2(place.x, place.z)
	p.height = place.y - 1.0
	p.mode = PlayerModeSwitch.Mode.FUSS
	var out := WorksDesk.answer(core, WorksMessage.work(1, "anna", _site(), device), p)[0]
	if out.has("anlagen"):
		WorksState.take(out["anlagen"])
	return out


func _goal(device: String) -> int:
	return int(WorksState.device(_site(), KEY, device)[1])


func test_the_model_can_be_entered() -> void:
	var catalog := InteriorCatalog.load_file()
	assert_true(catalog.has(KEY))
	assert_true(bool(catalog.entry(KEY).get("ganz", false)))
	assert_eq((catalog.entry(KEY).get("tueren", []) as Array).size(), 1)


func test_every_button_of_the_model_works() -> void:
	var names := WorksState.plans(KEY).map(func(p: Dictionary) -> String: return p["name"])
	var root := (load(BuildingAssets.path(KEY)) as PackedScene).instantiate()
	for kind: String in ["taste", "schalter"]:
		for n: Node in root.find_children("*_%s_*" % kind, "MeshInstance3D", true, false):
			assert_true(names.has(String(n.name).trim_prefix(Observatory.PREFIX)), n.name)
	for n: Node in root.find_children("*_fenster_*_l", "MeshInstance3D", true, false):
		var pair := String(n.name).trim_prefix(Observatory.PREFIX).trim_suffix("_l")
		assert_true(names.has(pair), pair)
	root.free()


## The dome counts for the size of the house, in the table of models as well.
func test_the_dome_counts_for_the_size_of_the_house() -> void:
	var root := (load(BuildingAssets.path(KEY)) as PackedScene).instantiate() as Node3D
	var dome := AABB()
	for part: String in Observatory.DOME:
		var mi := root.find_child(Observatory.PREFIX + part, true, false) as MeshInstance3D
		var box := AABB(
			InteriorModel._local_pos(root, mi) + mi.get_aabb().position, mi.get_aabb().size
		)
		dome = box if dome.size == Vector3.ZERO else dome.merge(box)
	root.free()
	assert_true(Observatory.DOME_BOX.grow(0.02).encloses(dome), "the dome is %s" % dome)
	assert_true(dome.grow(0.02).encloses(Observatory.DOME_BOX), "the dome is %s" % dome)
	assert_true(BuildingAssets.aabb(KEY).encloses(Observatory.DOME_BOX))
	var other := AABB(Vector3.ZERO, Vector3.ONE)
	assert_eq(Observatory.with_dome("wahrzeichen/rathaus", other), other)


func test_the_dome_turns_step_by_step_and_all_around() -> void:
	var core := _core()
	assert_eq(str(_press(core, "taste_warte_kuppel_rechts")["typ"]), WorksMessage.WERK_STAND)
	assert_eq(_goal("kuppel"), 69)
	assert_eq(str(_press(core, "taste_saal_kuppel_links")["typ"]), GameMessage.FEHLER, "in Fahrt")
	WorksDesk.tick(core, 5.0)
	_press(core, "taste_saal_kuppel_links")
	assert_eq(_goal("kuppel"), 0)


func test_a_target_opens_the_slit_and_shows_its_picture() -> void:
	var core := _core()
	assert_eq(Observatory.picture(_site()), "")
	_press(core, "taste_warte_ziel_saturn")
	assert_eq([_goal("ziel"), _goal("spalt"), _goal("kuppel")], [1, 1, 7])
	var raw := WorksState.of(_site())["geraete"] as Dictionary
	for device: String in raw:
		raw[device][2] = -INF
	assert_eq(Observatory.picture(_site()), "saturn")
	assert_true(ResourceLoader.exists(EyepieceView.PICTURE % "saturn"))


func test_the_light_switches_know_their_rooms() -> void:
	for plan: Dictionary in WorksState.plans(KEY):
		var device := str(plan["name"])
		if device.begins_with("schalter_"):
			var room := Observatory.room_at(WorksState.vec(plan["at"]))
			assert_eq(room, device.trim_prefix("schalter_"))


## The bench stands below a window: looked at, the window has the use key and not the bench.
func test_a_window_looked_at_comes_before_the_seat_below_it() -> void:
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.6, 0)
	var m := WorksMachines.Machine.new()
	m.key = KEY
	m.plan = {"at": [0, 0, 0], "auge": [0, 1.6, -2]}
	assert_true(WorksReach.distance(m, cam, Vector3(0.3, 0, 0)) < -NightUse.MAX_SLACK)
	cam.rotation.y = PI / 2.0
	assert_almost_eq(WorksReach.distance(m, cam, Vector3(0.3, 0, 0)), 0.3, 0.01)
	cam.free()
