extends "res://tests/test_case.gd"
## Tests für GraphicsPresets: Tabellenwerte, apply(), detect() und unveränderte Optionen.


func test_low_preset_sets_table_values() -> void:
	var graphics := GraphicsSettings.new()
	GraphicsPresets.apply(SettingsOptions.Preset.LOW, graphics)
	assert_eq(graphics.render_height, 270)
	assert_eq(graphics.light_quality, SettingsOptions.Quality.LOW)
	assert_eq(graphics.shadows, SettingsOptions.Shadows.OFF)
	assert_eq(graphics.ssao, false)
	assert_eq(graphics.ssr, false)
	assert_eq(graphics.volumetric_fog, false)
	assert_eq(graphics.view_distance, SettingsOptions.ViewDistance.NEAR)
	assert_almost_eq(graphics.citizen_density, 0.4)
	assert_almost_eq(graphics.traffic_density, 0.4)
	assert_eq(graphics.preset, SettingsOptions.Preset.LOW)


func test_medium_preset_sets_table_values() -> void:
	var graphics := GraphicsSettings.new()
	GraphicsPresets.apply(SettingsOptions.Preset.MEDIUM, graphics)
	assert_eq(graphics.render_height, 360)
	assert_eq(graphics.light_quality, SettingsOptions.Quality.MEDIUM)
	assert_eq(graphics.shadows, SettingsOptions.Shadows.LOW)
	assert_eq(graphics.ssao, false)
	assert_eq(graphics.ssr, false)
	assert_eq(graphics.volumetric_fog, false)
	assert_eq(graphics.view_distance, SettingsOptions.ViewDistance.MEDIUM)
	assert_almost_eq(graphics.citizen_density, 0.7)
	assert_almost_eq(graphics.traffic_density, 0.7)
	assert_eq(graphics.preset, SettingsOptions.Preset.MEDIUM)


func test_high_preset_sets_table_values() -> void:
	var graphics := GraphicsSettings.new()
	GraphicsPresets.apply(SettingsOptions.Preset.HIGH, graphics)
	assert_eq(graphics.render_height, 360)
	assert_eq(graphics.light_quality, SettingsOptions.Quality.HIGH)
	assert_eq(graphics.shadows, SettingsOptions.Shadows.LOW)
	assert_eq(graphics.ssao, true)
	assert_eq(graphics.ssr, false)
	assert_eq(graphics.volumetric_fog, false)
	assert_eq(graphics.view_distance, SettingsOptions.ViewDistance.FAR)
	assert_almost_eq(graphics.citizen_density, 1.0)
	assert_almost_eq(graphics.traffic_density, 1.0)
	assert_eq(graphics.preset, SettingsOptions.Preset.HIGH)


func test_ultra_preset_sets_table_values() -> void:
	var graphics := GraphicsSettings.new()
	GraphicsPresets.apply(SettingsOptions.Preset.ULTRA, graphics)
	assert_eq(graphics.render_height, 540)
	assert_eq(graphics.light_quality, SettingsOptions.Quality.ULTRA)
	assert_eq(graphics.shadows, SettingsOptions.Shadows.HIGH)
	assert_eq(graphics.ssao, true)
	assert_eq(graphics.ssr, true)
	assert_eq(graphics.volumetric_fog, true)
	assert_eq(graphics.view_distance, SettingsOptions.ViewDistance.FAR)
	assert_almost_eq(graphics.citizen_density, 1.0)
	assert_almost_eq(graphics.traffic_density, 1.0)
	assert_eq(graphics.preset, SettingsOptions.Preset.ULTRA)


func test_detect_recognizes_every_preset() -> void:
	for preset: int in GraphicsPresets.PRESET_ORDER:
		var graphics := GraphicsSettings.new()
		GraphicsPresets.apply(preset, graphics)
		assert_eq(GraphicsPresets.detect(graphics), preset)


func test_detect_default_matches_high() -> void:
	var graphics := GraphicsSettings.new()
	assert_eq(GraphicsPresets.detect(graphics), SettingsOptions.Preset.HIGH)


func test_detect_custom_after_density_change() -> void:
	var graphics := GraphicsSettings.new()
	GraphicsPresets.apply(SettingsOptions.Preset.HIGH, graphics)
	assert_eq(GraphicsPresets.detect(graphics), SettingsOptions.Preset.HIGH)
	graphics.citizen_density = 0.9
	assert_eq(GraphicsPresets.detect(graphics), SettingsOptions.Preset.CUSTOM)


func test_apply_keeps_glow_fog_fov_scanlines() -> void:
	var graphics := GraphicsSettings.new()
	graphics.glow = 1.7
	graphics.fog = 0.8
	graphics.fov = 90
	graphics.scanlines = true
	GraphicsPresets.apply(SettingsOptions.Preset.ULTRA, graphics)
	assert_almost_eq(graphics.glow, 1.7)
	assert_almost_eq(graphics.fog, 0.8)
	assert_eq(graphics.fov, 90)
	assert_eq(graphics.scanlines, true)


func test_apply_custom_changes_nothing() -> void:
	var graphics := GraphicsSettings.new()
	graphics.render_height = 180
	graphics.preset = SettingsOptions.Preset.CUSTOM
	GraphicsPresets.apply(SettingsOptions.Preset.CUSTOM, graphics)
	assert_eq(graphics.render_height, 180)
	assert_eq(graphics.preset, SettingsOptions.Preset.CUSTOM)


func test_table_rows_have_exactly_nine_keys() -> void:
	for preset: int in GraphicsPresets.PRESET_ORDER:
		var row: Dictionary = GraphicsPresets.TABLE[preset]
		assert_eq(row.size(), 9)
