extends "res://tests/test_case.gd"
## Power station: hoist of the cooling tower and barriers of the gate, the same for all players
## ([WorksDesk]), and what the game takes from the models.

const TOWER := "kraftwerk/kw_kuehlturm"
const GATE := "kraftwerk/kw_werkstor"
const HOUSES: Array[String] = [
	"einlauf", "halle", "kontrolle", "kuehlturm", "reaktor", "wachturm", "werkstor"
]


func after_each() -> void:
	WorksState.forget()
	InteriorHoist.figure = null


func _core() -> ServerCore:
	var core := ServerCore.new()
	core.handle(GameMessage.hello(1, "anna"))
	core.handle(GameMessage.hello(1, "berta"))
	var placed: Array[GlbPlacement] = []
	for entry: Dictionary in [
		{"key": TOWER, "x": 500.0, "z": 100.0, "rot": 90.0},
		{"key": GATE, "x": 300.0, "z": 100.0, "rot": 0.0},
	]:
		placed.append(BuildingOverrides.to_placement(entry, BuildingAssets.rect(entry["key"])))
	WorksDesk.place_raw(core, placed.map(WorksState.entry))
	return core


func _put(core: ServerCore, id: String, at: Vector3, mode: int) -> void:
	var p := core.record(id)
	p.has_position = true
	p.position = Vector2(at.x, at.z)
	p.height = at.y
	p.drive_y = at.y
	p.mode = mode


func _model(key: String) -> InteriorModel:
	var scene := load(BuildingAssets.path(key)) as PackedScene
	return InteriorModel.from_scene(key, scene, InteriorCatalog.load_file().entry(key))


func test_counters_know_the_height_of_the_terrain() -> void:
	var entry := {"key": GATE, "x": 100.0, "z": 100.0, "rot": 0.0}
	var gate := BuildingOverrides.to_placement(entry, BuildingAssets.rect(GATE))
	var f := HeightField.create(Rect2(0, 0, 256, 256))
	f.heights.fill(6.0)
	var up := ParkingGround.all_lifted([gate] as Array[GlbPlacement], f, true)
	assert_almost_eq(up[0].transform.origin.y, 6.0, 0.01, "on the hill")
	assert_almost_eq(gate.transform.origin.y, 0.0, 0.01, "the plan stays")
	up[0].set_meta(&"ty", 6.0)
	up = ParkingGround.all_lifted(up, f, true)
	assert_almost_eq(up[0].transform.origin.y, 6.0, 0.01, "not lifted twice")


func test_the_list_of_machinery_fits_the_models() -> void:
	var plan: Dictionary = WorksState.layouts()[TOWER]["aufzug"]
	var tower := (load(BuildingAssets.path(TOWER)) as PackedScene).instantiate() as Node3D
	var parts := InteriorHoist.parts_of(tower)
	assert_eq((parts["tore"] as Array).size(), 3)
	for i: int in 3:
		assert_almost_eq(parts["tore"][i]["pos"].y, float(plan["halte"][i]), 0.01)
		assert_almost_eq(absf(parts["tore"][i]["pos"].z - float(plan["at"][1])), 1.2, 0.05)
	tower.free()
	var gate := (load(BuildingAssets.path(GATE)) as PackedScene).instantiate() as Node3D
	var booms := gate.find_children("*_schranke_*", "MeshInstance3D", true, false)
	assert_eq(booms.size(), 2)
	for raw: Dictionary in WorksState.layouts()[GATE]["schranken"]:
		var hit := booms.filter(
			func(n: Node) -> bool:
				var at := InteriorModel._local_pos(gate, n as Node3D)
				return signf(at.x) == signf(raw["at"][0]) and absf(at.z - raw["at"][1]) < 0.05
		)
		assert_eq(hit.size(), 1)
	gate.free()


func test_all_buildings_can_be_entered() -> void:
	var catalog := InteriorCatalog.load_file()
	for n: String in HOUSES:
		var key := "kraftwerk/kw_" + n
		assert_true(catalog.has(key), key)
		assert_true(bool(catalog.entry(key).get("ganz", false)), key + " ganz")
		assert_false((catalog.entry(key).get("tueren", []) as Array).is_empty(), key + " Tür")


func test_the_rods_stand_in_the_pool_of_the_reactor() -> void:
	var rods := 0
	for g: Dictionary in _model("kraftwerk/kw_reaktor").pieces:
		if str(g["teil"]).begins_with("kw_brennelement"):
			rods += (g["xfs"] as Array).size()
	assert_eq(rods, 45)


func test_everyone_sees_the_same_ride() -> void:
	var core := _core()
	var site := WorksState.id_of(TOWER, Vector3(500, 0, 100))
	var before := WorksDesk.answer(
		core, WorksMessage.call_lift(1, "anna", site, 2), core.record("anna")
	)
	assert_eq(str(before[0]["typ"]), GameMessage.FEHLER)
	# turned by 90°: the shaft lies at x = 517.25
	_put(core, "anna", Vector3(515.5, 1.0, 100.0), PlayerModeSwitch.Mode.FUSS)
	var out := WorksDesk.answer(
		core, WorksMessage.call_lift(2, "anna", site, 2), core.record("anna")
	)
	assert_eq(str(out[0]["typ"]), WorksMessage.WERK_STAND, str(out[0]))
	assert_eq(GameMessage.problem(out[0]), "")
	var news := WorksDesk.tick(core, 0.1)
	assert_eq(news.size(), 2)
	assert_eq(news[0]["anlagen"], news[1]["anlagen"])
	WorksState.take(news[0]["anlagen"])
	assert_eq(WorksState.goal(site), 2)
	assert_true(WorksDesk.tick(core, 0.1).is_empty(), "nur bei Änderungen")


func test_the_gate_opens_for_a_car() -> void:
	var core := _core()
	var site := WorksState.id_of(GATE, Vector3(300, 0, 100))
	WorksDesk.tick(core, 0.1)
	_put(core, "anna", Vector3(305.0, 0.0, 91.0), PlayerModeSwitch.Mode.AUTO)
	for news: Dictionary in WorksDesk.tick(core, 0.1):
		WorksState.take(news["anlagen"])
	var up: Array = WorksState.of(site)["schranken"]
	assert_eq(up.size(), 2)
	assert_eq(int(up[0]) + int(up[1]), 1)


func test_the_cabin_carries_the_figure() -> void:
	var m := _model(TOWER)
	assert_false(m.hoist.is_empty())
	var room := Node3D.new()
	var hoist := InteriorHoist.new()
	hoist.set_up(TOWER, m.hoist, "")
	room.add_child(hoist)
	hoist.site = "x"
	var who := Node3D.new()
	who.position = hoist.position + Vector3(0, 1, 0)
	InteriorHoist.figure = who
	assert_true(hoist.contains(who.position) or hoist.height() == 0.0)
	WorksState.take([{"id": "x", "von": 0, "nach": 0, "seit": 0.0}])
	hoist._step()
	assert_almost_eq(hoist.height(), 1.0, 0.01)
	assert_true(hoist.contains(who.position))
	assert_eq(hoist.stop_at(hoist.position + Vector3(0, 12, 2.0)), 1)
	assert_eq(hoist.stop_at(hoist.position + Vector3(0, 1, -2.0)), 0)
	assert_eq(hoist.stop_at(hoist.position + Vector3(0, 50, 2.0)), -1)
	who.free()
	room.free()


func test_every_machine_has_its_parts_and_words() -> void:
	for key: String in WorksState.layouts():
		var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D
		for part: String in WorksMachines.part_names(key):
			assert_eq(root.find_children("*" + part, "MeshInstance3D", true, false).size(), 1, part)
		root.free()
		for plan: Dictionary in WorksState.plans(key):
			var name := key + " " + str(plan["name"])
			assert_eq((plan["texte"] as Array).size(), (plan["stellungen"] as Array).size(), name)
			assert_eq(plan.has("ton"), plan.has("tonort"), name)
			if plan.has("ton"):
				assert_true(WorksTones.tone(plan["ton"]).data.size() > 1000, name)


func test_a_machine_is_worked_through_the_server() -> void:
	var core := _core()
	var site := WorksState.id_of(TOWER, Vector3(500, 0, 100))
	var desk := Vector3(500, 0, 100) + Vector3(-7.6, 1.0, -2.875)
	_put(core, "anna", desk, PlayerModeSwitch.Mode.FUSS)
	var msg := WorksMessage.work(3, "anna", site, "kuehlpumpe")
	assert_eq(GameMessage.problem(msg), "")
	var out := WorksDesk.answer(core, msg, core.record("anna"))
	assert_eq(str(out[0]["typ"]), WorksMessage.WERK_STAND, str(out[0]))
	WorksState.take(out[0]["anlagen"])
	assert_eq(int(WorksState.device(site, TOWER, "kuehlpumpe")[1]), 0)
	_put(core, "anna", desk + Vector3(20, 0, 0), PlayerModeSwitch.Mode.FUSS)
	out = WorksDesk.answer(core, msg, core.record("anna"))
	assert_eq(str(out[0]["typ"]), GameMessage.FEHLER)


func test_the_trolley_stays_on_the_turned_bridge() -> void:
	var plan: Dictionary = {}
	for p: Dictionary in WorksState.plans("kraftwerk/kw_reaktor"):
		if str(p["name"]) == "hallenkran":
			plan = p
	var pose := PackedFloat64Array([11.5, 0.0, -55.6, 1.0])
	var rest := Vector3(0, 25, -6.5)
	var at := WorksMachines.part_place(plan, "hallenkran_katze", rest, pose, 0.0).origin
	assert_almost_eq(at.x, 6.5, 0.1)
	assert_almost_eq(at.z, 3.0, 0.1)


func test_the_board_of_the_control_room_follows_its_machines() -> void:
	for key: String in WorksBoard.BOARDS:
		assert_true(ResourceLoader.exists(WorksBoard.BOARDS[key]), key)
		var names := WorksState.plans(key).map(func(p: Dictionary) -> String: return p["name"])
		for name: String in [WorksBoard.POWER, WorksBoard.RODS, WorksBoard.LAMPS]:
			assert_true(names.has(name), key + " has " + name)


func test_lamps_next_door_end_at_the_wall() -> void:
	var room := AABB(Vector3.ZERO, Vector3(10, 4, 6))
	assert_almost_eq(WorksBoard.short_reach(room, Vector3(5, -3, 3), 9.0), 3.0 + WorksBoard.SPILL)
	assert_almost_eq(WorksBoard.short_reach(room, Vector3(5, -3, 3), 2.0), 2.0)
