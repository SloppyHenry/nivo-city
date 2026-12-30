extends "res://tests/test_case.gd"
## The people at work in the buildings: plan, mood, and talking to them.

const CONTROL := "kraftwerk/kw_kontrolle"


func test_every_clip_and_dress_is_known() -> void:
	for clip: String in ClassDB.class_call_static(StaffPlan.NATIVE, &"clips"):
		assert_true(NightClips.knows(clip), clip)
	for key: String in ClassDB.class_call_static(StaffPlan.NATIVE, &"models"):
		for person: Dictionary in StaffPlan.people(key):
			assert_true(StaffLook.DRESS.has(person["dress"]), str(person))


func test_the_clothes_have_bodies() -> void:
	for dress: String in StaffLook.DRESS:
		var wear: Dictionary = StaffLook.DRESS[dress]
		for form: String in [""] if wear.get("one", false) else ["_m", "_f"]:
			assert_true(V2Mapping.OUTFITS.has(str(wear["outfit"]) + form), dress + form)
		var hat := str(wear.get("hat", ""))
		assert_true(hat.is_empty() or not V2Mapping.hat_glb(hat).is_empty(), hat)


func test_their_chairs_are_nobody_elses() -> void:
	for key: String in ClassDB.class_call_static(StaffPlan.NATIVE, &"models"):
		var kept := StaffPlan.seats(key)
		for stand: Dictionary in HouseSeats.stands_of(key):
			assert_false(StaffPlan.holds(kept, stand["polster"]), "%s %s" % [key, stand["pos"]])


func test_the_mood_follows_the_control_room() -> void:
	var calm := {"leistung": [2, INF], "notabschaltung": [0, INF], "sirene": [0, INF]}
	assert_eq(_mood(calm).state, "normal")
	assert_true(is_nan(_mood(calm).on))
	assert_eq(_mood(calm.merged({"leistung": [1, 5.0]}, true)).state, "halb")
	var loud := _mood(calm.merged({"sirene": [1, 20.0]}, true))
	assert_eq(loud.state, "alarm")
	assert_almost_eq(loud.on, 980.0, 0.001)
	assert_true(is_nan(loud.off))
	var over := _mood(calm.merged({"sirene": [0, 30.0]}, true))
	assert_eq(over.state, "normal")
	assert_almost_eq(over.off, 970.0, 0.001)


func test_they_answer_whoever_stands_next_to_them() -> void:
	var core := ServerCore.new()
	core.handle(GameMessage.hello(1, "anna"))
	var house := GlbPlacement.new()
	house.group = "kraftwerk"
	house.model = "kw_kontrolle"
	house.transform = Transform3D(Basis.IDENTITY, Vector3(100, 0, 50))
	StaffDesk.place(core, [house])
	var site := WorksState.id_of(CONTROL, house.transform.origin)
	var anna := core.record("anna")
	var at := StaffPlan.poses(CONTROL, core.clock.seconds, StaffMood.new())[0].at
	var msg := ResidentMessage.ask(7, "anna", StaffPlan.key_of(site, 0))
	anna.has_position = true
	anna.position = Vector2(900, 900)
	assert_eq(str(ResidentDesk.answer(core, msg, anna)[0]["typ"]), GameMessage.FEHLER)
	anna.position = Vector2(at.x + 101.0, at.z + 50.0)
	assert_eq(GameMessage.problem(ResidentDesk.answer(core, msg, anna)[0]), "", "ohne Höhe")
	anna.height = at.y + 8.0
	assert_eq(str(ResidentDesk.answer(core, msg, anna)[0]["typ"]), GameMessage.FEHLER)
	anna.height = at.y
	var german: Dictionary = ResidentDesk.answer(core, msg, anna)[0]
	assert_eq(GameMessage.problem(german), "")
	assert_true(str(german["name"]).contains("Leitstand"), str(german))
	msg["sprache"] = "en"
	assert_eq(GameMessage.problem(msg), "")
	var english: Dictionary = ResidentDesk.answer(core, msg, anna)[0]
	assert_true(str(english["name"]).contains("control desk"), str(english))
	for bad: String in ["dienst:", "dienst:x#0", "dienst:%s#999" % site, "dienst:%s#-1" % site]:
		msg["bewohner"] = bad
		assert_eq(str(ResidentDesk.answer(core, msg, anna)[0]["typ"]), GameMessage.FEHLER, bad)


func test_only_the_next_rooms_are_seen() -> void:
	var rooms := [
		{"x": [0.0, 5.0], "y": [0.0, 5.0], "boden_z": 0.0, "hoehe_m": 3.75},
		{"x": [5.25, 9.0], "y": [0.0, 5.0], "boden_z": 0.0, "hoehe_m": 3.75},
		{"x": [9.25, 14.0], "y": [0.0, 5.0], "boden_z": 0.0, "hoehe_m": 3.75},
		{"x": [0.0, 5.0], "y": [0.0, 5.0], "boden_z": 4.0, "hoehe_m": 3.75},
	]
	var eye := Vector3(2, 1.7, -2)
	assert_true(StaffSight.between(rooms, eye, Vector3(4, 0, -4)))
	assert_true(StaffSight.between(rooms, eye, Vector3(6, 0, -4)))
	assert_false(StaffSight.between(rooms, eye, Vector3(12, 0, -4)))
	assert_false(StaffSight.between(rooms, eye, Vector3(4, 4, -4)))
	assert_true(StaffSight.between(rooms, eye, Vector3(2, 0, 9)), "draußen")


func _mood(devices: Dictionary) -> StaffMood:
	return StaffMood.at(1000.0, func(name: String) -> Array: return devices[name])
