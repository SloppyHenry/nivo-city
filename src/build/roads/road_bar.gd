class_name RoadBar
extends HFlowContainer
## "Streets" dock bar: tool (straight, curve, grid, rebuild, demolish, move), street type,
## grid spacing, save. Appears when the "Street" tool is selected.

signal mode_selected(mode: int)
signal class_selected(cls_name: String)
signal spacing_changed(meters: float)
signal save_pressed

const MODES: Array = [
	[RoadTool.Mode.STRAIGHT, "Gerade", "Gerade, verkettet (1)"],
	[RoadTool.Mode.CURVE, "Kurve", "Start · Richtung · Ende, danach tangential weiter (2)"],
	[RoadTool.Mode.GRID, "Raster", "Rechteck aufziehen, Abstand rechts einstellen (3)"],
	[RoadTool.Mode.REBUILD, "Umbauen", "Typ einer Straße wechseln (4)"],
	[RoadTool.Mode.DEMOLISH, "Abriss", "Straße abreißen (5)"],
	[RoadTool.Mode.MOVE, "Verschieben", "Kreuzung oder Ende anklicken, bewegen, klicken (6)"],
]

var _buttons := {}
var _types: OptionButton
var _status: Label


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
		b.pressed.connect(func() -> void: mode_selected.emit(mode))
		add_child(b)
		_buttons[mode] = b
	(_buttons[RoadTool.Mode.STRAIGHT] as Button).button_pressed = true
	add_child(VSeparator.new())
	_types = OptionButton.new()
	_types.focus_mode = Control.FOCUS_NONE
	for t: Array in RoadRules.TYPES:
		_types.add_item(str(t[1]))
	_types.item_selected.connect(
		func(i: int) -> void: class_selected.emit(str(RoadRules.TYPES[i][0]))
	)
	add_child(_types)
	_spacing()
	var save := Button.new()
	save.text = "Speichern"
	save.focus_mode = Control.FOCUS_NONE
	save.pressed.connect(save_pressed.emit)
	add_child(save)
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 8)
	add_child(_status)


func _spacing() -> void:
	var lab := Label.new()
	lab.text = "Abstand"
	lab.add_theme_font_size_override("font_size", 8)
	add_child(lab)
	var box := SpinBox.new()
	box.min_value = 16.0
	box.max_value = 200.0
	box.step = 8.0
	box.value = 48.0
	box.suffix = "m"
	box.value_changed.connect(func(v: float) -> void: spacing_changed.emit(v))
	add_child(box)


## Selects the tool from outside (keys 1–6).
func select_mode(mode: int) -> void:
	(_buttons[mode] as Button).button_pressed = true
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
