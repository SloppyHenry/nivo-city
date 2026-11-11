class_name ToggleRow
extends HBoxContainer
## Einstellungszeile mit Beschriftung und An-/Aus-Schaltfläche (CheckButton).
##
## Der Zustand wird ohne Signal gesetzt, damit das Menü keine Rückkopplung
## auslöst; der Text des Knopfs zeigt "An" oder "Aus".

signal toggled(value: bool)

var _tooltip: String = ""

@onready var _label: Label = %Label
@onready var _toggle: CheckButton = %Toggle


## Signal des CheckButtons verbinden und den Anfangsttext setzen.
func _ready() -> void:
	_toggle.toggled.connect(_on_toggled)
	_toggle.text = "Aus"


## Beschriftung setzen und den Tooltip für Zeile, Label und Steuerelement merken.
func setup(label_text: String, tooltip: String = "") -> void:
	_label.text = label_text
	_tooltip = tooltip
	tooltip_text = tooltip
	_label.tooltip_text = tooltip
	_toggle.tooltip_text = tooltip


## Knopf sperren oder freigeben; im gesperrten Zustand den Grundtext zeigen.
func set_disabled(value: bool, reason: String) -> void:
	_toggle.disabled = value
	if value:
		tooltip_text = reason
		_label.tooltip_text = reason
		_toggle.tooltip_text = reason
		_label.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
		return
	_label.remove_theme_color_override("font_color")
	tooltip_text = _tooltip
	_label.tooltip_text = _tooltip
	_toggle.tooltip_text = _tooltip


## Steuerelement zurückgeben, damit das Menü den Fokus setzen kann.
func focus_control() -> Control:
	return _toggle


## Zustand ohne Signal setzen (set_pressed_no_signal löst kein Signal aus).
func set_pressed_silently(value: bool) -> void:
	_toggle.set_pressed_no_signal(value)
	_update_text(value)


## Knopftext auf den Zustand anpassen.
func _update_text(value: bool) -> void:
	_toggle.text = "An" if value else "Aus"


## Klick des Knopfs: Text anpassen und weitermelden.
func _on_toggled(value: bool) -> void:
	_update_text(value)
	toggled.emit(value)
