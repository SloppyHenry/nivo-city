extends "res://tests/test_case.gd"
## The map server (`native/map_mcp`) and the game agree: its embedded catalog is up to date,
## and the town its end-to-end test builds loads in the game, passes the map check and has
## the street heights and crossings the server planned.

const Export := preload("res://tools/map_mcp/catalog_export.gd")
const SAMPLE := "res://tests/data/map_mcp_sample"


func _read(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path)) as Dictionary


## After a change of streets, models or plants: `tools/map_mcp/run_godot_checks.sh export`.
func test_catalog_is_up_to_date() -> void:
	var now: Variant = JSON.parse_string(JSON.stringify(Export.build(), "", true))
	var stored := _read(Export.OUT)
	for k: String in now as Dictionary:
		assert_eq(
			JSON.stringify(stored.get(k), "", true),
			JSON.stringify(now[k], "", true),
			"Katalog %s veraltet: run_godot_checks.sh export" % k
		)


func test_sample_map_loads_and_passes_the_check() -> void:
	var map := MapStore.load_map(SAMPLE)
	assert_true(map != null, "Karte lädt: %s" % str(MapStore.last_errors))
	if map == null:
		return
	assert_eq(map.map_name, "Testhafen", "Name")
	assert_true(map.segments.size() > 30, "Straßen")
	assert_true(map.buildings_placed.size() > 19, "Häuser")
	assert_false(map.terrain.is_empty(), "Gelände")
	for f: Dictionary in MapCheck.run(map):
		assert_true(f["severity"] != &"fehler", "Prüfung: %s" % f["text"])


## Writing the loaded map gives the same format version and features again.
func test_sample_map_round_trip() -> void:
	var d := _read(SAMPLE + "/karte.json")
	var out := MapCodec.to_dict(MapCodec.from_dict(d))
	assert_eq(int(out["version"]), int(d["version"]), "Version")
	assert_eq(str(out.get("braucht")), str(d.get("braucht")), "braucht")
	for k: String in ["knoten", "segmente", "gebaeude", "gruen"]:
		assert_eq((out[k] as Variant).size(), (d[k] as Variant).size(), k)


## The raised street of the sample is a bridge in the game and passes over the road below.
func test_sample_bridge_in_the_game() -> void:
	if not TerrainFollow.native() or not StreetKind.native():
		return
	var map := MapStore.load_map(SAMPLE)
	if map == null:
		return
	var field := TerrainCodec.decode(map.terrain)
	var ground := GroundHeight.new()
	var plan := MapPlan.to_plan(map, ground)
	var follow := TerrainFollow.new()
	follow.set_field(field)
	follow.apply(plan)
	var top := -INF
	for r: StreetPlanData.Poly in plan.roads:
		if r.name != "Hochstraße":
			continue
		for p: Vector3 in r.points:
			top = maxf(top, p.y - field.height_at(p.x, p.z))
	assert_true(top > 6.0, "Hochstraße liegt über dem Gelände")
	assert_eq(TerrainFollow.warnings(plan).size(), 0, "Steigungen in den Grenzen")
