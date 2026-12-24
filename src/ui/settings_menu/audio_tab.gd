class_name AudioTab
extends VBoxContainer
## "Audio" tab: five volume sliders in % and a switch.
##
## The rows are attached with [method add_child] first and filled
## afterwards, because the row scenes use `@onready` variables.

const SLIDER_ROW: PackedScene = preload("res://src/ui/components/setting_rows/slider_row.tscn")
const TOGGLE_ROW: PackedScene = preload("res://src/ui/components/setting_rows/toggle_row.tscn")

const VOLUME_FIELDS: Array[StringName] = [&"master", &"music", &"sfx", &"ambience", &"other_cars"]
const VOLUME_LABELS: PackedStringArray = [
	"Gesamtlautstärke",
	"Musik",
	"Effekte",
	"Stadtgeräusche",
	"Musik aus fremden Autos",
]

var _sliders: Array[SliderRow] = []
var _mute_row: ToggleRow


## Creates the rows: attach, label, connect signals, refresh values.
func _ready() -> void:
	add_child(NeonMenuStyle.heading("Lautstärke"))
	for i: int in VOLUME_FIELDS.size():
		var row: SliderRow = SLIDER_ROW.instantiate() as SliderRow
		add_child(row)
		row.setup(VOLUME_LABELS[i])
		row.value_changed.connect(_on_volume_changed.bind(VOLUME_FIELDS[i]))
		_sliders.append(row)
	_mute_row = TOGGLE_ROW.instantiate() as ToggleRow
	add_child(_mute_row)
	_mute_row.setup("Stumm im Hintergrund")
	_mute_row.toggled.connect(_on_mute_toggled)
	refresh()


## Name of the section this tab manages.
func section_name() -> StringName:
	return &"audio"


## Fills all rows with the section's current values.
func refresh() -> void:
	for i: int in _sliders.size():
		var value: float = float(Settings.data.audio.get(VOLUME_FIELDS[i]))
		_sliders[i].set_range(0.0, 1.0, 0.05, value, SliderRow.format_percent)
	_mute_row.set_pressed_silently(Settings.data.audio.mute_unfocused)


## First control of the tab, so the menu can set the focus.
func first_focus() -> Control:
	if _sliders.is_empty():
		return null
	return _sliders[0].focus_control()


## Writes the volume to the section and applies it right away.
func _on_volume_changed(value: float, field: StringName) -> void:
	Settings.data.audio.set(field, value)
	Settings.commit(&"audio")


## Writes "Mute in background" to the section and applies it right away.
func _on_mute_toggled(value: bool) -> void:
	Settings.data.audio.mute_unfocused = value
	Settings.commit(&"audio")
