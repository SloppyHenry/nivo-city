extends "res://tests/test_case.gd"
## Signs on house walls in the map editor ([WallMount]): snapping, height, saving, demolition.

const SIGN := "props/parkschild_wand"
## A house from (0, 0) to (20, 10).
const HOUSE: PackedVector2Array = [Vector2(0, 0), Vector2(20, 0), Vector2(20, 10), Vector2(0, 10)]


func before_each() -> void:
	var box := BoxMesh.new()  # stands on the right half of its plot
	box.size = Vector3(10, 12, 10)
	WallMount._solids["test/kasten"] = box.generate_triangle_mesh()


func _house() -> GlbPlacement:
	var h := GlbPlacement.new()
	h.group = "test"
	h.model = "kasten"
	h.transform = Transform3D(Basis(), Vector3(15, 0, 5))
	h.footprint = HOUSE
	return h


func _at(p: Vector2, height: float = 2.0) -> Dictionary:
	return WallMount.place(SIGN, p, [_house()] as Array[GlbPlacement], height, false)


## Where the front (local −Z) of a placed object looks.
static func _front(s: Dictionary) -> Vector2:
	var o := {"key": SIGN, "x": s["pos"].x, "z": s["pos"].y, "rot": s["rot"], "y": s["y"]}
	var f := -GreeneryGenerator.to_transform(o).basis.z
	return Vector2(f.x, f.z).normalized()


func test_only_signs_without_a_foot_hang() -> void:
	for name: String in PropModels.WALL:
		for look: String in ["", "_neon"]:
			var key := "props/" + name + look
			assert_true(BuildingAssets.exists(key), key)
			assert_true(WallMount.applies(key), key)
			assert_false(SolidShapes.wanted(key), "%s hält niemanden auf" % key)
	for key: String in ["props/parkschild_frei", "props/parkschild_aufsatz", "baeume/linde", ""]:
		assert_false(WallMount.applies(key), key)


func test_it_hangs_on_the_nearest_wall_and_looks_away() -> void:
	for c: Array in [
		[Vector2(15, -2), Vector2(15, 0), Vector2(0, -1)],
		[Vector2(15, 1), Vector2(15, 0), Vector2(0, -1)],
		[Vector2(23, 5), Vector2(20, 5), Vector2(1, 0)],
		[Vector2(13, 13), Vector2(13, 10), Vector2(0, 1)],
		[Vector2(8, 5), Vector2(10, 5), Vector2(-1, 0)],
	]:
		var s := _at(c[0])
		assert_true(s["ok"], str(c[0]))
		assert_true((s["pos"] as Vector2).distance_to(c[1]) < 0.05, "%s: %s" % [c[0], s["pos"]])
		assert_true(_front(s).distance_to(c[2]) < 0.01, "Schauseite bei %s" % c[0])


func test_it_stays_clear_of_the_corners() -> void:
	var half := BuildingAssets.rect(SIGN).size.x * 0.5
	assert_true(half > 1.0)
	assert_true(absf(float(_at(Vector2(19.9, -1))["pos"].x) - (20.0 - half)) < 0.01)


func test_a_ledge_carries_the_sign_and_a_mast_does_not() -> void:
	var wall: Array[Vector2] = [Vector2(5.0, 0.0), Vector2(5.0, 0.5), Vector2(5.0, 1.0)]
	var ledge: Array[Vector2] = [Vector2(4.5, 0.0), Vector2(4.5, 1.0)]
	assert_eq(WallMount._support(ledge + wall), 4.5)
	var mast: Array[Vector2] = [Vector2(1.0, 0.5), Vector2(1.0, 0.5), Vector2(1.0, 0.5)]
	assert_eq(WallMount._support(mast + wall), 5.0)
	assert_eq(WallMount._support(mast), INF)


func test_without_a_wall_only_freely() -> void:
	assert_false(_at(Vector2(100, 100))["ok"])
	assert_false(_at(Vector2(15, -2), 20.0)["ok"], "über dem Dach")
	var none: Array[GlbPlacement] = []
	var s := WallMount.place(SIGN, Vector2(5, 5), none, NAN, true)
	assert_true(s["ok"])
	assert_eq(s["pos"], Vector2(5, 5))
	assert_eq(s["y"], PropModels.wall_height(SIGN))
	assert_eq(s["rot"], 0.0)
	assert_eq(WallMount.place(SIGN, Vector2(5, 5), none, NAN, true, 45.0)["rot"], 45.0)


func test_r_changes_the_height() -> void:
	var usual := PropModels.wall_height(SIGN)
	assert_eq(WallMount.next_height(SIGN, NAN, false), usual + WallMount.STEP)
	assert_eq(WallMount.next_height(SIGN, 5.0, true), 5.0 + WallMount.FINE_STEP)
	assert_eq(WallMount.next_height(SIGN, WallMount.MAX_HEIGHT, false), WallMount.MIN_HEIGHT)
	assert_eq(_at(Vector2(15, -2), 3.0)["y"], 3.0)


func test_video_boards_hang_high_and_only_where_they_fit() -> void:
	var board := "bildschirme/quer_6x4_nudeln"
	var houses := [_house()] as Array[GlbPlacement]
	var s := WallMount.place(board, Vector2(15, -2), houses, 0.5, false)
	assert_true(s["ok"])
	assert_true((s["pos"] as Vector2).distance_to(Vector2(15, 0)) < 0.05, str(s["pos"]))
	var wide := WallMount.place(
		"bildschirme/quer_24x12_wellen", Vector2(15, -2), houses, 0.0, false
	)
	assert_false(wide["ok"], "breiter als die Wand")
	assert_eq(WallMount.next_height(board, 8.0, false), 8.0 + WallMount.BOARD_STEP)
	assert_eq(WallMount.next_height(board, 40.0, true), 40.0 + WallMount.STEP)
	assert_eq(WallMount.next_height(board, 119.0, false), WallMount.MIN_HEIGHT)


func test_a_roof_board_stands_on_the_roof() -> void:
	var houses := [_house()] as Array[GlbPlacement]
	var s := WallMount.on_top(Vector2(15, 2), houses, NAN)
	assert_true(s["ok"])
	assert_almost_eq(float(s["y"]), 6.0, 0.02)
	assert_true(_front(s).distance_to(Vector2(0, -1)) < 0.01, "schaut über die nächste Kante")
	assert_eq(WallMount.on_top(Vector2(15, 2), houses, 45.0)["rot"], 45.0)
	assert_false(WallMount.on_top(Vector2(50, 2), houses, NAN)["ok"], "kein Haus")


func test_the_editor_shows_a_form_and_offers_its_motifs() -> void:
	var key := "bildschirme/hoch_8x16_burger"
	assert_eq(ModelForms.form_of(key), "bildschirme/hoch_8x16")
	assert_eq(ModelForms.version_label(key), "Burger")
	assert_eq(ScreenBoards.MOTIFS.size(), BroadwayScreens.CHANNELS.size())
	for motif: String in ScreenBoards.MOTIFS:
		assert_true(BroadwayScreens.CHANNELS.has(motif), motif)
	for colour: String in ScreenBoards.TICKERS:
		assert_true(ResourceLoader.exists(BroadwayScreens.DIR + "ticker_%s.png" % colour), colour)
	for form: String in ScreenBoards.FORMS:
		assert_true(ResourceLoader.exists("res://assets/models/bildschirme/%s.glb" % form), form)
	var cards := BuildDockItems.green_items(false, true, {"bildschirme/hoch_8x16": key}).filter(
		func(it: Dictionary) -> bool: return it["kind"] == "Bildschirme"
	)
	assert_eq(cards.size(), ScreenBoards.FORMS.size(), "eine Karte je Form")
	assert_true(cards.any(func(it: Dictionary) -> bool: return it["key"] == key), "gewähltes Motiv")
	assert_eq(ModelForms.form_of("baeume/turmbaum_gruen"), "baeume/turmbaum")
	assert_eq(ModelForms.form_of("props/parkbank_modern"), "")


func test_every_board_is_offered_and_shows_the_programme() -> void:
	var keys: Array[String] = []
	keys.assign(GreeneryCatalog.tabs()["Bildschirme"])
	assert_eq(keys.size(), 10 * ScreenBoards.MOTIFS.size() + ScreenBoards.TICKERS.size())
	for key: String in keys:
		assert_true(WallMount.applies(key) != ScreenBoards.on_roof(key), key)
		for mesh: Mesh in [BuildingAssets.near_mesh(key), BuildingAssets.far_mesh(key)]:
			ScreenBoards.dress(key, mesh)
			var lit := 0
			for i: int in mesh.get_surface_count():
				lit += int(mesh.surface_get_material(i) == ScreenBoards.materials(key)[0])
			assert_eq(lit, 1, "%s: eine Bildfläche je Stufe" % key)


func test_height_is_part_of_the_map() -> void:
	var o := {"key": SIGN, "x": 1.0, "z": 2.0, "rot": 0.0, "scale": 1.0, "y": 4.5}
	assert_eq(GreeneryGenerator.to_transform(o).origin, Vector3(1.0, 4.5, 2.0))
	assert_eq(MapValidator._object(o).size(), 0)
	o["y"] = "hoch"
	assert_eq(MapValidator._object(o).size(), 1)
	o["y"] = 4.5
	var higher := o.duplicate()
	higher["y"] = 9.0
	assert_true(HouseSync.green_sig(o) != HouseSync.green_sig(higher), "zwei übereinander")
	var p := HouseSync.make_green(o)
	p.transform.origin.y += 12.0  # terrain
	assert_eq(HouseSync.green_sig_of(p), HouseSync.green_sig(o))


func test_signs_go_with_their_house() -> void:
	var map := MapData.new()
	for c: Array in [
		[SIGN, 10.0, -0.03, 0.0],
		[SIGN, 10.0, -0.9, 0.0],  # on a ledge
		["props/parkschild_frei", 10.0, -0.03, 0.0],
		[SIGN, 10.0, -3.0, 0.0],
		[SIGN, 10.0, -0.9, 180.0],  # on the house across
	]:
		map.greenery_objects.append({"key": c[0], "x": c[1], "z": c[2], "rot": c[3]})
	var found := {"houses": [_house()], "kit": [], "props": [], "green": []}
	RoadBlockers.remove_from_map(map, found)
	assert_eq(map.greenery_objects.size(), 3, "nur die Schilder an der Wand fallen weg")
	assert_eq(str(map.greenery_objects[0]["key"]), "props/parkschild_frei")
	assert_eq(float(map.greenery_objects[1]["z"]), -3.0)
	assert_eq(float(map.greenery_objects[2]["rot"]), 180.0)
