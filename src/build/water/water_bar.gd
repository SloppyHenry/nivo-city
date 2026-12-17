class_name WaterBar
extends VBoxContainer
## Bar of the water tool: kind (Fluss, See, Entfernen), river width and depth, lake level
## above the clicked ground, and a status line.

signal changed(mode: int, width: float, depth: float, rise: float)

## Key, label, min, max, step, start value.
const SLIDERS: Array = [
	["breite", "Breite", 4.0, 60.0, 1.0, 14.0],
	["tiefe", "Tiefe", 0.5, 6.0, 0.5, 2.0],
	["pegel", "Pegel", 0.5, 20.0, 0.5, 4.0],
]
const HINTS: Array[String] = [
	"Punkte klicken, Enter oder Rechtsklick: fertig, Rücktaste: Punkt zurück",
	"In eine Mulde klicken: füllt sie bis zum Pegel über dem Boden",
	"Fluss oder See anklicken",
]

var _mode: OptionButton
var _vals := {}
var _status: Label


func _ready() -> void:
	add_theme_constant_override("separation", 3)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	add_child(row)
	_mode = OptionButton.new()
	_mode.focus_mode = Control.FOCUS_NONE
	_mode.custom_minimum_size = Vector2(60.0, 16.0)
	_mode.add_theme_font_size_override("font_size", 5)
	_mode.add_theme_color_override("font_color", NeonPalette.UI_TEXT)
	_mode.add_theme_stylebox_override(
		"normal", NeonGlassStyle.glass(Color(NeonPalette.NEON_CYAN, 0.45), 5, 5.0, 2.0, 0.85)
	)
	for n: String in BuildWater.NAMES:
		_mode.add_item(n)
	_mode.item_selected.connect(func(_i: int) -> void: emit_now())
	row.add_child(_mode)
	for s: Array in SLIDERS:
		_vals[s[0]] = float(s[5])
		_slider(row, s)
	_status = NeonGlassStyle.lbl(self, HINTS[0], 5, NeonPalette.UI_TEXT_DIM)


func select_mode(i: int) -> void:
	_mode.select(clampi(i, 0, BuildWater.NAMES.size() - 1))
	emit_now()


func set_status(text: String) -> void:
	_status.text = text


func emit_now() -> void:
	_status.text = HINTS[_mode.selected]
	changed.emit(
		_mode.selected, float(_vals["breite"]), float(_vals["tiefe"]), float(_vals["pegel"])
	)


func _slider(parent: Node, s: Array) -> void:
	var box := HBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(box)
	NeonGlassStyle.lbl(box, str(s[1]), 5, NeonPalette.UI_TEXT_DIM)
	var vl := NeonGlassStyle.lbl(box, "%.1f" % float(s[5]), 5, NeonPalette.UI_TEXT, true, true)
	vl.custom_minimum_size.x = 16.0
	var sl := HSlider.new()
	sl.min_value = float(s[2])
	sl.max_value = float(s[3])
	sl.step = float(s[4])
	sl.value = float(s[5])
	sl.focus_mode = Control.FOCUS_NONE
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.custom_minimum_size = Vector2(40.0, 10.0)
	sl.value_changed.connect(
		func(v: float) -> void:
			_vals[s[0]] = v
			vl.text = "%.1f" % v
			emit_now()
	)
	box.add_child(sl)
