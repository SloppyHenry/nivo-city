class_name ControlsTab
extends VBoxContainer
## "Controls" tab: mouse and keyboard, then "Controller & Steam Deck" with the detected pad,
## stick, gyro, rumble, button names, controller HUD and the layout overview
## (docs/concepts/CONTROLLER.md).

const SLIDER_ROW: PackedScene = preload("res://src/ui/components/setting_rows/slider_row.tscn")
const TOGGLE_ROW: PackedScene = preload("res://src/ui/components/setting_rows/toggle_row.tscn")
const OPTION_ROW: PackedScene = preload("res://src/ui/components/setting_rows/option_row.tscn")
const NO_GYRO := "Dieser Controller meldet keinen Gyro an das Spiel (Steam Input: dort einstellen)"
## Pad layout in Xbox names, shown in those of the pad in use.
const LAYOUT := (
	"Zu Fuß: L-Stick laufen · R-Stick umsehen · A rennen · X benutzen · Y einsteigen\n"
	+ "Auto: RT Gas · LT Bremse/Rückwärts · L-Stick lenken · X Handbremse · R3 Hupe\n"
	+ "Fenster: ← Aufträge · → Inventar · ↓ Karte · ↑ Chat (Mehrspieler) · RB Schicht-Spiel\n"
	+ "Im Fenster: Steuerkreuz wählen · A bestätigen · X entfernen · Y Extra · B schließen\n"
	+ "View: Ansicht wechseln · Start: Pause und Einstellungen"
)

## Slider fields: [field, label, min, max, step, percent].
const SLIDERS := [
	["look_sensitivity", "Kamera-Empfindlichkeit", 0.25, 3.0, 0.05, true],
	["pad_look_sensitivity", "Stick-Empfindlichkeit", 0.25, 3.0, 0.05, true],
	["pad_deadzone", "Stick-Totzone", 0.05, 0.4, 0.01, true],
	["gyro_sensitivity", "Gyro-Empfindlichkeit", 0.5, 4.0, 0.1, true],
	["vibration", "Vibration", 0.0, 1.0, 0.05, true],
]

var _sliders := {}
var _toggles := {}
var _prompts: OptionRow
var _pad_hud: OptionRow
var _device: Label
var _layout: Label


func _ready() -> void:
	add_child(NeonMenuStyle.heading("Maus & Tastatur"))
	_add_slider(0)
	_add_toggle("invert_y", "Y-Achse umkehren")
	_add_heading("Controller & Steam Deck")
	_device = _info_label(NeonPalette.UI_TEXT)
	_add_slider(1)
	_add_toggle("pad_invert_y", "Y-Achse umkehren (Controller)")
	_add_slider(2)
	_add_toggle("gyro", "Gyro-Steuerung (zu Fuß)")
	_add_slider(3)
	_add_slider(4)
	_prompts = _add_option("Tastensymbole", ControlsSettings.PROMPTS_LABELS)
	_prompts.value_changed.connect(_on_prompts)
	_pad_hud = _add_option("Controller-HUD", ControlsSettings.PAD_HUD_LABELS)
	_pad_hud.value_changed.connect(_on_pad_hud)
	_add_heading("Belegung")
	_layout = _info_label(NeonPalette.UI_TEXT_DIM)
	Input.joy_connection_changed.connect(_on_joy_changed)
	refresh()


func section_name() -> StringName:
	return &"controls"


func refresh() -> void:
	var data: ControlsSettings = Settings.data.controls
	for i: int in SLIDERS.size():
		var spec: Array = SLIDERS[i]
		var row: SliderRow = _sliders[spec[0]]
		var value := float(data.get(spec[0]))
		row.set_range(spec[2], spec[3], spec[4], value, SliderRow.format_percent)
	for field: String in _toggles:
		(_toggles[field] as ToggleRow).set_pressed_silently(bool(data.get(field)))
	_prompts.set_selected(data.prompts)
	_pad_hud.set_selected(data.pad_hud)
	_refresh_device()


func first_focus() -> Control:
	var first: SliderRow = _sliders.get(SLIDERS[0][0])
	return null if first == null else first.focus_control()


func _refresh_device() -> void:
	_device.text = "Erkannt: " + PadDevice.describe()
	_layout.text = PadMode.text(LAYOUT)
	var gyro_ok := PadDevice.has_gyro() or Input.get_connected_joypads().is_empty()
	(_toggles["gyro"] as ToggleRow).set_disabled(not gyro_ok, NO_GYRO)
	(_sliders["gyro_sensitivity"] as SliderRow).set_disabled(not gyro_ok, NO_GYRO)


func _add_slider(index: int) -> void:
	var spec: Array = SLIDERS[index]
	var row := SLIDER_ROW.instantiate() as SliderRow
	add_child(row)
	row.setup(spec[1])
	row.value_changed.connect(_on_value.bind(spec[0]))
	_sliders[spec[0]] = row


func _add_toggle(field: String, label: String) -> void:
	var row := TOGGLE_ROW.instantiate() as ToggleRow
	add_child(row)
	row.setup(label)
	row.toggled.connect(_on_value.bind(field))
	_toggles[field] = row


func _add_option(label: String, items: PackedStringArray) -> OptionRow:
	var row := OPTION_ROW.instantiate() as OptionRow
	add_child(row)
	row.setup(label)
	row.set_items(items, 0)
	return row


func _info_label(color: Color) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", color)
	add_child(label)
	return label


## A section heading with some room above it.
func _add_heading(text: String) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = 6.0
	add_child(gap)
	add_child(NeonMenuStyle.heading(text))


func _on_value(value: Variant, field: String) -> void:
	Settings.data.controls.set(field, value)
	Settings.commit(&"controls")
	if field == "vibration":
		PadRumble.pulse(0.4, 0.8, 0.2)


func _on_prompts(index: int) -> void:
	Settings.data.controls.prompts = index as ControlsSettings.Prompts
	Settings.commit(&"controls")
	_refresh_device()


func _on_pad_hud(index: int) -> void:
	Settings.data.controls.pad_hud = index as ControlsSettings.HudMode
	Settings.commit(&"controls")
	_refresh_device()


func _on_joy_changed(_device_id: int, _connected: bool) -> void:
	_refresh_device()
