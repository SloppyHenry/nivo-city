extends "res://tests/test_case.gd"
## Effect of the options: every step of a slider changes something, presets come back
## unchanged from the file, and the menu keeps the focus and has all its pictures.


func test_every_fog_step_changes_the_picture() -> void:
	var last := Vector2(-1.0, 1.0)
	for i: int in range(1, 21):
		var fog := i * 0.05
		var clear := minf(HazeOptions.fog_amount(fog) * WeatherView.FOG_CLEAR, 1.0)
		var now := Vector2(clear, HazeOptions.fog_light(fog))
		assert_true(now.x > last.x or now.y > last.y, "Nebel %.2f wirkt wie die Stufe davor" % fog)
		last = now


func test_default_fog_keeps_its_look() -> void:
	assert_almost_eq(HazeOptions.fog_amount(GraphicsSettings.DEFAULT_FOG), 1.0)
	assert_almost_eq(HazeOptions.fog_curve(GraphicsSettings.DEFAULT_FOG, 0.2), 0.2)
	assert_almost_eq(HazeOptions.fog_amount(0.0), 0.0)
	assert_almost_eq(HazeOptions.fog_light(GraphicsSettings.DEFAULT_FOG), 1.0)
	assert_almost_eq(HazeOptions.glow_strength(1.0), 1.0)


func test_lamp_shadows_only_at_high() -> void:
	assert_eq(LightBudget.shadow_lights(SettingsOptions.Shadows.OFF), 0)
	assert_eq(LightBudget.shadow_lights(SettingsOptions.Shadows.LOW), 0)
	assert_eq(LightBudget.shadow_lights(SettingsOptions.Shadows.HIGH), LightBudget.SHADOW_LIGHTS)


func test_presets_set_every_value_and_survive_a_restart() -> void:
	for preset: int in GraphicsPresets.PRESET_ORDER:
		var data := SettingsData.new()
		GraphicsPresets.apply(preset, data.graphics)
		for key: String in GraphicsPresets.TABLE[preset]:
			assert_eq(data.graphics.get(key), GraphicsPresets.TABLE[preset][key], key)
		assert_eq(GraphicsPresets.detect(data.graphics), preset)
		var cfg := ConfigFile.new()
		cfg.parse(data.to_config().encode_to_text())
		var again := SettingsData.from_config(cfg).graphics
		assert_eq(again.preset, preset, "Voreinstellung nach dem Neustart")
		for key: String in GraphicsPresets.TABLE[preset]:
			assert_eq(again.get(key), GraphicsPresets.TABLE[preset][key], key)


func test_choosing_a_preset_keeps_the_focused_button() -> void:
	var row: OptionRow = (
		(load("res://src/ui/components/setting_rows/option_row.tscn") as PackedScene).instantiate()
	)
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(row)
	row.set_segmented(4)
	row.set_items(SettingsOptions.PRESET_LABELS, 0)
	var button := row.focus_control()
	row.set_items(SettingsOptions.PRESET_LABELS, 0)
	assert_true(row.focus_control() == button, "Der Knopf wurde neu gebaut, der Fokus ist weg")
	row.free()


func test_comparison_pictures_exist() -> void:
	for option: StringName in SettingsCompare.LEVELS:
		var levels: Array = SettingsCompare.LEVELS[option]
		for level: int in levels.size():
			var path := SettingsCompare.path_of(option, level)
			assert_true(ResourceLoader.exists(path), "Bild fehlt: " + path)
			assert_true(SettingsCompare.reference_for(option, level) != level)
			assert_eq(SettingsCompare.level_of(option, levels[level]), level)
