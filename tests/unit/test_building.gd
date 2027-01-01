extends "res://tests/test_case.gd"
## Tests rund um building (zusammengelegt aus 2 Dateien).

# --- building_entrances --------------------------------------------


## A canopy on the -z side (Blender +y) is cut off, the other sides stay.
func test_body_rect_cuts_canopy_side() -> void:
	var box := AABB(Vector3(-14, 0, -16.5), Vector3(28, 300, 30.5))
	var e: Array[Dictionary] = [{"pos": Vector3(0, 0.5, -14), "dir": Vector2(0, -1)}]
	var r := BuildingEntrances.body_rect(box, e)
	assert_eq(r, Rect2(-14, -14, 28, 28))


## Blender axes become Godot axes; door names become node suffixes once.
func test_read_converts_axes_and_doors() -> void:
	var root := Node3D.new()
	root.set_meta(
		&"extras",
		{
			"eingaenge_json":
			(
				'[{"art": "lobby", "x": 1.0, "y": 14.0, "z": 0.5, "breite_m": 6.0,'
				+ ' "richtung": [0, 1, 0], "tueren": ["tuer_eingang_l", "tuer_eingang_r"]},'
				+ ' {"art": "drehtuer", "x": 0.0, "y": 14.0, "z": 0.5, "breite_m": 3.0,'
				+ ' "richtung": [0, 1, 0], "tueren": ["drehtuer", "tuer_eingang_l"]}]'
			)
		}
	)
	var e := BuildingEntrances.read(root)
	assert_eq(e.size(), 2)
	assert_eq(e[0]["pos"], Vector3(1, 0.5, -14))
	assert_eq(e[0]["dir"], Vector2(0, -1))
	var s := BuildingEntrances.door_suffixes(e)
	assert_eq(s, PackedStringArray(["_tuer_eingang_l", "_tuer_eingang_r", "_drehtuer"]))
	root.free()


## Real skyscraper: footprint is the 28 m tower without its 2.5 m canopy.
func test_skyscraper_rect_without_canopy() -> void:
	var r := BuildingAssets.rect("wolkenkratzer/wk_nadel")
	# 28 m body plus the cozy cornices (about 0.5 m per side)
	assert_true(absf(r.size.y - 28.0) < 1.5, "Tiefe %.2f" % r.size.y)
	assert_eq(BuildingAssets.entrances("wolkenkratzer/wk_nadel").size(), 2)


# --- building_filler -----------------------------------------------
# Tests for the district filler (BuildingFiller) and the catalog categories.

const RECT := Rect2(-5, -4, 10, 8)


func _road(half: float = 10.0, z: float = 0.0) -> BuildingSnap.Band:
	return BuildingSnap.Band.new(Vector2(0, z), Vector2(200, z), half)


func _box(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array(
		[r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	)


func _run(
	area: Rect2, keys: Array[String], bands: Array[BuildingSnap.Band], opts: Dictionary
) -> Array[Dictionary]:
	var rects := {}
	for k: String in keys:
		rects[k] = RECT
	var taken: Array[PackedVector2Array] = []
	return BuildingFiller.fill(_box(area), keys, rects, bands, taken, opts)


func _sig(out: Array[Dictionary]) -> String:
	var parts: PackedStringArray = []
	for e: Dictionary in out:
		parts.append("%s@%.1f,%.1f" % [e["key"], e["x"], e["z"]])
	return ",".join(parts)


func test_seed_is_deterministic_and_varies() -> void:
	var keys: Array[String] = ["a/x", "a/y", "a/z"]
	var bands: Array[BuildingSnap.Band] = [_road()]
	var a := _run(Rect2(0, -60, 200, 120), keys, bands, {"seed": 7})
	var b := _run(Rect2(0, -60, 200, 120), keys, bands, {"seed": 7})
	var c := _run(Rect2(0, -60, 200, 120), keys, bands, {"seed": 8})
	assert_eq(_sig(a), _sig(b))
	assert_true(_sig(a) != _sig(c))


func test_no_same_model_next_to_each_other_on_street_side() -> void:
	var keys: Array[String] = ["a/x", "a/y", "a/z"]
	var bands: Array[BuildingSnap.Band] = [_road()]
	var out := _run(Rect2(0, 0, 200, 25), keys, bands, {"seed": 3})
	assert_true(out.size() > 6)
	var row: Array[Dictionary] = []
	for e: Dictionary in out:
		if absf(float(e["z"]) - 14.1) < 0.5:
			row.append(e)
	for i: int in range(1, row.size()):
		assert_true(row[i]["key"] != row[i - 1]["key"])


func test_fills_block_interior() -> void:
	var keys: Array[String] = ["a/x", "a/y"]
	var bands: Array[BuildingSnap.Band] = [_road(5.0, 0.0), _road(5.0, 120.0)]
	var out := _run(Rect2(0, 0, 200, 120), keys, bands, {"seed": 1})
	var inner := 0
	for e: Dictionary in out:
		if absf(float(e["z"]) - 60.0) < 30.0:
			inner += 1
	assert_true(inner >= 4)


func test_result_is_free_and_not_overlapping() -> void:
	var keys: Array[String] = ["a/x", "a/y"]
	var bands: Array[BuildingSnap.Band] = [_road(5.0, 0.0), _road(5.0, 120.0)]
	var out := _run(Rect2(0, 0, 200, 120), keys, bands, {"seed": 5})
	var polys: Array[PackedVector2Array] = []
	for e: Dictionary in out:
		var poly := BuildingSnap.footprint(Vector2(e["x"], e["z"]), e["rot"], RECT)
		assert_false(BuildingSnap.collides(poly, bands))
		assert_false(GlbPlacement.overlaps(poly, polys))
		polys.append(poly)


func test_important_street_prefers_tall_models() -> void:
	var keys: Array[String] = ["a/low", "a/low2", "a/tall", "a/tall2"]
	var info := {
		"a/low": {"h": 8.0}, "a/low2": {"h": 9.0}, "a/tall": {"h": 80.0}, "a/tall2": {"h": 81.0}
	}
	var bands: Array[BuildingSnap.Band] = [_road(20.0, 0.0), _road(6.0, 400.0)]
	var out := _run(Rect2(0, -40, 200, 480), keys, bands, {"seed": 2, "info": info})
	var wide := 0.0
	var wide_all := 0.0
	var narrow := 0.0
	var narrow_all := 0.0
	for e: Dictionary in out:
		var tall: bool = str(e["key"]).begins_with("a/tall")
		if absf(float(e["z"])) < 60.0:
			wide_all += 1.0
			wide += 1.0 if tall else 0.0
		elif absf(float(e["z"]) - 400.0) < 60.0:
			narrow_all += 1.0
			narrow += 1.0 if tall else 0.0
	assert_true(wide_all > 4.0 and narrow_all > 4.0)
	assert_true(wide / wide_all > narrow / narrow_all)


func test_corner_building_at_junction() -> void:
	var keys: Array[String] = ["a/x", "a/eck"]
	var bands: Array[BuildingSnap.Band] = [
		BuildingSnap.Band.new(Vector2(-100, 0), Vector2.ZERO, 8.0),
		BuildingSnap.Band.new(Vector2.ZERO, Vector2(100, 0), 8.0),
		BuildingSnap.Band.new(Vector2(0, -100), Vector2.ZERO, 8.0),
		BuildingSnap.Band.new(Vector2.ZERO, Vector2(0, 100), 8.0),
	]
	var info := {"a/x": {"h": 10.0}, "a/eck": {"h": 10.0, "corner": true}}
	var out := _run(Rect2(-100, -100, 200, 200), keys, bands, {"seed": 4, "info": info})
	var eck := 0
	for e: Dictionary in out:
		if e["key"] == "a/eck":
			eck += 1
	assert_true(eck >= 1)


func test_categories_cover_whole_catalog() -> void:
	var tabs := BuildingCatalog.tabs()
	var seen := {}
	for area: String in tabs:
		for key: String in tabs[area]:
			seen[key] = BuildingCatalog.category_of(key)
	# incl. both cinemas, cozy justiz, fahrzeughandel, kirche_2, nachtleben, parken, wachen, harbour,
	# canal footbridge, airport, ortsbau, power station and its ruin, rides,
	# observatory, shop houses; home versions of shops have no card
	assert_eq(seen.size(), 360)
	for key: String in seen:
		assert_true(BuildingCatalog.CATEGORIES.has(seen[key]))
	assert_eq(BuildingCatalog.category_of("hochhaeuser/artdeco"), "Hochhaus")
	assert_eq(BuildingCatalog.category_of("wahrzeichen/rathaus"), "Wahrzeichen")
	assert_eq(BuildingCatalog.category_of("justiz/gericht"), "Öffentlich")
	assert_eq(BuildingCatalog.label_of("justiz/gefaengnis_tor"), "Gefängnis Tor")


func test_labels() -> void:
	assert_eq(BuildingCatalog.label_of("altstadt/haus_erker"), "Haus Erker")
	assert_eq(BuildingCatalog.label_of("stadtbauten/buero_mittel"), "Büro Mittel")
	assert_eq(BuildingCatalog.area_label("BRUECKENVIERTEL"), "Brückenviertel")
	assert_eq(BuildingCatalog.area_label("INDUSTRIE_OST"), "Industrie Ost")
	assert_eq(BuildingCatalog.area_label("TÜRMEVIERTEL"), "Türmeviertel")
	assert_true(BuildingCatalog.is_corner("altstadt/eckhaus_90"))
	assert_false(BuildingCatalog.is_corner("altstadt/haus_bar"))
