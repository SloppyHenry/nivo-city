extends "res://tests/test_case.gd"
## Tests for SettingsData: defaults, validation, round trip, reset and copy.


func test_display_defaults() -> void:
	var data := SettingsData.new()
	assert_eq(data.display.window_mode, SettingsOptions.WindowMode.WINDOWED)
	assert_eq(data.display.screen, -1)
	assert_eq(data.display.resolution, Vector2i(1280, 720))
	assert_eq(data.display.vsync, SettingsOptions.VSync.ENABLED)
	assert_eq(data.display.max_fps, -1)
	assert_eq(data.display.show_fps, false)
	assert_eq(data.display.hud_style, SettingsOptions.HudStyle.GEDAEMPFT)
	assert_eq(data.display.language, SettingsOptions.DEFAULT_LANGUAGE)
	assert_almost_eq(data.display.brightness, 1.0)
	assert_almost_eq(data.display.contrast, 1.0)
	assert_almost_eq(data.display.saturation, 1.0)


func test_graphics_defaults() -> void:
	var data := SettingsData.new()
	assert_eq(data.graphics.preset, SettingsOptions.Preset.HIGH)
	assert_eq(data.graphics.render_height, 720)
	assert_almost_eq(data.graphics.glow, 1.0)
	assert_almost_eq(data.graphics.fog, 0.4)
	assert_eq(data.graphics.volumetric_fog, false)
	assert_eq(data.graphics.light_quality, SettingsOptions.Quality.HIGH)
	assert_eq(data.graphics.shadows, SettingsOptions.Shadows.LOW)
	assert_eq(data.graphics.ssao, true)
	assert_eq(data.graphics.ssr, true)
	assert_eq(data.graphics.view_distance, SettingsOptions.ViewDistance.FAR)
	assert_almost_eq(data.graphics.citizen_density, 1.0)
	assert_almost_eq(data.graphics.traffic_density, 1.0)
	assert_eq(data.graphics.fov, 75)
	assert_eq(data.graphics.scanlines, false)


func test_audio_defaults() -> void:
	var data := SettingsData.new()
	assert_almost_eq(data.audio.master, 0.8)
	assert_almost_eq(data.audio.music, 0.0)
	assert_almost_eq(data.audio.sfx, 0.8)
	assert_almost_eq(data.audio.ambience, 0.6)
	assert_eq(data.audio.mute_unfocused, true)


func test_clamping_audio_and_display() -> void:
	var data := SettingsData.new()
	data.audio.master = 1.7
	data.audio.music = -0.5
	data.audio.sfx = 2.0
	assert_almost_eq(data.audio.master, 1.0)
	assert_almost_eq(data.audio.music, 0.0)
	assert_almost_eq(data.audio.sfx, 1.0)
	data.display.brightness = 9.0
	data.display.contrast = 0.1
	data.display.saturation = 5.0
	assert_almost_eq(data.display.brightness, 1.5)
	assert_almost_eq(data.display.contrast, 0.5)
	assert_almost_eq(data.display.saturation, 2.0)


func test_clamping_graphics() -> void:
	var data := SettingsData.new()
	data.graphics.fov = 20
	assert_eq(data.graphics.fov, 60)
	data.graphics.fov = 200
	assert_eq(data.graphics.fov, 100)
	data.graphics.glow = -1.0
	data.graphics.fog = 2.0
	assert_almost_eq(data.graphics.glow, 0.0)
	assert_almost_eq(data.graphics.fog, 1.0)
	data.graphics.citizen_density = 0.1
	data.graphics.traffic_density = 1.5
	assert_almost_eq(data.graphics.citizen_density, 0.25)
	assert_almost_eq(data.graphics.traffic_density, 1.0)


func test_invalid_enum_values_use_default() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "window_mode", 99)
	cfg.set_value("display", "vsync", 99)
	cfg.set_value("graphics", "preset", 99)
	cfg.set_value("graphics", "light_quality", 99)
	cfg.set_value("graphics", "shadows", 99)
	cfg.set_value("graphics", "view_distance", 99)
	var data := SettingsData.from_config(cfg)
	assert_eq(data.display.window_mode, SettingsOptions.WindowMode.WINDOWED)
	assert_eq(data.display.vsync, SettingsOptions.VSync.ENABLED)
	assert_eq(data.graphics.preset, SettingsOptions.Preset.HIGH)
	assert_eq(data.graphics.light_quality, SettingsOptions.Quality.HIGH)
	assert_eq(data.graphics.shadows, SettingsOptions.Shadows.LOW)
	assert_eq(data.graphics.view_distance, SettingsOptions.ViewDistance.FAR)


func test_invalid_values_use_default() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "resolution", Vector2i(1234, 567))
	cfg.set_value("display", "max_fps", 77)
	cfg.set_value("display", "screen", -5)
	cfg.set_value("display", "brightness", "text")
	cfg.set_value("graphics", "render_height", 400)
	cfg.set_value("graphics", "ssao", "no")
	cfg.set_value("graphics", "fov", "abc")
	var data := SettingsData.from_config(cfg)
	assert_eq(data.display.resolution, Vector2i(1280, 720))
	assert_eq(data.display.max_fps, -1)
	assert_eq(data.display.screen, -1)
	assert_almost_eq(data.display.brightness, 1.0)
	assert_eq(data.graphics.render_height, 720)
	assert_eq(data.graphics.ssao, true)
	assert_eq(data.graphics.fov, 75)


func test_empty_config_gives_defaults() -> void:
	var data := SettingsData.from_config(ConfigFile.new())
	assert_eq(data.display.window_mode, SettingsOptions.WindowMode.WINDOWED)
	assert_eq(data.graphics.render_height, 720)
	assert_eq(data.graphics.ssao, true)
	assert_almost_eq(data.audio.master, 0.8)
	assert_eq(data.audio.mute_unfocused, true)


func test_round_trip_display_and_graphics() -> void:
	var data := SettingsData.new()
	data.display.window_mode = SettingsOptions.WindowMode.EXCLUSIVE
	data.display.screen = 2
	data.display.resolution = Vector2i(3840, 2160)
	data.display.vsync = SettingsOptions.VSync.ADAPTIVE
	data.display.max_fps = 120
	data.display.show_fps = true
	data.display.hud_style = SettingsOptions.HudStyle.SCHLICHT
	data.display.language = "en"
	data.display.brightness = 1.2
	data.graphics.preset = SettingsOptions.Preset.ULTRA
	data.graphics.render_height = 540
	data.graphics.light_quality = SettingsOptions.Quality.ULTRA
	data.graphics.shadows = SettingsOptions.Shadows.HIGH
	data.graphics.ssr = true
	data.graphics.view_distance = SettingsOptions.ViewDistance.NEAR
	data.graphics.fov = 95
	data.graphics.scanlines = true
	var reloaded := SettingsData.from_config(data.to_config())
	assert_eq(reloaded.display.window_mode, SettingsOptions.WindowMode.EXCLUSIVE)
	assert_eq(reloaded.display.screen, 2)
	assert_eq(reloaded.display.resolution, Vector2i(3840, 2160))
	assert_eq(reloaded.display.vsync, SettingsOptions.VSync.ADAPTIVE)
	assert_eq(reloaded.display.max_fps, 120)
	assert_eq(reloaded.display.show_fps, true)
	assert_eq(reloaded.display.hud_style, SettingsOptions.HudStyle.SCHLICHT)
	assert_eq(reloaded.display.language, "en")
	assert_almost_eq(reloaded.display.brightness, 1.2)
	assert_eq(
		reloaded.graphics.preset, SettingsOptions.Preset.CUSTOM, "Die Werte passen zu keiner Stufe."
	)
	assert_eq(reloaded.graphics.render_height, 540)
	assert_eq(reloaded.graphics.light_quality, SettingsOptions.Quality.ULTRA)
	assert_eq(reloaded.graphics.shadows, SettingsOptions.Shadows.HIGH)
	assert_eq(reloaded.graphics.ssr, true)
	assert_eq(reloaded.graphics.view_distance, SettingsOptions.ViewDistance.NEAR)
	assert_eq(reloaded.graphics.fov, 95)
	assert_eq(reloaded.graphics.scanlines, true)


func test_round_trip_audio() -> void:
	var data := SettingsData.new()
	data.audio.master = 0.35
	data.audio.music = 0.0
	data.audio.sfx = 1.0
	data.audio.ambience = 0.45
	data.audio.mute_unfocused = false
	var reloaded := SettingsData.from_config(data.to_config())
	assert_almost_eq(reloaded.audio.master, 0.35)
	assert_almost_eq(reloaded.audio.music, 0.0)
	assert_almost_eq(reloaded.audio.sfx, 1.0)
	assert_almost_eq(reloaded.audio.ambience, 0.45)
	assert_eq(reloaded.audio.mute_unfocused, false)


func test_reset_restores_defaults() -> void:
	var data := SettingsData.new()
	data.display.brightness = 1.4
	data.graphics.preset = SettingsOptions.Preset.LOW
	data.graphics.fov = 90
	data.audio.master = 0.2
	data.display.reset()
	data.graphics.reset()
	data.audio.reset()
	assert_almost_eq(data.display.brightness, 1.0)
	assert_eq(data.display.window_mode, SettingsOptions.WindowMode.WINDOWED)
	assert_eq(data.graphics.preset, SettingsOptions.Preset.HIGH)
	assert_eq(data.graphics.fov, 75)
	assert_almost_eq(data.audio.master, 0.8)
	assert_eq(data.audio.mute_unfocused, true)


func test_duplicate_settings_is_independent() -> void:
	var data := SettingsData.new()
	var copy := data.audio.duplicate_settings()
	copy.master = 0.1
	copy.mute_unfocused = false
	assert_almost_eq(data.audio.master, 0.8)
	assert_eq(data.audio.mute_unfocused, true)
	var display_copy := data.display.duplicate_settings()
	display_copy.resolution = Vector2i(1920, 1080)
	display_copy.brightness = 0.6
	assert_eq(data.display.resolution, Vector2i(1280, 720))
	assert_almost_eq(data.display.brightness, 1.0)
	var graphics_copy := data.graphics.duplicate_settings()
	graphics_copy.fov = 60
	graphics_copy.ssao = false
	assert_eq(data.graphics.fov, 75)
	assert_eq(data.graphics.ssao, true)


func test_hud_style_rejects_unknown_value() -> void:
	var data := SettingsData.new()
	data.display.hud_style = 99
	assert_eq(data.display.hud_style, SettingsOptions.HudStyle.GEDAEMPFT)


func test_language_rejects_unknown_value_and_resets() -> void:
	var data := SettingsData.new()
	data.display.language = "en"
	assert_eq(data.display.language, "en")
	data.display.language = "xx"
	assert_eq(data.display.language, SettingsOptions.DEFAULT_LANGUAGE)
	var cfg := ConfigFile.new()
	cfg.set_value("display", "language", "xx")
	assert_eq(SettingsData.from_config(cfg).display.language, SettingsOptions.DEFAULT_LANGUAGE)
	data.display.language = "en"
	data.display.reset()
	assert_eq(data.display.language, SettingsOptions.DEFAULT_LANGUAGE)
