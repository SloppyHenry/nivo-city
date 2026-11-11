class_name DisplayTab
extends VBoxContainer
## Reiter „Anzeige“: Fenstermodus, Bildschirm, Auflösung, VSync und Bildrate.
##
## Änderungen an Fenstermodus, Bildschirm oder Auflösung sind riskiert: sie
## müssen innerhalb von 10 Sekunden bestätigt werden, sonst geht der Reiter
## auf die vorher gespeicherte Kopie zurück.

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
var _brightness_row: SliderRow
var _contrast_row: SliderRow
var _saturation_row: SliderRow

var _resolutions: Array[Vector2i] = []
var _backup: DisplaySettings = null
var _dialog: ConfirmDisplayDialog = null
var _dialog_layer: CanvasLayer = null


## Zeilen anlegen, Signale verbinden und Werte auffrischen.
func _ready() -> void:
	_build_rows()
	refresh()


## Zeilen in Reihenfolge anlegen und ihre Signale verbinden.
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
	_brightness_row = _add_slider("Helligkeit")
	_brightness_row.value_changed.connect(_on_slider.bind(&"brightness"))
	_contrast_row = _add_slider("Kontrast")
	_contrast_row.value_changed.connect(_on_slider.bind(&"contrast"))
	_saturation_row = _add_slider("Sättigung")
	_saturation_row.value_changed.connect(_on_slider.bind(&"saturation"))


## Auswahlszeile einhängen und beschriften.
func _add_option(label: String) -> OptionRow:
	var row: OptionRow = OPTION_ROW.instantiate() as OptionRow
	add_child(row)
	row.setup(label)
	return row


## Sliderzeile einhängen und beschriften.
func _add_slider(label: String) -> SliderRow:
	var row: SliderRow = SLIDER_ROW.instantiate() as SliderRow
	add_child(row)
	row.setup(label)
	return row


## Schaltzeile einhängen und beschriften.
func _add_toggle(label: String) -> ToggleRow:
	var row: ToggleRow = TOGGLE_ROW.instantiate() as ToggleRow
	add_child(row)
	row.setup(label)
	return row


## Name der Sektion, die dieser Reiter betreut.
func section_name() -> StringName:
	return &"display"


## Alle Zeilen mit den aktuellen Werten der Sektion befüllen.
func refresh() -> void:
	_refresh_options()
	_refresh_sliders()


## Auswahlzeilen und die Anzeige „FPS anzeigen“ befüllen.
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


## Slider für Helligkeit, Kontrast und Sättigung befüllen.
func _refresh_sliders() -> void:
	var d: DisplaySettings = Settings.data.display
	_brightness_row.set_range(0.5, 1.5, 0.05, d.brightness, SliderRow.format_decimal)
	_contrast_row.set_range(0.5, 1.5, 0.05, d.contrast, SliderRow.format_decimal)
	_saturation_row.set_range(0.0, 2.0, 0.05, d.saturation, SliderRow.format_decimal)


## Erstes Steuerelement des Reiters, damit das Menü den Fokus setzen kann.
func first_focus() -> Control:
	if _window_mode_row == null:
		return null
	return _window_mode_row.focus_control()


## Ist ein Bestätigungsdialog offen?
func is_dialog_open() -> bool:
	return _dialog != null


## Den Bestätigungsdialog abbrechen, als wäre die Zeit abgelaufen.
func cancel_dialog() -> void:
	if _dialog != null:
		_dialog.revert_now()


## Fenstermodus riskiert: erst Kopie sichern, dann anwenden und bestätigen lassen.
func _on_window_mode(index: int) -> void:
	_begin_risky_change()
	Settings.data.display.window_mode = index
	_commit_risky()


## Bildschirm riskiert: Index 1 der Liste bedeutet „aktuell“ (= -1).
func _on_screen(index: int) -> void:
	_begin_risky_change()
	Settings.data.display.screen = index - 1
	_commit_risky()


## Auflösung riskiert, aber nur, wenn der Index zu einer Liste passt.
func _on_resolution(index: int) -> void:
	if index < 0 or index >= _resolutions.size():
		return
	_begin_risky_change()
	Settings.data.display.resolution = _resolutions[index]
	_commit_risky()


## V-Sync gefahrlos: wirkt sich nicht auf die Fenstergröße aus.
func _on_vsync(index: int) -> void:
	Settings.data.display.vsync = index
	Settings.commit(&"display")


## Bildrate gefahrlos: nur Engine.max_fps, kein Fensterwechsel.
func _on_fps(index: int) -> void:
	Settings.data.display.max_fps = SettingsOptions.FPS_LIMITS[index]
	Settings.commit(&"display")


## „FPS anzeigen“ gefahrlos: nur die Anzeige im Bild.
func _on_show_fps(value: bool) -> void:
	Settings.data.display.show_fps = value
	Settings.commit(&"display")


## Farbregler gefahrlos: setzt ein Feld per Name und wendet es an.
func _on_slider(value: float, field: StringName) -> void:
	Settings.data.display.set(field, value)
	Settings.commit(&"display")


## Vor der ersten riskierten Änderung die Werte als Kopie merken.
func _begin_risky_change() -> void:
	if _backup == null:
		_backup = Settings.data.display.duplicate_settings()


## Riskierte Änderung anwenden, Zeilen auffrischen und den Dialog öffnen.
func _commit_risky() -> void:
	Settings.commit(&"display")
	refresh()
	if _dialog == null:
		_open_dialog()


## Dialog mit Klicksperre über dem Menü einhängen und seine Signale verbinden.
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
	_dialog.theme = NeonThemeBuilder.build()
	_dialog_layer.add_child(_dialog)
	_dialog.confirmed.connect(_on_dialog_confirmed)
	_dialog.reverted.connect(_on_dialog_reverted)


## Dialog entfernen, die Kopie fallen lassen und den Fokus zurückholen.
func _close_dialog() -> void:
	_dialog_layer.queue_free()
	_dialog = null
	_dialog_layer = null
	_backup = null
	_window_mode_row.focus_control().grab_focus()


## Anzeige ist gut: Dialog schließen, Kopie verwerfen.
func _on_dialog_confirmed() -> void:
	_close_dialog()


## Zeit abgelaufen oder „Zurücksetzen“: alte Werte wiederherstellen.
func _on_dialog_reverted() -> void:
	if _backup != null:
		Settings.data.display = _backup
		Settings.commit(&"display")
	_close_dialog()
	refresh()
