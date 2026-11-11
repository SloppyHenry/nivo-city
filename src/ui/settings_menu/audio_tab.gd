class_name AudioTab
extends VBoxContainer
## Reiter „Audio“: vier Lautstärke-Slider in % und ein Schalter.
##
## Die Zeilen werden erst mit [method add_child] eingehängt und danach
## bestückt, weil die Row-Szenen `@onready`-Variablen verwenden.

const SLIDER_ROW: PackedScene = preload("res://src/ui/components/setting_rows/slider_row.tscn")
const TOGGLE_ROW: PackedScene = preload("res://src/ui/components/setting_rows/toggle_row.tscn")

const VOLUME_FIELDS: Array[StringName] = [&"master", &"music", &"sfx", &"ambience"]
const VOLUME_LABELS: PackedStringArray = [
	"Gesamtlautstärke",
	"Musik",
	"Effekte",
	"Stadtgeräusche",
]

var _sliders: Array[SliderRow] = []
var _mute_row: ToggleRow


## Zeilen erzeugen: einhängen, beschriften, Signal verbinden, Werte auffrischen.
func _ready() -> void:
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


## Name der Sektion, die dieser Reiter betreut.
func section_name() -> StringName:
	return &"audio"


## Alle Zeilen mit den aktuellen Werten der Sektion befüllen.
func refresh() -> void:
	for i: int in _sliders.size():
		var value: float = float(Settings.data.audio.get(VOLUME_FIELDS[i]))
		_sliders[i].set_range(0.0, 1.0, 0.05, value, SliderRow.format_percent)
	_mute_row.set_pressed_silently(Settings.data.audio.mute_unfocused)


## Erstes Steuerelement des Reiters, damit das Menü den Fokus setzen kann.
func first_focus() -> Control:
	if _sliders.is_empty():
		return null
	return _sliders[0].focus_control()


## Lautstärke in die Sektion schreiben und sofort anwenden.
func _on_volume_changed(value: float, field: StringName) -> void:
	Settings.data.audio.set(field, value)
	Settings.commit(&"audio")


## „Stumm im Hintergrund“ in die Sektion schreiben und sofort anwenden.
func _on_mute_toggled(value: bool) -> void:
	Settings.data.audio.mute_unfocused = value
	Settings.commit(&"audio")
