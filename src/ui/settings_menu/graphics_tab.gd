class_name GraphicsTab
extends VBoxContainer
## Reiter „Grafik“ mit Voreinstellung; jede Änderung schaltet die Voreinstellung
## über `GraphicsPresets.detect()` um.
##
## Die Zeilen werden erst mit [method add_child] eingehängt und danach bestückt,
## weil die Row-Szenen `@onready`-Variablen verwenden.

const OPTION_ROW: PackedScene = preload("res://src/ui/components/setting_rows/option_row.tscn")
const SLIDER_ROW: PackedScene = preload("res://src/ui/components/setting_rows/slider_row.tscn")
const TOGGLE_ROW: PackedScene = preload("res://src/ui/components/setting_rows/toggle_row.tscn")
const LATER: String = "Wirkt, sobald die Stadt da ist"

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


## Zeilen anlegen, Signale verbinden und Werte auffrischen.
func _ready() -> void:
	_build_rows_a()
	_build_rows_b()
	refresh()


## Zeilen 1–7: Voreinstellung, Pixelgröße, Glow, Nebel, Nebel-Modus, Licht, Schatten.
func _build_rows_a() -> void:
	_preset_row = _add_option("Voreinstellung")
	_preset_row.value_changed.connect(_on_preset)
	_render_row = _add_option("Pixelgröße")
	_render_row.value_changed.connect(_on_render_height)
	_glow_row = _add_slider("Neon-Glow")
	_glow_row.value_changed.connect(_on_slider.bind(&"glow"))
	_fog_row = _add_slider("Nebel")
	_fog_row.value_changed.connect(_on_slider.bind(&"fog"))
	_volumetric_row = _add_toggle("Volumetrischer Nebel")
	_volumetric_row.toggled.connect(_on_toggle.bind(&"volumetric_fog"))
	_light_row = _add_option("Beleuchtung", LATER)
	_light_row.value_changed.connect(_on_enum.bind(&"light_quality"))
	_shadows_row = _add_option("Schatten", LATER)
	_shadows_row.value_changed.connect(_on_enum.bind(&"shadows"))


## Zeilen 8–14: SSAO, SSR, Sichtweite, Bevölkerung, Verkehr, Sichtfeld, Scanlines.
func _build_rows_b() -> void:
	_ssao_row = _add_toggle("Umgebungsverdeckung")
	_ssao_row.toggled.connect(_on_toggle.bind(&"ssao"))
	_ssr_row = _add_toggle("Spiegelungen (nasse Straße)", LATER)
	_ssr_row.toggled.connect(_on_toggle.bind(&"ssr"))
	_view_row = _add_option("Sichtweite", LATER)
	_view_row.value_changed.connect(_on_enum.bind(&"view_distance"))
	_citizen_row = _add_slider("Bevölkerung", LATER)
	_citizen_row.value_changed.connect(_on_slider.bind(&"citizen_density"))
	_traffic_row = _add_slider("Verkehr", LATER)
	_traffic_row.value_changed.connect(_on_slider.bind(&"traffic_density"))
	_fov_row = _add_slider("Sichtfeld")
	_fov_row.value_changed.connect(_on_fov)
	_scanlines_row = _add_toggle("Scanlines (Retro)")
	_scanlines_row.toggled.connect(_on_toggle.bind(&"scanlines"))


## Auswahlszeile einhängen und mit Tooltip beschriften.
func _add_option(label: String, tooltip: String = "") -> OptionRow:
	var row: OptionRow = OPTION_ROW.instantiate() as OptionRow
	add_child(row)
	row.setup(label, tooltip)
	return row


## Sliderzeile einhängen und mit Tooltip beschriften.
func _add_slider(label: String, tooltip: String = "") -> SliderRow:
	var row: SliderRow = SLIDER_ROW.instantiate() as SliderRow
	add_child(row)
	row.setup(label, tooltip)
	return row


## Schaltzeile einhängen und mit Tooltip beschriften.
func _add_toggle(label: String, tooltip: String = "") -> ToggleRow:
	var row: ToggleRow = TOGGLE_ROW.instantiate() as ToggleRow
	add_child(row)
	row.setup(label, tooltip)
	return row


## Name der Sektion, die dieser Reiter betreut.
func section_name() -> StringName:
	return &"graphics"


## Alle Zeilen mit den aktuellen Werten der Sektion befüllen.
func refresh() -> void:
	_refresh_options()
	_refresh_values()


## Auswahlzeilen mit Preset-, Pixelgrößen-, Licht-, Schatten- und Sichtweiten-Labels.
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


## Slider und Schaltzeilen mit den Werten der Sektion befüllen.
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


## Erstes Steuerelement des Reiters, damit das Menü den Fokus setzen kann.
func first_focus() -> Control:
	if _preset_row == null:
		return null
	return _preset_row.focus_control()


## Preset anwenden oder „Benutzerdefiniert“ stehen lassen und alles auffrischen.
func _on_preset(index: int) -> void:
	if index != SettingsOptions.Preset.CUSTOM:
		GraphicsPresets.apply(index, Settings.data.graphics)
	else:
		Settings.data.graphics.preset = index
	Settings.commit(&"graphics")
	refresh()


## Pixelgröße aus der Höhe-Liste; der Index kommt aus der Label-Liste.
func _on_render_height(index: int) -> void:
	if index < 0 or index >= SettingsOptions.RENDER_HEIGHTS.size():
		return
	Settings.data.graphics.render_height = SettingsOptions.RENDER_HEIGHTS[index]
	_changed()


## Enum-Feld per Name setzen (die Setter validieren und klemmen).
func _on_enum(index: int, field: StringName) -> void:
	Settings.data.graphics.set(field, index)
	_changed()


## Bool-Feld per Name setzen.
func _on_toggle(value: bool, field: StringName) -> void:
	Settings.data.graphics.set(field, value)
	_changed()


## Float-Feld per Name setzen; die Setter klemmen den Wert.
func _on_slider(value: float, field: StringName) -> void:
	Settings.data.graphics.set(field, value)
	_changed()


## Sichtfeld als Ganzzahl in die Sektion schreiben.
func _on_fov(value: float) -> void:
	Settings.data.graphics.fov = roundi(value)
	_changed()


## Preset neu bestimmen, die Preset-Zeile ohne Signal setzen und speichern.
func _changed() -> void:
	var g: GraphicsSettings = Settings.data.graphics
	g.preset = GraphicsPresets.detect(g)
	_preset_row.set_selected(g.preset)
	Settings.commit(&"graphics")
