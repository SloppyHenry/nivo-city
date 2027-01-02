class_name MapLoadDialog
extends PanelContainer
## Question before another map replaces one with unsaved changes. Covers the map menu and
## offers to save first, to open without saving or to stay. Without changes nothing is asked.

## "save" false: open without saving.
signal chosen(save: bool)
signal cancelled

var _text: Label
var _save: Button
var _discard: Button


func _ready() -> void:
	theme = UiTheme.build()
	name = "LadeDialog"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())  # the menu is the frame
	var box := VBoxContainer.new()
	box.name = "Inhalt"
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.custom_minimum_size.x = 220.0
	box.add_theme_constant_override(&"separation", 5)
	add_child(box)
	var title := _label(box, "Titel", NeonMenuStyle.SIZE_TITLE, NeonPalette.MOON)
	title.text = "Ungespeicherte Änderungen"
	if UiFonts.sans_medium() != null:
		title.add_theme_font_override(&"font", UiFonts.sans_medium())
	_text = _label(box, "Frage", NeonMenuStyle.SIZE_SMALL, NeonPalette.UI_TEXT_DIM)
	box.add_child(NeonMenuStyle.divider())
	_save = _button(box, "BtnSpeichernOeffnen", "Speichern und öffnen", true)
	_save.pressed.connect(func() -> void: _close(true))
	_discard = _button(box, "BtnOhneSpeichern", "Ohne Speichern öffnen", false)
	_discard.pressed.connect(func() -> void: _close(false))
	_button(box, "BtnAbbrechen", "Abbrechen", false).pressed.connect(
		func() -> void:
			visible = false
			cancelled.emit()
	)


## [param current] is the map with the changes; [param can_save] false while it has no folder.
func open(current: String, can_save: bool) -> void:
	_text.text = "„%s“ wurde geändert und noch nicht gespeichert." % current
	_save.visible = can_save
	visible = true
	(_save if can_save else _discard).grab_focus.call_deferred()


func _close(save: bool) -> void:
	visible = false
	chosen.emit(save)


func _label(parent: Node, node_name: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.name = node_name
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override(&"font_size", font_size)
	l.add_theme_color_override(&"font_color", color)
	parent.add_child(l)
	return l


func _button(parent: Node, node_name: String, text: String, primary: bool) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.custom_minimum_size = Vector2(0.0, 20.0)
	NeonMenuStyle.style_button(b, primary)
	b.add_theme_font_size_override(&"font_size", NeonMenuStyle.SIZE_ROW)
	parent.add_child(b)
	return b
