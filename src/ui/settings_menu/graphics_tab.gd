class_name GraphicsTab
extends VBoxContainer
## "Graphics" tab with a preset; every change switches the preset
## via `GraphicsPresets.detect()`.
##
## The rows are attached with [method add_child] first and filled afterwards,
## because the row scenes use `@onready` variables.

const OPTION_ROW: PackedScene = preload("res://src/ui/components/setting_rows/option_row.tscn")
const SLIDER_ROW: PackedScene = preload("res://src/ui/components/setting_rows/slider_row.tscn")
const TOGGLE_ROW: PackedScene = preload("res://src/ui/components/setting_rows/toggle_row.tscn")

var _preset_row: OptionRow
var _render_row: OptionRow
var _glow_row: SliderRow
var _fog_row: SliderRow
var _volumetric_row: ToggleRow
var _light_row: OptionRow
var _shadows_row: OptionRow
var _ssao_row: ToggleRow
var _ssr_row: ToggleRow
var _view_row: OptionRow
var _citizen_row: SliderRow
var _traffic_row: SliderRow
var _fov_row: SliderRow
var _scanlines_row: ToggleRow


## Creates rows, connects signals and refreshes values.
func _ready() -> void:
	_build_rows_a()
	_build_rows_b()
	refresh()


## Rows 1–7: preset, pixel size, glow, fog, fog mode, light, shadow.
func _build_rows_a() -> void:
	add_child(NeonMenuStyle.heading("Grafikqualität"))
	_preset_row = _add_option(
		&"preset", "Qualitätsprofil", "Bestimmt die allgemeine Grafikqualität des Spiels."
	)
	_preset_row.set_segmented(SettingsOptions.Preset.CUSTOM)
	_preset_row.value_changed.connect(_on_preset)
	_render_row = _add_option(
		&"render_height",
		"Pixelgröße",
		"Kleinere Werte zeichnen gröbere Pixel und laufen schneller."
	)
	_render_row.value_changed.connect(_on_render_height)
	_glow_row = _add_slider(
		&"glow",
		"Neon-Glow",
		"Wie weit Neon, Lampen und Fenster strahlen. 0 schaltet das Strahlen ab."
	)
	_glow_row.value_changed.connect(_on_slider.bind(&"glow"))
	_fog_row = _add_slider(
		&"fog", "Nebel", "Dunst in der Ferne. Das Wetter verstärkt ihn; 0 % schaltet ihn ab."
	)
	_fog_row.value_changed.connect(_on_slider.bind(&"fog"))
	_volumetric_row = _add_toggle(
		&"volumetric_fog",
		"Volumetrischer Nebel",
		"Lichtkegel leuchten im Dunst. Kostet viel Leistung."
	)
	_volumetric_row.toggled.connect(_on_toggle.bind(&"volumetric_fog"))
	_light_row = _add_option(
		&"light_quality",
		"Beleuchtung",
		"So viele Lampen werfen gleichzeitig echtes Licht. Ultra spiegelt auch das Wasser."
	)
	_light_row.value_changed.connect(_on_enum.bind(&"light_quality"))
	_shadows_row = _add_option(
		&"shadows",
		"Schatten",
		"Niedrig: Mondschatten. Hoch: weiter reichend, dazu die nächsten Laternen."
	)
	_shadows_row.value_changed.connect(_on_enum.bind(&"shadows"))


## Rows 8–14: SSAO, SSR, view distance, population, traffic, field of view, scanlines.
func _build_rows_b() -> void:
	add_child(NeonMenuStyle.heading("Anzeigeoptionen"))
	_ssao_row = _add_toggle(
		&"ssao", "Umgebungsverdeckung", "Dunklere Ecken und Kanten, wo wenig Licht hinkommt."
	)
	_ssao_row.toggled.connect(_on_toggle.bind(&"ssao"))
	_ssr_row = _add_toggle(
		&"ssr", "Spiegelungen (nasse Straße)", "Lichter spiegeln sich auf nassem Boden."
	)
	_ssr_row.toggled.connect(_on_toggle.bind(&"ssr"))
	add_child(NeonMenuStyle.heading("Stadt & Kamera"))
	_view_row = _add_option(&"view_distance", "Sichtweite", "Bis wohin die Stadt gezeichnet wird.")
	_view_row.value_changed.connect(_on_enum.bind(&"view_distance"))
	_citizen_row = _add_slider(
		&"citizen_density",
		"Bevölkerung",
		"Menschen auf den Gehwegen. Als Gast bestimmt der Gastgeber."
	)
	_citizen_row.value_changed.connect(_on_slider.bind(&"citizen_density"))
	_traffic_row = _add_slider(
		&"traffic_density", "Verkehr", "Autos auf den Straßen. Als Gast bestimmt der Gastgeber."
	)
	_traffic_row.value_changed.connect(_on_slider.bind(&"traffic_density"))
	_fov_row = _add_slider(&"fov", "Sichtfeld", "Wie viel links und rechts ins Bild passt.")
	_fov_row.value_changed.connect(_on_fov)
	_scanlines_row = _add_toggle(
		&"scanlines", "Scanlines (Retro)", "Dunkle Bildzeilen wie auf einem Röhrenbildschirm."
	)
	_scanlines_row.toggled.connect(_on_toggle.bind(&"scanlines"))


## Attaches an option row and labels it with a tooltip.
func _add_option(option: StringName, label: String, tooltip: String) -> OptionRow:
	var row: OptionRow = OPTION_ROW.instantiate() as OptionRow
	add_child(row)
	row.setup(label, tooltip)
	row.set_meta(&"option", option)
	return row


## Attaches a slider row and labels it with a tooltip.
func _add_slider(option: StringName, label: String, tooltip: String) -> SliderRow:
	var row: SliderRow = SLIDER_ROW.instantiate() as SliderRow
	add_child(row)
	row.setup(label, tooltip)
	row.set_meta(&"option", option)
	return row


## Attaches a toggle row and labels it with a tooltip.
func _add_toggle(option: StringName, label: String, tooltip: String) -> ToggleRow:
	var row: ToggleRow = TOGGLE_ROW.instantiate() as ToggleRow
	add_child(row)
	row.setup(label, tooltip)
	row.set_meta(&"option", option)
	return row


## Name of the section this tab manages.
func section_name() -> StringName:
	return &"graphics"


## Fills all rows with the section's current values.
func refresh() -> void:
	_refresh_options()
	_refresh_values()


## Option rows with preset, pixel size, light, shadow and view distance labels.
func _refresh_options() -> void:
	var g: GraphicsSettings = Settings.data.graphics
	_preset_row.set_items(SettingsOptions.PRESET_LABELS, g.preset)
	var height_labels: PackedStringArray = PackedStringArray()
	for height: int in SettingsOptions.RENDER_HEIGHTS:
		height_labels.append(SettingsOptions.render_height_label(height))
	_render_row.set_items(height_labels, SettingsOptions.RENDER_HEIGHTS.find(g.render_height))
	var quality_labels: PackedStringArray = PackedStringArray()
	for value: int in SettingsOptions.QUALITY_VALUES:
		quality_labels.append(SettingsOptions.quality_label(value))
	_light_row.set_items(quality_labels, g.light_quality)
	_shadows_row.set_items(SettingsOptions.SHADOWS_LABELS, g.shadows)
	_view_row.set_items(SettingsOptions.VIEW_DISTANCE_LABELS, g.view_distance)


## Fills sliders and toggle rows with the section's values.
func _refresh_values() -> void:
	var g: GraphicsSettings = Settings.data.graphics
	_glow_row.set_range(0.0, 2.0, 0.05, g.glow, SliderRow.format_decimal)
	_fog_row.set_range(0.0, 1.0, 0.05, g.fog, SliderRow.format_percent)
	_volumetric_row.set_pressed_silently(g.volumetric_fog)
	_ssao_row.set_pressed_silently(g.ssao)
	_ssr_row.set_pressed_silently(g.ssr)
	_citizen_row.set_range(0.25, 1.0, 0.05, g.citizen_density, SliderRow.format_percent)
	_traffic_row.set_range(0.25, 1.0, 0.05, g.traffic_density, SliderRow.format_percent)
	_fov_row.set_range(60.0, 100.0, 1.0, float(g.fov), SliderRow.format_int)
	_scanlines_row.set_pressed_silently(g.scanlines)


## First control of the tab, so the menu can set the focus.
func first_focus() -> Control:
	if _preset_row == null:
		return null
	return _preset_row.focus_control()


## Applies a preset or leaves "Custom" and refreshes everything.
func _on_preset(index: int) -> void:
	if index != SettingsOptions.Preset.CUSTOM:
		GraphicsPresets.apply(index, Settings.data.graphics)
	else:
		Settings.data.graphics.preset = index
	Settings.commit(&"graphics")
	refresh()


## Pixel size from the height list; the index comes from the label list.
func _on_render_height(index: int) -> void:
	if index < 0 or index >= SettingsOptions.RENDER_HEIGHTS.size():
		return
	Settings.data.graphics.render_height = SettingsOptions.RENDER_HEIGHTS[index]
	_changed()


## Sets an enum field by name (the setters validate and clamp).
func _on_enum(index: int, field: StringName) -> void:
	Settings.data.graphics.set(field, index)
	_changed()


## Bool-Feld per Name setzen.
func _on_toggle(value: bool, field: StringName) -> void:
	Settings.data.graphics.set(field, value)
	_changed()


## Sets a float field by name; the setters clamp the value.
func _on_slider(value: float, field: StringName) -> void:
	Settings.data.graphics.set(field, value)
	_changed()


## Writes the field of view to the section as an integer.
func _on_fov(value: float) -> void:
	Settings.data.graphics.fov = roundi(value)
	_changed()


## Redetects the preset, sets the preset row without a signal and saves.
func _changed() -> void:
	var g: GraphicsSettings = Settings.data.graphics
	g.preset = GraphicsPresets.detect(g)
	_preset_row.set_selected(g.preset)
	Settings.commit(&"graphics")
