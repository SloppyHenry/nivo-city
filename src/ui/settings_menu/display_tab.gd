class_name DisplayTab
extends VBoxContainer
## "Display" tab: window mode, screen, resolution, VSync and frame rate.
##
## Changes to window mode, screen or resolution are risky: they
## must be confirmed within 10 seconds, otherwise the tab reverts
## to the copy saved beforehand.

const OPTION_ROW: PackedScene = preload("res://src/ui/components/setting_rows/option_row.tscn")
const SLIDER_ROW: PackedScene = preload("res://src/ui/components/setting_rows/slider_row.tscn")
const TOGGLE_ROW: PackedScene = preload("res://src/ui/components/setting_rows/toggle_row.tscn")
const DIALOG: PackedScene = preload("res://src/ui/components/confirm_display_dialog.tscn")
const FULLSCREEN_REASON: String = "Im Vollbild nicht verfügbar"

var _window_mode_row: OptionRow
var _screen_row: OptionRow
var _resolution_row: OptionRow
var _vsync_row: OptionRow
var _fps_row: OptionRow
var _show_fps_row: ToggleRow
var _hud_style_row: OptionRow
var _route_band_row: ToggleRow
var _speedo_row: ToggleRow
var _flashing_row: ToggleRow
var _language_row: OptionRow
var _brightness_row: SliderRow
var _contrast_row: SliderRow
var _saturation_row: SliderRow

var _resolutions: Array[Vector2i] = []
var _backup: DisplaySettings = null
var _dialog: ConfirmDisplayDialog = null
var _dialog_layer: CanvasLayer = null


## Creates rows, connects signals and refreshes values.
func _ready() -> void:
	_build_rows()
	refresh()


## Creates the rows in order and connects their signals.
func _build_rows() -> void:
	_window_mode_row = _add_option("Fenstermodus")
	_window_mode_row.value_changed.connect(_on_window_mode)
	_screen_row = _add_option("Bildschirm")
	_screen_row.value_changed.connect(_on_screen)
	_resolution_row = _add_option("Auflösung")
	_resolution_row.value_changed.connect(_on_resolution)
	_vsync_row = _add_option("V-Sync")
	_vsync_row.value_changed.connect(_on_vsync)
	_fps_row = _add_option("Bildrate begrenzen")
	_fps_row.value_changed.connect(_on_fps)
	_show_fps_row = _add_toggle("FPS anzeigen")
	_show_fps_row.toggled.connect(_on_show_fps)
	_hud_style_row = _add_option("HUD-Stil")
	_hud_style_row.value_changed.connect(_on_hud_style)
	_route_band_row = _add_toggle("Navi-Linie auf der Straße")
	_route_band_row.toggled.connect(_on_route_band)
	_speedo_row = _add_toggle("Tacho beim Fahren")
	_speedo_row.toggled.connect(_on_speedometer)
	_flashing_row = _add_toggle("Blitzlicht reduzieren")
	_flashing_row.toggled.connect(_on_reduce_flashing)
	_language_row = _add_option("Sprache (Neustart)")
	_language_row.value_changed.connect(_on_language)
	_brightness_row = _add_slider("Helligkeit")
	_brightness_row.set_meta(&"option", &"brightness")
	_brightness_row.value_changed.connect(_on_slider.bind(&"brightness"))
	_contrast_row = _add_slider("Kontrast")
	_contrast_row.set_meta(&"option", &"contrast")
	_contrast_row.value_changed.connect(_on_slider.bind(&"contrast"))
	_saturation_row = _add_slider("Sättigung")
	_saturation_row.set_meta(&"option", &"saturation")
	_saturation_row.value_changed.connect(_on_slider.bind(&"saturation"))


## Attaches and labels an option row.
func _add_option(label: String) -> OptionRow:
	var row: OptionRow = OPTION_ROW.instantiate() as OptionRow
	add_child(row)
	row.setup(label)
	return row


## Attaches and labels a slider row.
func _add_slider(label: String) -> SliderRow:
	var row: SliderRow = SLIDER_ROW.instantiate() as SliderRow
	add_child(row)
	row.setup(label)
	return row


## Attaches and labels a toggle row.
func _add_toggle(label: String) -> ToggleRow:
	var row: ToggleRow = TOGGLE_ROW.instantiate() as ToggleRow
	add_child(row)
	row.setup(label)
	return row


## Name of the section this tab manages.
func section_name() -> StringName:
	return &"display"


## Fills all rows with the section's current values.
func refresh() -> void:
	_refresh_options()
	_refresh_sliders()


## Fills the option rows and the "Show FPS" toggle.
func _refresh_options() -> void:
	var d: DisplaySettings = Settings.data.display
	_window_mode_row.set_items(SettingsOptions.WINDOW_MODE_LABELS, d.window_mode)
	var screen_labels: PackedStringArray = PackedStringArray(["Aktueller Bildschirm"])
	for i: int in DisplayApplier.screen_count():
		screen_labels.append(DisplayApplier.screen_label(i))
	_screen_row.set_items(screen_labels, d.screen + 1)
	_resolutions = SettingsOptions.resolutions_for_screen(
		DisplayApplier.screen_size(DisplayApplier.target_screen(d))
	)
	var resolution_labels: PackedStringArray = PackedStringArray()
	for resolution: Vector2i in _resolutions:
		resolution_labels.append(SettingsOptions.resolution_label(resolution))
	_resolution_row.set_items(resolution_labels, _resolutions.find(d.resolution))
	var full: bool = d.window_mode == SettingsOptions.WindowMode.FULLSCREEN
	full = full or d.window_mode == SettingsOptions.WindowMode.EXCLUSIVE
	_resolution_row.set_disabled(full, FULLSCREEN_REASON)
	_vsync_row.set_items(SettingsOptions.VSYNC_LABELS, d.vsync)
	var fps_labels: PackedStringArray = PackedStringArray()
	var hz: int = DisplayApplier.monitor_fps()
	for limit: int in SettingsOptions.FPS_LIMITS:
		fps_labels.append(SettingsOptions.fps_limit_label(limit, hz))
	_fps_row.set_items(fps_labels, SettingsOptions.FPS_LIMITS.find(d.max_fps))
	_show_fps_row.set_pressed_silently(d.show_fps)
	_hud_style_row.set_items(SettingsOptions.HUD_STYLE_LABELS, d.hud_style)
	_route_band_row.set_pressed_silently(d.show_route_band)
	_speedo_row.set_pressed_silently(d.show_speedometer)
	_flashing_row.set_pressed_silently(d.reduce_flashing)
	_language_row.set_items(
		SettingsOptions.LANGUAGE_LABELS, SettingsOptions.LANGUAGES.find(d.language)
	)


## Fills the sliders for brightness, contrast and saturation.
func _refresh_sliders() -> void:
	var d: DisplaySettings = Settings.data.display
	_brightness_row.set_range(0.5, 1.5, 0.05, d.brightness, SliderRow.format_decimal)
	_contrast_row.set_range(0.5, 1.5, 0.05, d.contrast, SliderRow.format_decimal)
	_saturation_row.set_range(0.0, 2.0, 0.05, d.saturation, SliderRow.format_decimal)


## First control of the tab, so the menu can set the focus.
func first_focus() -> Control:
	if _window_mode_row == null:
		return null
	return _window_mode_row.focus_control()


## Is a confirmation dialog open?
func is_dialog_open() -> bool:
	return _dialog != null


## Cancels the confirmation dialog as if the time had run out.
func cancel_dialog() -> void:
	if _dialog != null:
		_dialog.revert_now()


## Window mode is risky: save a copy first, then apply and ask for confirmation.
func _on_window_mode(index: int) -> void:
	_begin_risky_change()
	Settings.data.display.window_mode = index
	_commit_risky()


## Screen is risky: index 1 of the list means "current" (= -1).
func _on_screen(index: int) -> void:
	_begin_risky_change()
	Settings.data.display.screen = index - 1
	_commit_risky()


## Resolution is risky, but only if the index matches a list.
func _on_resolution(index: int) -> void:
	if index < 0 or index >= _resolutions.size():
		return
	_begin_risky_change()
	Settings.data.display.resolution = _resolutions[index]
	_commit_risky()


## VSync is safe: doesn't affect the window size.
func _on_vsync(index: int) -> void:
	Settings.data.display.vsync = index
	Settings.commit(&"display")


## Frame rate is safe: only Engine.max_fps, no window change.
func _on_fps(index: int) -> void:
	Settings.data.display.max_fps = SettingsOptions.FPS_LIMITS[index]
	Settings.commit(&"display")


## "Show FPS" is safe: only the on-screen display.
func _on_show_fps(value: bool) -> void:
	Settings.data.display.show_fps = value
	Settings.commit(&"display")


## HUD style is safe: the HUD rebuilds itself on the signal.
func _on_hud_style(index: int) -> void:
	Settings.data.display.hud_style = index
	Settings.commit(&"display")


func _on_speedometer(value: bool) -> void:
	Settings.data.display.show_speedometer = value
	Settings.commit(&"display")


func _on_route_band(value: bool) -> void:
	Settings.data.display.show_route_band = value
	Settings.commit(&"display")


## Safe: the light show reads it every frame.
func _on_reduce_flashing(value: bool) -> void:
	Settings.data.display.reduce_flashing = value
	Settings.commit(&"display")


## Language takes effect on restart; saves with the section.
func _on_language(index: int) -> void:
	if index < 0 or index >= SettingsOptions.LANGUAGES.size():
		return
	Settings.data.display.language = SettingsOptions.LANGUAGES[index]
	Settings.commit(&"display")


## Color sliders are safe: sets a field by name and applies it.
func _on_slider(value: float, field: StringName) -> void:
	Settings.data.display.set(field, value)
	Settings.commit(&"display")


## Remembers the values as a copy before the first risky change.
func _begin_risky_change() -> void:
	if _backup == null:
		_backup = Settings.data.display.duplicate_settings()


## Applies a risky change, refreshes the rows and opens the dialog.
func _commit_risky() -> void:
	Settings.commit(&"display")
	refresh()
	if _dialog == null:
		_open_dialog()


## Attaches the dialog with a click blocker over the menu and connects its signals.
func _open_dialog() -> void:
	_dialog_layer = CanvasLayer.new()
	_dialog_layer.layer = 110
	add_child(_dialog_layer)
	var blocker := ColorRect.new()
	blocker.color = Color(NeonPalette.NIGHT_SKY, 0.5)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	blocker.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dialog_layer.add_child(blocker)
	_dialog = DIALOG.instantiate() as ConfirmDisplayDialog
	_dialog.theme = UiTheme.build()
	_dialog_layer.add_child(_dialog)
	_dialog.confirmed.connect(_on_dialog_confirmed)
	_dialog.reverted.connect(_on_dialog_reverted)


## Removes the dialog, drops the copy and takes the focus back.
func _close_dialog() -> void:
	_dialog_layer.queue_free()
	_dialog = null
	_dialog_layer = null
	_backup = null
	_window_mode_row.focus_control().grab_focus()


## The display is fine: close the dialog, discard the copy.
func _on_dialog_confirmed() -> void:
	_close_dialog()


## Time ran out or "Revert": restores the old values.
func _on_dialog_reverted() -> void:
	if _backup != null:
		Settings.data.display = _backup
		Settings.commit(&"display")
	_close_dialog()
	refresh()
