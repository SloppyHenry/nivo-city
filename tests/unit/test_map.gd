extends "res://tests/test_case.gd"
## Tests rund um map (zusammengelegt aus 2 Dateien).

# --- map_bundle ----------------------------------------------------
# Map bundle `.npkarte` for uploading in the server admin.


func test_pack_and_unpack_roundtrip() -> void:
	var dir := MapSource.NEONTAL_DIR
	var bundle := MapBundle.pack(dir, "neontal")
	assert_eq(bundle.get("format"), MapBundle.FORMAT)
	var files := MapBundle.unpack(bundle)
	var raw := FileAccess.get_file_as_bytes(dir.path_join(MapData.FILE))
	assert_eq(files.get(MapData.FILE), raw)


func test_unpack_rejects_foreign_files() -> void:
	var bundle := {
		"format": MapBundle.FORMAT, "version": 1, "dateien": {"karte.json": "", "boese.gd": ""}
	}
	assert_true(MapBundle.unpack(bundle).is_empty())
	assert_true(MapBundle.unpack({"format": "x"}).is_empty())


func test_export_writes_file() -> void:
	var path := MapBundle.export(MapSource.NEONTAL_DIR, "test_export")
	assert_true(FileAccess.file_exists(path))
	DirAccess.remove_absolute(path)


func test_pack_without_map_is_empty() -> void:
	assert_true(MapBundle.pack("user://gibt_es_nicht", "x").is_empty())


# --- map_check -----------------------------------------------------
# "Ready to play?" check with a deliberately broken map and budget comparison.


func _base() -> MapData:
	var m := MapTemplates.create(&"hauptachsen", 1, 11, "Prüfung")
	m.buildings_placed = []
	for i: int in 25:
		m.buildings_placed.append({"key": "haeuser/test", "x": float(i * 4), "z": 20.0, "rot": 0.0})
	return m


func _ids(list: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for e: Dictionary in list:
		out.append(str(e.get("id", "")))
	return out


func test_clean_cross_has_no_errors() -> void:
	var list := MapCheck.run(_base())
	assert_false(MapCheck.has_errors(list))
	assert_false(_ids(list).has("kein_start"))
	assert_false(_ids(list).has("getrennte_teile"))
	assert_false(_ids(list).has("zu_wenig_haeuser"))


func test_broken_map_finds_all_categories() -> void:
	var m := _base()
	m.player_start = {"x": 100.0, "z": 100.0, "rot": 0.0}
	m.nodes.append({"id": 100, "x": 2500.0, "z": 2500.0, "y": 0.0})
	m.nodes.append({"id": 101, "x": 2540.0, "z": 2500.0, "y": 0.0})
	m.segments.append(
		{
			"id": 999,
			"a": 100,
			"b": 101,
			"class": "MAIN",
			"kind": "strasse",
			"name": "Insel",
			"points": []
		}
	)
	m.nodes[6]["y"] = 90.0
	m.max_grade = [0.05, 0.06, 0.08, 0.08, 0.10, 0.10, 0.12, 0.14, 0.25, 0.05, 0.06, 0.70]
	m.cul_de_sacs = []
	m.gates = []
	m.buildings_placed = m.buildings_placed.slice(0, 3)
	for i: int in 400:
		m.segments.append(
			{
				"id": 1000 + i,
				"a": 0,
				"b": 1,
				"class": "MAIN",
				"kind": "strasse",
				"name": "Budget",
				"points": []
			}
		)
	var list := MapCheck.run(m)
	var ms := _fastest_check(m, -1)
	print("B6 CHECK ms=%.2f" % ms)
	assert_true(ms < 200.0, "Prüfung zu langsam: %.1f ms" % ms)
	var ids := _ids(list)
	assert_true(ids.has("kein_start"), str(ids))
	assert_true(ids.has("getrennte_teile"), str(ids))
	assert_true(ids.has("zu_steil"), str(ids))
	assert_true(ids.has("lose_enden"), str(ids))
	assert_true(ids.has("zu_wenig_haeuser"), str(ids))
	assert_true(ids.has("budget"), str(ids))
	assert_true(MapCheck.has_errors(list))
	for e: Dictionary in list:
		assert_true(str(e.get("text", "")).length() > 0)
		assert_true(e.get("where") is Vector2)


func test_start_on_small_island_still_reports_split_network() -> void:
	var m := _base()
	m.player_start = {"x": 2520.0, "z": 2500.0, "rot": 0.0}
	m.nodes.append({"id": 100, "x": 2500.0, "z": 2500.0, "y": 0.0})
	m.nodes.append({"id": 101, "x": 2540.0, "z": 2500.0, "y": 0.0})
	m.segments.append(
		{
			"id": 999,
			"a": 100,
			"b": 101,
			"class": "MAIN",
			"kind": "strasse",
			"name": "Insel",
			"points": []
		}
	)
	assert_true(_ids(MapCheck.run(m)).has("getrennte_teile"))


func test_cross_is_playable_and_neontal_check_is_fast() -> void:
	assert_false(
		MapCheck.has_errors(MapCheck.run(MapTemplates.create(&"hauptachsen", 1, 3, "Test")))
	)
	var m := MapStore.load_map(MapSource.NEONTAL_DIR)
	var list := MapCheck.run(m, 2900)
	var ms := _fastest_check(m, 2900)
	assert_true(ms < 200.0, "Neontal-Prüfung zu langsam: %.1f ms" % ms)
	assert_true(list is Array[Dictionary])
	for e: Dictionary in list:
		assert_true(e.get("severity") == &"fehler" or e.get("severity") == &"hinweis")


func test_budget_is_calibrated_and_text_is_german() -> void:
	var m := MapStore.load_map(MapSource.NEONTAL_DIR)
	var values: Dictionary = MapBudget.measure(m, 2900)
	var total := float(values["werte"].get("gesamt", 0.0))
	assert_true(total > 65.0 and total < 90.0, "Budget %.1f %% nicht bei ~80%%" % total)
	assert_true(str(values.get("text", "")).begins_with("Budget "))
	assert_true(str(MapBudget.text_for({"gesamt": 50.0, "gebaeude": 1.0})).contains("50 %"))


## Best of three runs (ms): a loaded build machine slows a single one down.
func _fastest_check(m: MapData, generated: int) -> float:
	var best := INF
	for i: int in 3:
		var t0 := Time.get_ticks_usec()
		MapCheck.run(m, generated)
		best = minf(best, float(Time.get_ticks_usec() - t0) / 1000.0)
	return best
