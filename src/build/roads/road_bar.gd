class_name RoadBar
extends HFlowContainer
## "Streets" context bar: tool (straight, curve, grid, rebuild, move), street type, the one
## height of the next point ([RoadLift], also Page Up/Down), construction kind and
## underground view ([RoadKindRow]) and grid spacing (only for the grid). Demolishing sits
## in the central demolish tool of the dock. Appears
## when the "Street" tool is selected; buttons only, so the gamepad reaches everything
## (D-pad down into the bar).

signal mode_selected(mode: int)
signal class_selected(cls_name: String)
signal spacing_changed(meters: float)
## Height stepper: -1 lowers, +1 raises the next point by one step.
signal lift_step(direction: int)
signal finish_pressed
signal back_pressed
signal names_submitted(name_de: String, name_en: String)
## Buttons came or went: the context bar measures again.
signal resized_content

const MODES: Array = [
	[RoadTool.Mode.STRAIGHT, "Gerade", "Gerade, verkettet (Umschalt+1)"],
	[
		RoadTool.Mode.CURVE,
		"Kurve",
		"Start · Ecke · Ende, am Straßenende tangential weiter (Umschalt+2)"
	],
	[RoadTool.Mode.GRID, "Raster", "Rechteck aufziehen, Abstand rechts einstellen (Umschalt+3)"],
	[RoadTool.Mode.REBUILD, "Umbauen", "Typ einer Straße wechseln (Umschalt+4)"],
	[
		RoadTool.Mode.MOVE,
		"Verschieben",
		"Kreuzung oder Ende anklicken, bewegen, klicken (Umschalt+5)"
	],
	[
		RoadTool.Mode.RENAME,
		"Namen",
		"Straße anklicken und deutsche/englische Namen ändern (Umschalt+6)"
	],
]

var _buttons := {}
var _types: OptionButton
var _status: Label
var _lift: Label
## Grid spacing in m.
var spacing := ToolStepper.new("Abstand", 16.0, 200.0, 8.0, 48.0, " m")
var _draw_btns: Array[Button] = []
## Height stepper, only for the forms that use it.
var _height_box: Array[Control] = []
## Construction kind and underground view.
var kind_row := RoadKindRow.new()
var _name_de: LineEdit
var _name_en: LineEdit
var _name_box: Array[Control] = []


func _ready() -> void:
	var group := ButtonGroup.new()
	for m: Array in MODES:
		var b := Button.new()
		b.text = str(m[1])
		b.tooltip_text = str(m[2])
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		var mode: int = m[0]
		NeonMenuStyle.style_button(b, false)
		b.add_theme_font_size_override("font_size", 6)
		b.pressed.connect(
			func() -> void:
				_lit_modes(mode)
				_show_options(mode)
				mode_selected.emit(mode)
		)
		add_child(b)
		_buttons[mode] = b
	(_buttons[RoadTool.Mode.STRAIGHT] as Button).button_pressed = true
	_lit_modes(RoadTool.Mode.STRAIGHT)
	add_child(VSeparator.new())
	_types = OptionButton.new()
	_types.focus_mode = Control.FOCUS_NONE
	NeonMenuStyle.style_button(_types, false)
	_types.add_theme_font_size_override("font_size", 6)
	for t: Array in RoadRules.TYPES:
		_types.add_item(str(t[1]))
	_types.item_selected.connect(
		func(i: int) -> void: class_selected.emit(str(RoadRules.TYPES[i][0]))
	)
	add_child(_types)
	_height()
	add_child(kind_row)
	_name_inputs()
	_spacing()
	_actions()
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 6)
	_status.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	add_child(_status)


func _lit_modes(active_mode: int) -> void:
	for k: Variant in _buttons:
		NeonMenuStyle.set_lit(_buttons[k] as Button, int(k) == active_mode)


func _spacing() -> void:
	spacing.changed.connect(spacing_changed.emit)
	add_child(spacing)
	_show_options(RoadTool.Mode.STRAIGHT)


## "Fertig" and "Zurück", only while something is being drawn.
func _actions() -> void:
	var tips := ["Straße beenden (Rechtsklick, Enter)", "Letzten Punkt zurück (Rücktaste)"]
	_draw_btns = [
		ToolModes.action(&"check", "Fertig", tips[0], finish_pressed.emit),
		ToolModes.action(&"undo", "Zurück", tips[1], back_pressed.emit),
	]
	for b: Button in _draw_btns:
		b.visible = false
		add_child(b)


func show_drawing(on: bool) -> void:
	if _draw_btns[0].visible == on:
		return
	for b: Button in _draw_btns:
		b.visible = on
	resized_content.emit()


## Height stepper "Höhe − [Boden] +": height of the next clicked point above the terrain.
func _height() -> void:
	var lab := Label.new()
	lab.text = "Höhe"
	lab.add_theme_font_size_override("font_size", 6)
	lab.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	add_child(lab)
	var minus := _step_button("−", "Nächster Punkt tiefer (Bild ab): unter dem Gelände Tunnel", -1)
	add_child(minus)
	_lift = Label.new()
	_lift.custom_minimum_size = Vector2(34.0, 0.0)
	_lift.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lift.add_theme_font_size_override("font_size", 6)
	if UiFonts.sans() != null:
		_lift.add_theme_font_override("font", UiFonts.sans())
	add_child(_lift)
	var plus := _step_button("+", "Nächster Punkt höher (Bild auf): über dem Gelände Brücke", 1)
	add_child(plus)
	_height_box = [lab, minus, _lift, plus]
	show_lift(0.0)


func _step_button(text_value: String, tip: String, dir: int) -> Button:
	var b := Button.new()
	b.text = text_value
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	NeonMenuStyle.style_button(b, false)
	b.add_theme_font_size_override("font_size", 6)
	b.pressed.connect(func() -> void: lift_step.emit(dir))
	return b


## Shows the height of the next point: "Boden", "+4 m", "−6 m".
func show_lift(offset: float) -> void:
	_lift.text = lift_text(offset)


static func lift_text(offset: float) -> String:
	if absf(offset) < 0.05:
		return "Boden"
	return ("+%d m" if offset > 0.0 else "−%d m") % absi(roundi(offset))


func _show_options(mode: int) -> void:
	spacing.visible = mode == RoadTool.Mode.GRID
	for c: Control in _height_box:
		c.visible = RoadTool.HEIGHT_MODES.has(mode)
	for c: Control in _name_box:
		c.visible = mode == RoadTool.Mode.RENAME
	kind_row.show_kinds(RoadTool.HEIGHT_MODES.has(mode))


func _name_inputs() -> void:
	_name_de = _name_field("Deutsch")
	_name_en = _name_field("English")
	var apply_btn := ToolModes.action(&"check", "OK", "Straßennamen übernehmen", _emit_names)
	_name_box = [_name_de, _name_en, apply_btn]
	for c: Control in _name_box:
		c.visible = false
		add_child(c)


func _name_field(hint: String) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = hint
	e.custom_minimum_size = Vector2(96.0, 0.0)
	e.add_theme_font_size_override("font_size", 6)
	e.text_submitted.connect(func(_t: String) -> void: _emit_names())
	return e


func _emit_names() -> void:
	names_submitted.emit(_name_de.text, _name_en.text)


func show_segment_names(de: String, en: String) -> void:
	if _name_de != null:
		_name_de.text = de
	if _name_en != null:
		_name_en.text = en


func wire_names(tool: RoadTool) -> void:
	tool.segment_picked.connect(
		func(_id: int, de: String, en: String) -> void: show_segment_names(de, en)
	)
	names_submitted.connect(
		func(de: String, en: String) -> void:
			if tool.selected_seg < 0 or tool.editor == null:
				return
			var res := tool.editor.apply(
				"Straßenname", RoadEdit.set_names.bind(tool.editor.map, tool.selected_seg, de, en)
			)
			if not res.is_empty():
				tool.committed.emit(res)
	)


## Shift+digit: the [param i]-th form; false if there is none.
func pick(i: int) -> bool:
	if i < MODES.size():
		select_mode(int(MODES[i][0]))
	return i < MODES.size()


## Selects the tool from outside (keys 1–5).
func select_mode(mode: int) -> void:
	(_buttons[mode] as Button).button_pressed = true
	_lit_modes(mode)
	_show_options(mode)
	mode_selected.emit(mode)


func set_status(text: String) -> void:
	_status.text = text


## Selects street type [param cls] from outside (picked in the world).
func select_class(cls: String) -> void:
	for i: int in RoadRules.TYPES.size():
		if str(RoadRules.TYPES[i][0]) == cls:
			_types.select(i)
			class_selected.emit(cls)
			return
