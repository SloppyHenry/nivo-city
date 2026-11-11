class_name OptionRow
extends HBoxContainer
## Einstellungszeile mit Beschriftung und Auswahlfeld (OptionButton).
##
## Werte werden immer ohne Signal gesetzt, damit das Menü keine Rückkopplung
## auslöst. Der Index geht von links nach rechts in die Settings-Reiter.

signal value_changed(index: int)

var _tooltip: String = ""

@onready var _label: Label = %Label
@onready var _option: OptionButton = %Option


## Auswahl-Signal des OptionButtons verbinden.
func _ready() -> void:
	_option.item_selected.connect(_on_item_selected)


## Beschriftung setzen und den Tooltip für Zeile, Label und Steuerelement merken.
func setup(label_text: String, tooltip: String = "") -> void:
	_label.text = label_text
	_tooltip = tooltip
	tooltip_text = tooltip
	_label.tooltip_text = tooltip
	_option.tooltip_text = tooltip


## Steuerelement sperren oder freigeben; im gesperrten Zustand den Grundtext zeigen.
func set_disabled(value: bool, reason: String) -> void:
	_option.disabled = value
	if value:
		tooltip_text = reason
		_label.tooltip_text = reason
		_option.tooltip_text = reason
		_label.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
		return
	_label.remove_theme_color_override("font_color")
	tooltip_text = _tooltip
	_label.tooltip_text = _tooltip
	_option.tooltip_text = _tooltip


## Steuerelement zurückgeben, damit das Menü den Fokus setzen kann.
func focus_control() -> Control:
	return _option


## Optionen bauen und den gewählten Index ohne Signal setzen.
func set_items(labels: PackedStringArray, selected: int) -> void:
	_option.clear()
	for label: String in labels:
		_option.add_item(label)
	if selected >= 0 and selected < labels.size():
		_option.select(selected)


## Auswahl ohne Signal ändern (OptionButton.select löst kein Signal aus).
func set_selected(index: int) -> void:
	_option.select(index)


## Aktuell gewählter Index, ohne Signal zu lesen.
func get_selected() -> int:
	return _option.get_selected_index()


## Auswahl des Nutzers: Index weitermelden.
func _on_item_selected(index: int) -> void:
	value_changed.emit(index)
