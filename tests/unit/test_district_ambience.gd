extends "res://tests/test_case.gd"
## Tests for the district ambience: all sound files exist and are registered as CC0 in
## CREDITS.toml; the Rust part tells districts apart on the real map.

const CREDITS := "res://assets/audio/CREDITS.toml"
const AUDIO_ROOT := "res://assets/audio/"


## Every loop and single sound of [DistrictAmbience] loads as a WAV.
func test_all_files_load() -> void:
	for path: String in _paths():
		assert_true(load(path) is AudioStreamWAV, "Klangdatei lädt: %s" % path)


## Every new file has a CREDITS.toml entry with license CC0 and a source URL.
func test_files_are_cc0_in_credits() -> void:
	var entries := _credits()
	for path: String in _paths():
		var key := path.trim_prefix(AUDIO_ROOT)
		assert_true(entries.has(key), "CREDITS-Eintrag fehlt: %s" % key)
		if entries.has(key):
			var e: Dictionary = entries[key]
			assert_eq(e.get("license", ""), "CC0", "Lizenz CC0: %s" % key)
			assert_true(str(e.get("source_url", "")).begins_with("https://"), "Quelle: %s" % key)


## Gains map 1 to the old ambience level and stay silent at 0.
func test_gain_to_db() -> void:
	assert_almost_eq(DistrictAmbience.to_db(1.0), SoundPaths.AMBIENCE_DB, 0.01, "Volle Stärke.")
	assert_almost_eq(DistrictAmbience.to_db(1.0, -16.5), -16.5, 0.01, "Eigener Pegel.")
	assert_eq(DistrictAmbience.to_db(0.0), DistrictAmbience.SILENT_DB, "Stumm.")


## On the city map the towers, the city park and the industry sound different.
func test_districts_on_the_city_map() -> void:
	if not ClassDB.class_exists(DistrictAmbienceMap.NATIVE):
		return
	var plan := StreetPlanData.load_legacy(StreetBuilder.PLAN, GroundHeight.new(), false)
	var native := DistrictAmbienceMap.build(plan, null)
	var towers: Dictionary = native.call(&"sample_at", 0.0, -100.0)
	var park: Dictionary = native.call(&"sample_at", -320.0, 320.0)
	var industry: Dictionary = native.call(&"sample_at", 340.0, -120.0)
	assert_true(float(towers["downtown"]) > 0.9, "Türmeviertel = Innenstadt.")
	assert_true(float(park["park"]) > 0.9, "Stadtpark = Park.")
	assert_true(float(industry["industry"]) > 0.9, "Industrie.")
	var gains: PackedFloat32Array = native.call(
		&"update", -320.0, 320.0, 0.0, 23.0, 0.0, 0.0, "sommer", 0
	)
	assert_eq(gains.size(), DistrictAmbience.LAYERS.size(), "Eine Stärke je Schleife.")


func _paths() -> Array[String]:
	var out: Array[String] = []
	out.append_array(DistrictAmbience.LAYERS)
	out.append_array([SoundPaths.AMB_TRAIN, SoundPaths.AMB_SHIP_HORN, SoundPaths.AMB_OWL])
	return out


## file -> {license, source_url} from the [[asset]] blocks of CREDITS.toml.
func _credits() -> Dictionary:
	var out := {}
	var text := FileAccess.get_file_as_string(CREDITS)
	for block: String in text.split("[[asset]]"):
		var fields := {}
		for line: String in block.split("\n"):
			var parts := line.split("=", true, 1)
			if parts.size() == 2 and not line.strip_edges().begins_with("#"):
				fields[parts[0].strip_edges()] = (
					parts[1].strip_edges().trim_prefix('"').trim_suffix('"')
				)
		if fields.has("file"):
			out[fields["file"]] = fields
	return out
