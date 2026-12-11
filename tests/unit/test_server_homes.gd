extends "res://tests/test_case.gd"
## ServerHomes: door points and the start at the own apartment.


func _homes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append(
		{
			"id": "haeuser/a@0,0",
			"x": 0.0,
			"z": 0.0,
			"plaetze": 1,
			"tuer_x": 0.0,
			"tuer_z": 6.5,
			"yaw": 0.0
		}
	)
	out.append(
		{
			"id": "haeuser/b@50,0",
			"x": 50.0,
			"z": 0.0,
			"plaetze": 1,
			"tuer_x": 50.0,
			"tuer_z": 6.5,
			"yaw": 0.0
		}
	)
	return out


func test_door_in_front_of_facade() -> void:
	var fp := PackedVector2Array([Vector2(-5, -5), Vector2(5, -5), Vector2(5, 5), Vector2(-5, 5)])
	var d := ServerHomes.door(fp, Vector2.ZERO, null)
	assert_almost_eq(float(d["tuer_z"]), 6.5, 0.01)


func test_two_players_two_houses() -> void:
	if not LifeRules.available():
		return
	var homes := _homes()
	var a := LifeRules.assign_home({}, homes, [], Vector2.ZERO)
	var first := ServerHomes.home_id(a)
	var b := LifeRules.assign_home({}, homes, [first], Vector2.ZERO)
	assert_eq(first, "haeuser/a@0,0")
	assert_eq(ServerHomes.home_id(b), "haeuser/b@50,0")
	var spot := ServerHomes.spot_of(b, homes)
	assert_almost_eq(float(spot["x"]), 50.0, 0.01)
	assert_eq(int(spot["modus"]), PlayerModeSwitch.Mode.FUSS)


func test_start_spot_is_inside_own_apartment() -> void:
	var life := {"immobilien": [{"id": "wohnung@haeuser/a@0,0", "typ": "wohnung"}]}
	var spot := ServerHomes.spot_of(life, _homes(), "p1")
	assert_true(ServerPlace.is_home(spot.get("ort", {})), "Start in der Wohnung")
	assert_eq(str(spot["ort"]["gebaeude"]), "wohnung:p1")


func test_spot_names_the_house() -> void:
	var homes: Array[Dictionary] = [
		{
			"id": "wolkenkratzer/a@1,2",
			"x": 1.0,
			"z": 2.0,
			"plaetze": 30,
			"tuer_x": 1.0,
			"tuer_z": 5.0,
			"yaw": 0.0
		}
	]
	var life := {"immobilien": [{"id": "wohnung@wolkenkratzer/a@1,2", "typ": "wohnung"}]}
	var spot := ServerHomes.spot_of(life, homes, "p1")
	assert_eq(str(spot["ort"]["haus"]), "wolkenkratzer/a@1,2")


func test_apartment_kind_by_group() -> void:
	var h := InteriorHome.new()
	h.start_key = "innen/wohnen/einzimmer"
	h.kinds = {"wolkenkratzer": "innen/wohnen/penthouse"}
	assert_eq(h.kind_for("wolkenkratzer/a@1,2"), "innen/wohnen/penthouse")
	assert_eq(h.kind_for("unbekannt/x@0,0"), "innen/wohnen/einzimmer")
	h.free()
