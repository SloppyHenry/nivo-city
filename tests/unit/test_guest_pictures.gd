extends "res://tests/test_case.gd"
## Pictures of single houses beside their furniture list ([GuestPictures]).


func test_every_entry_finds_its_place() -> void:
	var catalog := InteriorCatalog.load_file()
	for key: String in GuestPictures.houses():
		assert_true(catalog.has(key), "%s can be entered" % key)
		var own := GuestPictures.houses()[key] as Dictionary
		var groups := _list(key)
		for o: Array in own.get("tausch", []):
			var at := Vector2(o[1], -float(o[2]))
			assert_true(GuestPictures.swap(groups, int(o[0]), at, str(o[3])), "%s %s" % [key, o])
			assert_true(HomePictures.texture(str(o[3])) != null, str(o[3]))
			assert_true(_fits(str(groups.back()["teil"]), str(o[3])), "format of %s" % key)
		for o: Array in own.get("dazu", []):
			assert_true(ResourceLoader.exists(InteriorPiece.path(str(o[0]))), str(o[0]))
			assert_true(HomePictures.texture(str(o[1])) != null, str(o[1]))


func test_swap_changes_one_frame_and_keeps_the_rest() -> void:
	var key := "stadtbauten/diner"
	var before := _list(key)
	var after := GuestPictures.hung(key, _list(key))
	assert_eq(_count(after), _count(before), "no piece comes or goes")
	var there := after.filter(func(g: Dictionary) -> bool: return g["motiv"] == "fund_seerosen")
	assert_eq(there.size(), 1)
	assert_true(not GuestPictures.swap(after, 7, Vector2.ZERO, "koi"), "no such floor")


func test_museum_shows_all_eighteen_with_their_titles() -> void:
	var groups := GuestPictures.hung("wahrzeichen/museum", [])
	var motifs := groups.map(func(g: Dictionary) -> String: return g["motiv"])
	for m: String in motifs:
		if not m.begins_with("schild_"):
			assert_true(motifs.has("schild_" + m.trim_suffix("_museum")), "title of %s" % m)
	var found := motifs.filter(func(m: String) -> bool: return m.begins_with("fund_"))
	assert_eq(found.size(), 18)
	assert_eq(GuestPictures.hung("wahrzeichen/konzerthaus", []).size(), 0, "other houses: none")


func _list(key: String) -> Array[Dictionary]:
	var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate()
	var groups := HouseList.read(GlbMeta.extras(root))
	root.free()
	return groups


func _count(groups: Array[Dictionary]) -> int:
	var sum := 0
	for g: Dictionary in groups:
		sum += (g["xfs"] as Array).size()
	return sum


func _fits(piece: String, motif: String) -> bool:
	return HomePictures.choices(piece).any(
		func(m: Dictionary) -> bool: return str(m["id"]) == motif
	)
