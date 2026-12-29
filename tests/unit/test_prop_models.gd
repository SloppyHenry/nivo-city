extends "res://tests/test_case.gd"
## Furniture and plants of the groups `props` and `pflanzen` ([PropModels]).

## Road pieces and signals that the map draws itself from streets and crossings.
const MAP_DRAWN: Array[String] = [
	"strasse/ampel",
	"strasse/bahnuebergang",
	"strasse/einmuendung",
	"strasse/gehweg_platte",
	"strasse/kreuzung",
	"strasse/kurve",
	"strasse/strasse_gerade",
	"strasse/strasse_haltelinie",
	"strasse/strasse_zebra",
]


func test_every_model_exists_in_both_looks() -> void:
	for group: String in [PropModels.PROPS, PropModels.PLANTS]:
		var count := 0
		for file: String in DirAccess.get_files_at(BuildingAssets.MODELS_DIR + group):
			var name := file.trim_suffix(".import")
			if not name.ends_with(".glb") or name.ends_with("_neon.glb"):
				continue
			count += 1
			var key := group + "/" + name.get_basename()
			assert_true(BuildingAssets.exists(key + "_neon"), "%s hat eine Neon-Fassung" % key)
		assert_true(count > 20, "Modelle in %s" % group)


func test_successors_exist_and_old_models_are_not_offered() -> void:
	var offered := GreeneryCatalog.all_keys()
	for old: String in PropModels.REPLACED:
		assert_true(BuildingAssets.exists(PropModels.REPLACED[old]), "Nachfolger von %s" % old)
		assert_eq(TreeModels.current(old), PropModels.REPLACED[old], old)
		assert_true(not offered.has(old), "%s nicht mehr im Katalog" % old)
	assert_eq(TreeModels.current("buesche/farn"), "pflanzen/farn", "alter Schlüssel ohne _s0")


func test_planned_models_exist() -> void:
	for prop: String in PropModels.STREET:
		for model: String in PropModels.STREET[prop]:
			assert_true(BuildingAssets.exists("props/" + model), model)
	for key: String in ParkPlanner.models() + FrontYardPlanner.MODELS:
		assert_true(BuildingAssets.exists(key), key)
	for list: Array in GrowthBrush.SPECIES:
		for key: String in list:
			assert_true(BuildingAssets.exists(key), key)


func test_same_spot_same_model() -> void:
	var seen := {}
	for i: int in 60:
		var at := Vector3(i * 7.0, 0.0, i * -3.0)
		var key := PropModels.street_key("poller", at)
		assert_eq(PropModels.street_key("poller", at), key, "gleiche Stelle")
		seen[key] = true
	assert_eq(seen.size(), 5, "alle Sorten kommen vor")
	assert_eq(PropModels.street_key("schild_stop", Vector3.ZERO), "strasse/schild_stop", "Schild")


func test_no_building_tab_offers_them() -> void:
	var tabs := BuildingCatalog.tabs()
	for tab: String in tabs:
		for key: String in tabs[tab]:
			var group := key.get_slice("/", 0)
			assert_true(group != PropModels.PROPS and group != PropModels.PLANTS, key)


func test_glass_stays_clear_and_snow_part_is_left_out() -> void:
	for key: String in ["props/bushaltestelle", "props/gewaechshaus_neon"]:
		var mesh := BuildingAssets.near_mesh(key)
		var clear := 0
		for s: int in mesh.get_surface_count():
			clear += int(PropModels.is_clear_glass(mesh.surface_get_material(s)))
		assert_eq(clear, 1, "%s: eine Glasfläche" % key)
	var bench := StreetFurniture._mesh("props/parkbank_klassisch_neon")
	assert_true(bench.get_aabb().end.y < 0.93, "kein Schneepolster auf der Bank")


func test_everything_for_outdoors_can_be_placed() -> void:
	var offered := GreeneryCatalog.all_keys()
	var groups := [
		"props", "pflanzen", "strasse", "park", "plaetze", "kleinkram", "garten", "baustelle"
	]
	for group: String in groups:
		for file: String in DirAccess.get_files_at(BuildingAssets.MODELS_DIR + group):
			var name := file.trim_suffix(".import")
			var key := group + "/" + name.get_basename()
			if not name.ends_with(".glb") or MAP_DRAWN.has(key) or not TreeModels.offered(key):
				continue
			assert_true(offered.has(key), "%s im Editor" % key)


func test_parking_gear_has_its_own_tab() -> void:
	var tab: Array = GreeneryCatalog.tabs()["Parken"]
	for name: String in [
		"parkschranke", "parkschranke_lang", "parkscheinautomat", "parkschild_frei"
	]:
		for look: String in ["", "_neon"]:
			assert_true(tab.has("props/" + name + look), name + look)
