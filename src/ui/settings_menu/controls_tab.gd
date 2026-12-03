class_name ControlsTab
extends VBoxContainer
## Reiter „Steuerung“: Empfindlichkeit und Y-Umkehr der Kamera zu Fuß.

const SLIDER_ROW: PackedScene = preload("res://src/ui/components/setting_rows/slider_row.tscn")
const TOGGLE_ROW: PackedScene = preload("res://src/ui/components/setting_rows/toggle_row.tscn")

var _sensitivity: SliderRow
var _invert: ToggleRow


func _ready() -> void:
	_sensitivity = SLIDER_ROW.instantiate() as SliderRow
	add_child(_sensitivity)
	_sensitivity.setup("Kamera-Empfindlichkeit")
	_sensitivity.value_changed.connect(_on_sensitivity)
	_invert = TOGGLE_ROW.instantiate() as ToggleRow
	add_child(_invert)
	_invert.setup("Y-Achse umkehren")
	_invert.toggled.connect(_on_invert)
	refresh()


func section_name() -> StringName:
	return &"controls"


func refresh() -> void:
	var data: ControlsSettings = Settings.data.controls
	_sensitivity.set_range(
		ControlsSettings.MIN_LOOK_SENSITIVITY,
		ControlsSettings.MAX_LOOK_SENSITIVITY,
		0.05,
		data.look_sensitivity,
		SliderRow.format_percent
	)
	_invert.set_pressed_silently(data.invert_y)


func first_focus() -> Control:
	return null if _sensitivity == null else _sensitivity.focus_control()


func _on_sensitivity(value: float) -> void:
	Settings.data.controls.look_sensitivity = value
	Settings.commit(&"controls")


func _on_invert(value: bool) -> void:
	Settings.data.controls.invert_y = value
	Settings.commit(&"controls")
