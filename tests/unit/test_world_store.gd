extends "res://tests/test_case.gd"
## World state of the server, call parameters and map search.

var _root_before: String = ""


func before_each() -> void:
	_root_before = WorldStore.root
	WorldStore.root = "user://server_test"
	_wipe()


func after_each() -> void:
	_wipe()
	WorldStore.root = _root_before


func _wipe() -> void:
	var dir := WorldStore.root.path_join("welt")
	if DirAccess.dir_exists_absolute(dir):
		for file: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(file))
		DirAccess.remove_absolute(dir)


func _core_with_anna() -> ServerCore:
	var core := ServerCore.new()
	core.handle(GameMessage.hello(1, "anna", "Anna"))
	core.tick(90.0)
	core.record("anna").wallet.book(15, "test", 0.0)
	core.handle(GameMessage.movement(2, "anna", Vector2(4.0, -2.0), 1.0, 1))
	return core


func test_round_trip_keeps_money_clock_and_spot() -> void:
	assert_true(WorldStore.write("welt", WorldStore.capture(_core_with_anna())))
	var core := ServerCore.new()
	WorldStore.apply(core, WorldStore.read("welt"))
	var anna := core.record("anna")
	assert_eq(anna.name, "Anna")
	assert_eq(anna.wallet.cash, 215)
	assert_false(anna.connected)
	assert_eq(anna.spot_dict(), {"x": 4.0, "z": -2.0, "yaw": 1.0, "modus": 1})
	assert_almost_eq(core.clock.seconds, 90.0)


func test_broken_file_is_set_aside() -> void:
	WorldStore.write("welt", WorldStore.capture(_core_with_anna()))
	var f := FileAccess.open(WorldStore.path("welt"), FileAccess.WRITE)
	f.store_string("{kaputt")
	f.close()
	assert_eq(WorldStore.read("welt"), {})
	assert_false(FileAccess.file_exists(WorldStore.path("welt")))
	assert_true(
		FileAccess.file_exists(WorldStore.root.path_join("welt").path_join(WorldStore.BROKEN))
	)


func test_broken_entries_give_defaults() -> void:
	var core := ServerCore.new()
	WorldStore.apply(core, {"uhr": 7, "spieler": {"anna": {"geld": "viel"}, "ben": 3, "": {}}})
	assert_eq(core.records().size(), 1)
	assert_eq(core.record("anna").wallet.cash, 200)
	assert_eq(core.record("anna").spot_dict(), {})


func test_bad_world_name_writes_nothing() -> void:
	assert_eq(WorldStore.path("../weg"), "")
	assert_false(WorldStore.write("../weg", {}))


func test_host_saves_and_loads_the_world() -> void:
	var host := GameHost.new()
	host.setup(null)
	host.load_world("welt", {"name": "Neontal"})
	assert_eq(host.listen(0), OK)
	assert_true(host.port() > 0)
	host.close()
	assert_eq(WorldStore.read("welt")["karte"]["name"], "Neontal")
	host.free()


func test_server_args() -> void:
	var args := ServerArgs.parse(
		["--server", "--port", "25000", "--karte", "meine", "--tls", "--max", "4"]
	)
	assert_eq(args.error, "")
	assert_eq(args.port, 25000)
	assert_eq(args.map_id, "meine")
	assert_eq(args.world, "meine")
	assert_eq(args.max_guests, 4)
	assert_true(args.tls)
	assert_eq(ServerArgs.parse(["--server"]).world, "neontal")
	for bad: Array in [["--port", "x"], ["--karte", "../x"], ["--max", "0"], ["--foo"], ["--welt"]]:
		assert_true(ServerArgs.parse(bad).error != "", str(bad))


func test_map_match_by_checksum() -> void:
	var map := MapStore.load_map(MapSource.NEONTAL_DIR)
	var ref := SaveGame.map_ref("", map.map_name)
	assert_eq(MapMatch.find(ref), MapSource.NEONTAL_DIR)
	ref["pruefsumme"] = "anders"
	assert_eq(MapMatch.find(ref), "")
	assert_eq(MapMatch.find({}), "")
	assert_true(MapMatch.mismatch_text(ref).contains(map.map_name))


func test_legacy_json_is_migrated() -> void:
	var dir := WorldStore.root.path_join("alt")
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(dir.path_join(WorldStore.LEGACY), FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": WorldStore.VERSION, "spieler": {"p1": {"geld": 7}}}))
	f.close()
	var data := WorldStore.read("alt")
	assert_eq(int(data["spieler"]["p1"]["geld"]), 7)
	assert_true(FileAccess.file_exists(dir.path_join(WorldStore.LEGACY_DONE)))
	assert_eq(int(WorldStore.read("alt")["spieler"]["p1"]["geld"]), 7)


func test_state_is_kept_before_homes_are_converted() -> void:
	var home := {"typ": "innen/wohnen/loft", "rev": 3, "moebel": []}
	var state := {"version": 1, "spieler": {}, "wohnungen": {"eintraege": {"anna": home}}}
	assert_true(WorldStore.write("welt", state))
	var size := WorldStore._rebuild_to(state["wohnungen"])
	var data := WorldStore.read("welt")
	var copy := WorldStore.path("welt").get_base_dir().path_join(WorldStore.BEFORE_REBUILD % size)
	# Only a game that knows larger rooms converts; without `masse` there is nothing to keep.
	assert_eq(FileAccess.file_exists(copy), size > 0)
	if size == 0:
		return
	var raw := WorldStoreNative.read(ProjectSettings.globalize_path(copy))
	assert_eq(JSON.parse_string(raw), data, "Sicherung lesbar und vollständig")
	var core := ServerCore.new()
	WorldStore.apply(core, data)
	assert_true(WorldStore.write("welt", WorldStore.capture(core)))
	assert_eq(WorldStore._rebuild_to(WorldStore.read("welt")["wohnungen"]), 0, "nur einmal")
	assert_eq(WorldStoreNative.read(ProjectSettings.globalize_path(copy)), raw, "bleibt unberührt")


func test_nothing_to_keep_without_homes() -> void:
	assert_eq(WorldStore._rebuild_to(null), 0)
	assert_eq(WorldStore._rebuild_to({}), 0)
	assert_eq(WorldStore._rebuild_to({"eintraege": {}}), 0)
