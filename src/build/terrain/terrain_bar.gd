class_name TerrainBar
extends HFlowContainer
## Dock bar for "Terrain": brush type, radius, strength, ground type, generator (seed, hills,
## mountains, valleys, generate with progress), warning about steep streets, and save.

signal brush_changed(mode: int, radius: float, strength: float, soil: int)
signal generate_pressed(params: Dictionary)
signal save_pressed

const MODES: Array[String] = TerrainBrush.NAMES

var _mode: OptionButton
var _soil: OptionButton
var _spins := {}
var _progress: ProgressBar
var _warn: Label
var _status: Label


func _ready() -> void:
	_mode = OptionButton.new()
	for m: String in MODES:
		_mode.add_item(m)
	_mode.set_item_tooltip(
		TerrainBrush.Mode.ANGLEICHEN,
		"Startpunkt anklicken und ziehen: die Höhe des Startpunkts wird übernommen"
	)
	_mode.item_selected.connect(func(_i: int) -> void: _emit())
	add_child(_mode)
	_soil = OptionButton.new()
	for n: String in HeightField.SOIL_NAMES:
		_soil.add_item(n)
	_soil.item_selected.connect(func(_i: int) -> void: _emit())
	add_child(_soil)
	_spin("radius", "Radius", 40.0, 4.0, 200.0, 4.0)
	_spin("staerke", "Stärke", 1.0, 0.1, 4.0, 0.1)
	add_child(VSeparator.new())
	_spin("seed", "Seed", 1.0, 1.0, 99999.0, 1.0)
	_spin("huegel", "Hügel", 0.5, 0.0, 1.5, 0.1)
	_spin("berge", "Berge", 0.3, 0.0, 1.5, 0.1)
	_spin("taeler", "Täler", 0.4, 0.0, 1.5, 0.1)
	var gen := Button.new()
	gen.text = "Erzeugen"
	gen.focus_mode = Control.FOCUS_NONE
	gen.pressed.connect(func() -> void: generate_pressed.emit(params()))
	add_child(gen)
	_progress = ProgressBar.new()
	_progress.custom_minimum_size = Vector2(60, 10)
	_progress.show_percentage = false
	_progress.visible = false
	add_child(_progress)
	_warn = _label()
	_status = _label()
	var save := Button.new()
	save.text = "Speichern"
	save.focus_mode = Control.FOCUS_NONE
	save.pressed.connect(save_pressed.emit)
	add_child(save)
	visible = false


func params() -> Dictionary:
	return {
		"seed": int(_value("seed")),
		"huegel": _value("huegel"),
		"berge": _value("berge"),
		"taeler": _value("taeler"),
	}


func select_mode(i: int) -> void:
	_mode.select(clampi(i, 0, MODES.size() - 1))
	_emit()


func set_progress(v: float) -> void:
	_progress.visible = v >= 0.0 and v < 1.0
	_progress.value = v * 100.0


func set_warning(lines: Array[String]) -> void:
	_warn.text = "" if lines.is_empty() else "⚠ %d zu steil" % lines.size()
	_warn.tooltip_text = "\n".join(lines.slice(0, 12))
	_warn.mouse_filter = Control.MOUSE_FILTER_PASS


func set_status(text: String) -> void:
	_status.text = text


func emit_now() -> void:
	_emit()


func _emit() -> void:
	brush_changed.emit(_mode.selected, _value("radius"), _value("staerke"), _soil.selected)


func _value(key: String) -> float:
	return (_spins[key] as SpinBox).value


func _spin(key: String, text: String, v: float, lo: float, hi: float, step: float) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 8)
	add_child(l)
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = v
	s.value_changed.connect(func(_v: float) -> void: _emit())
	add_child(s)
	_spins[key] = s


func _label() -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 8)
	add_child(l)
	return l
