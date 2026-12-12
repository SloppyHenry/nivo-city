extends "res://tests/test_case.gd"
## Tests for SettingsOptions: matching resolutions, internal render size and labels.


func test_resolutions_for_full_hd_screen() -> void:
	var fits := SettingsOptions.resolutions_for_screen(Vector2i(1920, 1080))
	assert_eq(fits.size(), 3)
	assert_true(fits.has(Vector2i(1920, 1080)))
	for resolution: Vector2i in fits:
		assert_true(resolution.x <= 1920 and resolution.y <= 1080)


func test_resolutions_for_small_screen_has_one_entry() -> void:
	var fits := SettingsOptions.resolutions_for_screen(Vector2i(800, 600))
	assert_eq(fits.size(), 1)
	assert_eq(fits[0], Vector2i(1280, 720))


func test_resolutions_never_empty() -> void:
	var fits := SettingsOptions.resolutions_for_screen(Vector2i(0, 0))
	assert_false(fits.is_empty())


func test_render_size_16_9() -> void:
	assert_eq(SettingsOptions.render_size(360, Vector2i(1920, 1080)), Vector2i(640, 360))
	assert_eq(SettingsOptions.render_size(540, Vector2i(1280, 720)), Vector2i(960, 540))


func test_render_size_ultrawide_is_even() -> void:
	var size := SettingsOptions.render_size(360, Vector2i(2560, 1080))
	assert_eq(size.y, 360)
	assert_eq(size.x % 2, 0)


func test_render_size_without_window_height_assumes_16_9() -> void:
	assert_eq(SettingsOptions.render_size(360, Vector2i(0, 0)), Vector2i(640, 360))


func test_fps_limit_labels() -> void:
	assert_eq(SettingsOptions.fps_limit_label(-1, 144), "Monitor (144 Hz)")
	assert_eq(SettingsOptions.fps_limit_label(0, 144), "Unbegrenzt")
	assert_eq(SettingsOptions.fps_limit_label(60, 144), "60 FPS")


func test_enum_labels() -> void:
	assert_eq(
		SettingsOptions.window_mode_label(SettingsOptions.WindowMode.BORDERLESS),
		"Rahmenloses Fenster"
	)
	assert_eq(
		SettingsOptions.window_mode_label(SettingsOptions.WindowMode.EXCLUSIVE),
		"Exklusives Vollbild"
	)
	assert_eq(SettingsOptions.vsync_label(SettingsOptions.VSync.DISABLED), "Aus")
	assert_eq(SettingsOptions.vsync_label(SettingsOptions.VSync.MAILBOX), "Mailbox")
	assert_eq(SettingsOptions.shadows_label(SettingsOptions.Shadows.HIGH), "Hoch")
	assert_eq(SettingsOptions.view_distance_label(SettingsOptions.ViewDistance.MEDIUM), "Mittel")
	assert_eq(SettingsOptions.preset_label(SettingsOptions.Preset.CUSTOM), "Benutzerdefiniert")


func test_quality_labels_include_light_count() -> void:
	assert_eq(SettingsOptions.quality_label(SettingsOptions.Quality.LOW), "Niedrig (8)")
	assert_eq(SettingsOptions.quality_label(SettingsOptions.Quality.MEDIUM), "Mittel (16)")
	assert_eq(SettingsOptions.quality_label(SettingsOptions.Quality.HIGH), "Hoch (24)")
	assert_eq(SettingsOptions.quality_label(SettingsOptions.Quality.ULTRA), "Ultra (40)")


func test_render_height_and_resolution_labels() -> void:
	assert_eq(SettingsOptions.render_height_label(180), "Sehr grob (180p)")
	assert_eq(SettingsOptions.render_height_label(270), "Grob (270p)")
	assert_eq(SettingsOptions.render_height_label(360), "Standard (360p)")
	assert_eq(SettingsOptions.render_height_label(540), "Fein (540p)")
	assert_eq(SettingsOptions.render_height_label(720), "Sehr fein (720p)")
	assert_eq(SettingsOptions.resolution_label(Vector2i(1920, 1080)), "1920 × 1080")


func test_language_labels() -> void:
	assert_eq(SettingsOptions.language_label("de"), "Deutsch")
	assert_eq(SettingsOptions.language_label("en"), "English")
	assert_eq(SettingsOptions.language_label("xx"), "")
