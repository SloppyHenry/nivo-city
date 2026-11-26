class_name GreeneryHud
extends Control
## Oberfläche des Bepflanzungs-Editors.

signal tool_changed(tool: String)
signal undo_pressed
signal back_pressed
signal preset_changed(preset: String)
signal density_changed(value: float)
signal min_dist_changed(value: float)
signal side_offset_changed(value: float)
signal ground_changed(ground: String)
signal seed_changed(value: int)
signal reroll_pressed
signal mix_pressed
signal apply_pressed
signal discard_pressed

var catalog: GreeneryCatalogPanel
var generator: GeneratorPanel

var _status: Label
var _help: Label
var _tool := "set"
var _tool_buttons: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = NeonThemeBuilder.build()
	catalog = GreeneryCatalogPanel.new()
	add_child(catalog)
	catalog.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	catalog.offset_left = -190
	catalog.offset_top = 30
	catalog.offset_bottom = -30
	generator = GeneratorPanel.new()
	add_child(generator)
	generator.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	generator.offset_right = 190
	generator.offset_top = 30
	generator.offset_bottom = -30
	generator.visible = false
	generator.preset_changed.connect(func(v: String) -> void: preset_changed.emit(v))
	generator.density_changed.connect(func(v: float) -> void: density_changed.emit(v))
	generator.min_dist_changed.connect(func(v: float) -> void: min_dist_changed.emit(v))
	generator.side_offset_changed.connect(func(v: float) -> void: side_offset_changed.emit(v))
	generator.ground_changed.connect(func(v: String) -> void: ground_changed.emit(v))
	generator.seed_changed.connect(func(v: int) -> void: seed_changed.emit(v))
	generator.reroll_pressed.connect(func() -> void: reroll_pressed.emit())
	generator.mix_pressed.connect(func() -> void: mix_pressed.emit())
	generator.apply_pressed.connect(func() -> void: apply_pressed.emit())
	generator.discard_pressed.connect(func() -> void: discard_pressed.emit())
	_build_bar()
	_help = _label(
		"Klick setzen · Rechtsklick löschen · Strg+Z · WASD · Q/E", NeonPalette.UI_TEXT_DIM, -14
	)
	_status = _label("", NeonPalette.NEON_CYAN, -26)


func _build_bar() -> void:
	var bar := HBoxContainer.new()
	bar.position = Vector2(150, 4)
	bar.add_theme_constant_override(&"separation", 4)
	add_child(bar)
	_tool_button(bar, "Setzen", "set")
	_tool_button(bar, "Löschen", "delete")
	_tool_button(bar, "Fläche", "area")
	_tool_button(bar, "Linie", "line")
	_tool_button(bar, "Rechteck", "rect")
	_tool_button(bar, "Pinsel", "brush")
	_simple_button(bar, "Rückgängig", func() -> void: undo_pressed.emit())
	_simple_button(bar, "Zurück", func() -> void: back_pressed.emit())


func _tool_button(bar: Control, text: String, tool: String) -> void:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override(&"font_size", 8)
	b.pressed.connect(func() -> void: set_tool(tool))
	bar.add_child(b)
	_tool_buttons[tool] = b
	if tool == _tool:
		b.button_pressed = true


func _simple_button(bar: Control, text: String, action: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override(&"font_size", 8)
	b.pressed.connect(action)
	bar.add_child(b)


func _label(text: String, color: Color, top: float) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", 8)
	l.add_theme_color_override(&"font_color", color)
	l.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_left = 196
	l.offset_top = top
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func set_tool(tool: String) -> void:
	_tool = tool
	tool_changed.emit(tool)
	for key: String in _tool_buttons:
		var btn: Button = _tool_buttons[key]
		btn.button_pressed = (key == tool)
	match tool:
		"set":
			_help.text = "Setzen: Klick setzt · R dreht Geist · Rechtsklick löschen"
		"delete":
			_help.text = "Löschen: Klick entfernt Objekt/Fläche · Rechtsklick löschen"
		"area":
			_help.text = "Fläche: Klicks setzen Punkte · Enter/Doppelklick schließt · Esc bricht ab"
		"line":
			_help.text = "Linie: Klicks setzen Punkte · Enter/Doppelklick schließt · Esc bricht ab"
		"rect":
			_help.text = "Rechteck: Ziehen spannt eine Fläche auf · danach Generator einstellen"
		"brush":
			_help.text = "Pinsel: Ziehen streut gewählte Modelle · ein Schritt rückgängig"


func set_status(text: String) -> void:
	_status.text = text


func set_generator_visible(visible: bool) -> void:
	generator.visible = visible


func set_generator_values(area: Dictionary) -> void:
	generator.set_values(area)


func set_generator_count(n: int) -> void:
	generator.set_count(n)
