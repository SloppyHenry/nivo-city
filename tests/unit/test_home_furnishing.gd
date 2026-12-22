extends "res://tests/test_case.gd"
## Tests apartment furnishing: starter Spilunke, server buy/move/sell/surface,
## multiplayer live broadcast to visitors, WorldStore round-trip and editor snapping.


func test_catalog_has_all_furniture_and_surfaces() -> void:
	if not HomeRules.available():
		return
	var cat := HomeRules.catalog()
	assert_true((cat.get("moebel", []) as Array).size() >= 240, "all 206+38 furniture models")
	assert_eq((cat.get("oberflaechen", []) as Array).size(), 16, "16 surface presets")


func test_server_spilunke_edit_and_visitor_broadcast() -> void:
	if not HomeRules.available():
		return
	var core := ServerCore.new()
	core.handle(GameMessage.hello(1, "anna", "Anna"))
	core.handle(GameMessage.hello(2, "ben", "Ben"))
	# Ben visits Anna's apartment
	var visit_place := ServerPlace.of_player({"gebaeude": "wohnung:anna", "stock": 0}, "ben")
	assert_eq(str(visit_place["gebaeude"]), "wohnung:anna", "visitor keeps target owner")
	core.record("ben").place = visit_place
	# Anna fetches her starter Spilunke
	var fetch_out := core.handle(HomeMessage.fetch(3, "anna", "anna"))
	assert_eq(fetch_out.size(), 1, "one state reply")
	var stand: Dictionary = fetch_out[0]["stand"]
	assert_eq(str(stand["wand"]), "wand_spilunke", "starter wall")
	assert_eq((stand["moebel"] as Array).size(), 14, "starter einzimmer furniture count")
	# Anna places a new chair -> both Anna and visitor Ben receive WOHNUNG_STAND
	var cash_before := core.record("anna").wallet.cash
	var place_out := core.handle(
		HomeMessage.change(
			4, "anna", {"art": "setzen", "teil": "stuhl_billig", "x": -0.9, "z": 1.0, "rot": 0}
		)
	)
	assert_eq(core.record("anna").wallet.cash, cash_before - 15, "15 CR deducted")
	var receivers: Array[String] = []
	for m: Dictionary in place_out:
		if str(m["typ"]) == HomeMessage.WOHNUNG_STAND:
			receivers.append(str(m["spieler_id"]))
	assert_true(receivers.has("anna"), "owner receives update")
	assert_true(receivers.has("ben"), "visitor in same apartment receives live broadcast")


func test_no_apartment_for_a_player_who_does_not_exist() -> void:
	if not HomeRules.available():
		return
	var core := ServerCore.new()
	core.handle(GameMessage.hello(1, "anna", "Anna"))
	var out := core.handle(HomeMessage.fetch(2, "anna", "gibtsnicht"))
	assert_eq(str(out[0]["typ"]), GameMessage.FEHLER, "refused")
	assert_true(core.homes_state.is_empty(), "nothing stored")


func test_a_visit_stores_nothing() -> void:
	if not HomeRules.available():
		return
	var core := ServerCore.new()
	core.handle(GameMessage.hello(1, "anna", "Anna"))
	core.handle(GameMessage.hello(2, "ben", "Ben"))
	(core.record("anna").leben["kontakte"] as Array).append({"id": "ben", "art": "spieler"})
	var out := core.handle(HomeMessage.fetch(3, "ben", "anna", "innen/wohnen/penthouse"))
	assert_eq(str(out[0]["typ"]), HomeMessage.WOHNUNG_STAND, "the visitor sees an apartment")
	assert_true(core.homes_state.is_empty(), "only the owner creates it")
	core.handle(HomeMessage.fetch(4, "anna", "anna"))
	var own := core.homes_state.duplicate(true)
	assert_false(own.is_empty(), "the owner's own visit creates it")
	core.handle(HomeMessage.fetch(5, "ben", "anna", "innen/wohnen/penthouse"))
	assert_eq(core.homes_state, own, "and a guest's wish does not change it")


func test_world_store_round_trip_preserves_homes() -> void:
	if not HomeRules.available():
		return
	var core := ServerCore.new()
	core.handle(GameMessage.hello(1, "anna", "Anna"))
	core.handle(HomeMessage.change(2, "anna", {"art": "oberflaeche", "oberflaeche": "wand_beton"}))
	var captured := WorldStore.capture(core)
	var restored := ServerCore.new()
	WorldStore.apply(restored, captured)
	var view := HomeRules.view(restored.homes_state, "anna")
	assert_eq(str(view.get("wand", "")), "wand_beton", "surface persisted")


func test_editor_floor_and_wall_snapping() -> void:
	var sofa := {"breite": 1.4, "tiefe": 0.85, "hoehe": 0.8, "montage": "boden"}
	var wall_flush := HomeEditorSnap.snap_floor(
		Vector3(-2.0, 0.05, 0.0), sofa, 0, Vector2(5, 7), true
	)
	assert_true(is_equal_approx(wall_flush.x, -1.8), "sofa edge snaps flush to -2.5m wall")
	var mid := HomeEditorSnap.snap_floor(Vector3(0.32, 0.05, -0.74), sofa, 0, Vector2(5, 7), true)
	var left_edge := (mid.x - 0.7) + 2.5
	assert_true(
		is_equal_approx(left_edge, snappedf(left_edge, 0.25)), "edge aligned to 0.25m room grid"
	)
	var pic := {"breite": 0.8, "tiefe": 0.05, "hoehe": 0.6, "montage": "wand"}
	var hit := HomeEditorSnap.snap_wall(
		Vector3(0.0, 1.8, 0.0), Vector3(-1.0, 0.0, 0.0), pic, Vector2(5, 7), 2.6, 1.5, true
	)
	assert_eq(str(hit.get("wand", "")), "-x", "hits west wall")
	assert_eq(int(hit.get("rot", -1)), 3, "faces inward")
	assert_true(is_equal_approx((hit["pos"] as Vector3).y, 1.5), "centers picture at cursor height")
