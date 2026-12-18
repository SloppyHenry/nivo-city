extends "res://tests/test_case.gd"
## Tests for the Godot editor tooling: NightLookConfig defaults, manual node
## serialization round-trips, studio catalogs and map discovery.


func test_night_look_defaults_match_environment() -> void:
	var cfg := load("res://resources/config/night_look_default.tres") as NightLookConfig
	assert_true(cfg != null, "night_look_default.tres lädt als NightLookConfig")
	assert_eq(cfg.sky_color, NeonPalette.NIGHT_SKY, "Himmelfarbe unverändert")
	assert_almost_eq(cfg.glow_intensity, NightEnvironment.BASE_GLOW_INTENSITY, 0.001, "Glow-Basis")
	assert_almost_eq(cfg.glow_threshold, NightEnvironment.GLOW_THRESHOLD, 0.001, "Glow-Schwelle")
	assert_almost_eq(cfg.moon_energy, NightEnvironment.MOON_ENERGY, 0.001, "Mondlicht-Energie")
	assert_almost_eq(cfg.fog_depth_curve, NightEnvironment.FOG_DEPTH_CURVE, 0.001, "Nebelkurve")


func test_editor_building_node_roundtrip() -> void:
	var node := EditorBuildingNode.new()
	var src: Dictionary = {"key": "hochhaeuser/artdeco", "x": 42.5, "z": -18.25, "rot": 90.0}
	node.apply_entry(src)
	var out := node.to_entry()
	assert_eq(str(out["key"]), "hochhaeuser/artdeco", "Modellschlüssel erhalten")
	assert_almost_eq(float(out["x"]), 42.5, 0.01, "X erhalten")
	assert_almost_eq(float(out["z"]), -18.25, 0.01, "Z erhalten")
	assert_almost_eq(float(out["rot"]), 90.0, 0.01, "Drehung erhalten")
	node.free()


func test_editor_prop_node_roundtrip() -> void:
	var node := EditorPropNode.new()
	var src: Dictionary = {
		"typ": "schild", "x": 12.0, "z": -34.5, "rot": -90.0, "text": "NIVO"
	}
	node.apply_entry(src)
	var out := node.to_entry()
	assert_eq(str(out["typ"]), "schild", "Prop-Typ erhalten")
	assert_eq(str(out.get("text", "")), "NIVO", "Schild-Text erhalten")
	assert_almost_eq(float(out["x"]), 12.0, 0.01, "Prop X erhalten")
	assert_almost_eq(float(out["z"]), -34.5, 0.01, "Prop Z erhalten")
	node.free()


func test_editor_discovery_lists_non_empty() -> void:
	var maps := EditorCitySync.map_directories()
	assert_true(maps.size() >= 1, "Mindestens eine gebündelte Karte gefunden")
	assert_true(CarStudio.available_vehicles().size() >= 1, "Fahrzeug-Katalog nicht leer")
	assert_true(InteriorStudio.available_keys().size() >= 1, "Innenraum-Katalog nicht leer")
	assert_true(AssetGallery.available_categories().size() >= 1, "Asset-Galerie-Ordner nicht leer")
