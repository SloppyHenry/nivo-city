extends "res://tests/test_case.gd"
## Apartment editor: neighbour snapping with guides, wall heights, the Rust preview check,
## the undo history with server ids, pieces on carriers and the rail entries.

const KEY := "innen/wohnen/einzimmer"


func test_neighbor_snap_pulls_edges_and_centres_with_a_guide() -> void:
	var others: Array[Rect2] = [Rect2(0.0, 0.0, 1.0, 1.0)]
	var res := HomeEditorSnap.snap_neighbors(Vector3(1.55, 0.05, 2.0), Vector2(0.5, 0.5), others)
	var pos: Vector3 = res["pos"]
	assert_true(is_equal_approx(pos.x, 1.5), "left edge pulled flush to the right edge (1.0)")
	assert_eq((res["guides"] as Array).size(), 1, "one guide line")
	var far := HomeEditorSnap.snap_neighbors(Vector3(3.0, 0.05, 3.0), Vector2(0.5, 0.5), others)
	assert_true((far["guides"] as Array).is_empty(), "nothing near: no guide")
	assert_true(is_equal_approx((far["pos"] as Vector3).x, 3.0), "and no pull")
	var centre := HomeEditorSnap.snap_neighbors(Vector3(0.45, 0.05, 2.0), Vector2(0.2, 0.2), others)
	assert_true(is_equal_approx((centre["pos"] as Vector3).x, 0.5), "centres line up")


func test_wall_pieces_rest_at_usual_heights() -> void:
	var y := HomeEditorSnap.snap_wall_height(1.22, 0.6)
	assert_true(is_equal_approx(y + 0.3, 1.5), "centre pulled to eye level")
	assert_true(is_equal_approx(HomeEditorSnap.snap_wall_height(1.0, 0.6), 1.0), "else free")


func test_free_floor_snap_skips_grid_and_magnet() -> void:
	var sofa := {"breite": 1.4, "tiefe": 0.85, "hoehe": 0.8, "montage": "boden"}
	var p := HomeEditorSnap.snap_floor(
		Vector3(-1.73, 0.05, 0.11), sofa, 0, Vector2(5, 7), true, true
	)
	assert_true(is_equal_approx(p.x, -1.73) and is_equal_approx(p.z, 0.11), "free spot kept")


func test_preview_check_uses_the_rust_rules() -> void:
	if not HomeRules.available():
		return
	var stand := HomeRules.view({}, "lokal", KEY)
	var chair := {"art": "setzen", "teil": "stuhl_billig", "x": -0.9, "z": 1.0, "rot": 0}
	var ok := HomeRules.check(stand, [chair], 1000)
	assert_eq(str(ok.get("fehler", "?")), "", "free spot passes")
	assert_eq(int(ok.get("kosten", 0)), 15, "with its price")
	var poor := HomeRules.check(stand, [chair], 3)
	assert_eq(str(poor["fehler"]), "Dafür reicht dein Bargeld nicht", "money is checked too")
	var twice := HomeRules.check(stand, [chair, chair], 1000)
	assert_eq(str(twice["fehler"]), "Dort steht schon etwas", "overlap is refused with reason")


func test_history_learns_new_ids_and_renames_on_redo() -> void:
	var h := HomeEditorHistory.new()
	var buy := {"art": "setzen", "teil": "stuhl_billig", "x": 0.0, "z": 0.0}
	h.record([buy], [{"art": "zuruecknehmen", "ziel": "?"}])
	assert_false(h.can_undo(), "waits for the answer")
	h.confirm(1, 13)
	var move := {"art": "bewegen", "uid": "m12", "x": 1.0, "z": 0.0}
	h.record([move], [{"art": "bewegen", "uid": "m12", "x": 0.0, "z": 0.0}])
	h.confirm(1, 13)
	assert_eq(str(h.undo()[0]["uid"]), "m12", "undo of the move first")
	h.confirm(1, 13)
	var back := h.undo()
	assert_eq(str(back[0]["ziel"]), "m12", "purchase taken back by its id")
	h.confirm(1, 13)
	h.redo()
	h.confirm(1, 14)
	var again := h.redo()
	assert_eq(str(again[0]["uid"]), "m13", "the move follows the new id of the re-bought piece")


func test_history_drops_a_refused_step() -> void:
	var h := HomeEditorHistory.new()
	h.record([{"art": "entfernen", "uid": "m1"}], [{"art": "zuruecknehmen", "ziel": "m1"}])
	h.fail()
	assert_false(h.can_undo(), "refused step is gone")
	assert_eq(h.waiting(), 0, "nothing waits")


func test_carriers_and_small_pieces_from_the_catalog() -> void:
	if not HomeRules.available():
		return
	var ctx := HomeEditorCtx.new()
	for raw: Variant in HomeRules.catalog().get("moebel", []):
		ctx.defs[str((raw as Dictionary)["id"])] = raw
	ctx.state = {"moebel": [{"uid": "m1", "teil": "esstisch_rund", "x": 0.0, "y": 0.05, "z": 0.0}]}
	var lamp := ctx.def_of("tischlampe_rund")
	assert_true(HomeEditorCarry.can_stand_on_top(lamp), "a table lamp may stand on top")
	var c := HomeEditorCarry.carrier_at(ctx, Vector3(0.3, 0.0, 0.2), lamp, [])
	assert_eq(str(c.get("uid", "")), "m1", "the table carries it")
	var spot := HomeEditorCarry.on_top(ctx, Vector3(0.9, 0.0, 0.0), lamp, 0, c)
	var pos: Vector3 = spot["pos"]
	assert_true(pos.x <= 0.56 - 0.14 + 0.001, "kept inside the top")
	assert_true(is_equal_approx(pos.y, 0.05 + 0.75), "at the top height")
	assert_eq(str(spot["auf"]), "m1", "names its carrier")
	var sofa := ctx.def_of("sofa_solide")
	assert_true(HomeEditorCarry.carrier_at(ctx, Vector3.ZERO, sofa, []).is_empty(), "not a sofa")


func test_rail_sorts_the_catalog_into_tools() -> void:
	assert_eq(HomeEditorItems.tool_of({"id": "tuer_holz_glatt"}), &"oeffnung", "doors")
	assert_eq(HomeEditorItems.tool_of({"id": "x", "untergruppe": "lampe"}), &"licht", "lamps")
	assert_eq(HomeEditorItems.tool_of({"id": "x", "untergruppe": "pflanze"}), &"deko", "plants")
	assert_eq(HomeEditorItems.tool_of({"id": "x", "untergruppe": "sofa"}), &"moebel", "sofas")
	assert_eq(HomeEditorItems.TOOLS.size(), 9, "nine tools on digits 1–9")
	assert_eq(HomeEditorItems.price_text("tuer_x", 0), "45 Gelt/m", "doors per metre")


func test_status_line_puts_the_warning_first() -> void:
	var line := KeyLine.new()
	line.show_text(HomeEditorHelp.keys_of(&"piece_on"), "Dort steht schon etwas")
	var row := line.get_child(0)
	assert_eq((row.get_child(0) as Label).text, "Dort steht schon etwas")
	assert_eq(row.get_child(1).get_child_count(), 2, "Taste und Wirkung")
	assert_eq(row.get_child(2).get_child_count(), 4, "drei Tasten, eine Wirkung")
	line.free()


func test_undo_through_the_server_keeps_the_money_and_reaches_visitors() -> void:
	if not HomeRules.available():
		return
	var core := ServerCore.new()
	core.handle(GameMessage.hello(1, "anna", "Anna"))
	core.handle(GameMessage.hello(2, "ben", "Ben"))
	core.record("ben").place = ServerPlace.of_player(
		{"gebaeude": "wohnung:anna", "stock": 0}, "ben"
	)
	core.handle(HomeMessage.fetch(3, "anna", "anna"))
	var cash := core.record("anna").wallet.cash
	var buy := {"art": "setzen", "teil": "stuhl_billig", "x": -0.9, "z": 1.0, "rot": 0}
	var out := core.handle(HomeMessage.change(4, "anna", buy))
	var stand: Dictionary = {}
	for m: Dictionary in out:
		if str(m["typ"]) == HomeMessage.WOHNUNG_STAND and str(m["spieler_id"]) == "anna":
			stand = m["stand"]
	var uid := "m%d" % (int(stand["naechste_id"]) - 1)
	var back := core.handle(HomeMessage.change(5, "anna", {"art": "zuruecknehmen", "ziel": uid}))
	assert_eq(core.record("anna").wallet.cash, cash, "the purchase came back in full")
	var to_ben := back.filter(func(m: Dictionary) -> bool: return str(m["spieler_id"]) == "ben")
	assert_false(to_ben.is_empty(), "the visitor sees the undo as well")


func test_lamps_hang_from_the_ceiling_above_the_pointer() -> void:
	if not HomeRules.available():
		return
	assert_true(is_equal_approx(HomeRules.ceiling_y("innen/wohnen/loft"), 4.05), "underside")
	var lamp := {}
	for d: Dictionary in HomeRules.catalog()["moebel"]:
		if str(d["id"]) == "pendelleuchte_kugel":
			lamp = d
	assert_true(HomeCeiling.hangs(lamp), "the catalog hangs it up")
	var at := {"pos": Vector3(1.0, 0.05, 2.0), "guides": []}
	at = HomeCeiling.lift(at, 3.65)
	assert_true((at["pos"] as Vector3).is_equal_approx(Vector3(1.0, 3.65, 2.0)), "straight up")
	assert_eq((at["guides"] as Array).size(), 1, "with a plumb line to the floor")
	var node_at := HomeCeiling.node_pos("pendelleuchte_kugel", at["pos"] as Vector3)
	assert_true(is_equal_approx(node_at.y + float(lamp["oberkante"]), 3.65), "top at the ceiling")
	var chair := HomeCeiling.node_pos("stuhl_billig", Vector3(1.0, 0.05, 2.0))
	assert_true(is_equal_approx(chair.y, 0.05), "others stay where they are")
	var box := HomeEditorMarks.box_of(lamp, at["pos"] as Vector3, 0, "", HomeEditorMarks.OK)
	assert_true((box[0] as Vector3).y < 0.1, "its footprint shows on the floor")


func test_a_hanging_lamp_is_picked_where_it_hangs() -> void:
	var defs := {"l": {"montage": "decke", "hoehe": 0.9, "breite": 0.4, "tiefe": 0.4}}
	var p := {"uid": "m1", "teil": "l", "x": 0.0, "y": 3.65, "z": 0.0}
	var ahead := Vector3(0.0, 0.0, -1.0)
	assert_eq(HomeEditorSnap.pick_piece(Vector3(0.0, 3.2, 5.0), ahead, [p], defs), "m1")
	assert_eq(HomeEditorSnap.pick_piece(Vector3(0.0, 3.8, 5.0), ahead, [p], defs), "")
