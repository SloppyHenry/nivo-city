class_name EditorHud
extends Control
## Oberfläche des Gebäude-Editors: Katalog links, Werkzeugleiste oben,
## Hilfe- und Statuszeile unten, Auswahlrechteck beim Auffüllen.

signal tool_changed(fill: bool)
signal undo_pressed
signal back_pressed

const HELP := "Klick setzen · R drehen · Shift frei · Rechtsklick löschen · Strg+Z · WASD · Q/E"
const HELP_FILL := "Modelle wählen (Strg-Klick: mehrere), dann Rechteck über die Fläche ziehen"

var catalog: CatalogPanel
var _status: Label
var _help: Label
var _fill_btn: Button
var _place_btn: Button
var _rect: Panel


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = NeonThemeBuilder.build()
	catalog = CatalogPanel.new()
	add_child(catalog)
	catalog.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	catalog.offset_right = 170
	catalog.offset_bottom = -30
	_build_bar()
	_help = _label(HELP, NeonPalette.UI_TEXT_DIM, -14)
	_status = _label("", NeonPalette.NEON_CYAN, -26)
	_rect = Panel.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(NeonPalette.NEON_CYAN, 0.12)
	box.border_color = NeonPalette.NEON_CYAN
	box.set_border_width_all(1)
	_rect.add_theme_stylebox_override(&"panel", box)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.visible = false
	add_child(_rect)


func _build_bar() -> void:
	var bar := HBoxContainer.new()
	bar.position = Vector2(176, 4)
	bar.add_theme_constant_override(&"separation", 4)
	add_child(bar)
	_place_btn = _button(bar, "Platzieren", func() -> void: _set_fill(false))
	_fill_btn = _button(bar, "Auffüllen", func() -> void: _set_fill(true))
	_place_btn.toggle_mode = true
	_fill_btn.toggle_mode = true
	_place_btn.button_pressed = true
	_button(bar, "Rückgängig", func() -> void: undo_pressed.emit())
	_button(bar, "Zurück", func() -> void: back_pressed.emit())


func _button(bar: Control, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override(&"font_size", 8)
	b.pressed.connect(action)
	bar.add_child(b)
	return b


func _label(text: String, color: Color, top: float) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", 8)
	l.add_theme_color_override(&"font_color", color)
	l.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_left = 176
	l.offset_top = top
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _set_fill(fill: bool) -> void:
	_fill_btn.button_pressed = fill
	_place_btn.button_pressed = not fill
	_help.text = HELP_FILL if fill else HELP
	tool_changed.emit(fill)


func set_status(text: String) -> void:
	_status.text = text


## Auswahlrechteck zwischen [a] und [b] zeigen (Viewport-Koordinaten der Ereignisse).
func show_rect(a: Vector2, b: Vector2) -> void:
	_rect.position = Vector2(minf(a.x, b.x), minf(a.y, b.y))
	_rect.size = (a - b).abs()
	_rect.visible = true


func hide_rect() -> void:
	_rect.visible = false
