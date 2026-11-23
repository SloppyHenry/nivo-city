class_name HouseBar
extends HBoxContainer
## Leiste im Dock für „Haus“, „Viertel“, „Grün“ und „Abriss“: Viertel und Modell, Tauschen,
## Neu würfeln, Grün-Modus, Mischung, Dichte, Vielfalt, Radius, Speichern. Meldet jede
## Änderung als [signal config_changed] (Wörterbuch) an den [BuildHouses].

signal config_changed(cfg: Dictionary)
signal reroll_pressed
signal save_pressed

const GREEN_MODES: Array[String] = ["Einzeln (1)", "Pinsel (2)", "Entfernen (3)"]
const PRESETS: Array[String] = ["park", "wald", "wiese"]
const PRESET_LABELS: Array[String] = ["Park", "Wald", "Wiese"]

var _sections := {}
var _quarter: OptionButton
var _model: OptionButton
var _swap: CheckBox
var _dq: OptionButton
var _mode: OptionButton
var _preset: OptionButton
var _spins := {}
var _status: Label
var _quarters: Array[String] = []
var _keys: Array[String] = []


func _ready() -> void:
	_quarters = HouseCatalog.quarters()
	_section("house", _house_row())
	_section("district", _district_row())
	_section("green", _green_row())
	_section("demolish", [_hint("Haus anklicken = entfernen · leerer Block = Block leeren")])
	add_child(VSeparator.new())
	var save := Button.new()
	save.text = "Speichern"
	save.focus_mode = Control.FOCUS_NONE
	save.pressed.connect(save_pressed.emit)
	add_child(save)
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 8)
	add_child(_status)
	show_section("")
	_fill_models()


func show_section(id: String) -> void:
	for k: String in _sections:
		(_sections[k] as Control).visible = k == id
	visible = not id.is_empty()
	if id == "district":
		_emit_quarter(_dq.selected)
	elif not id.is_empty():
		_emit()


func set_status(text: String) -> void:
	_status.text = text


## Grün-Modus von außen wählen (Tasten 1–3).
func select_green_mode(i: int) -> void:
	_mode.select(i)
	_emit()


func _section(id: String, nodes: Array) -> void:
	var box := HBoxContainer.new()
	for n: Control in nodes:
		box.add_child(n)
	add_child(box)
	_sections[id] = box


func _house_row() -> Array:
	_quarter = _options(_quarters, func(_i: int) -> void: _fill_models())
	_model = _options([] as Array[String], func(_i: int) -> void: _emit())
	_swap = CheckBox.new()
	_swap.text = "Tauschen"
	_swap.focus_mode = Control.FOCUS_NONE
	_swap.toggled.connect(func(_on: bool) -> void: _emit())
	return [_quarter, _model, _swap, _hint("R dreht · Alt frei")]


func _district_row() -> Array:
	_dq = _options(_quarters, func(i: int) -> void: _emit_quarter(i))
	var b := Button.new()
	b.text = "Neu würfeln (N)"
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(reroll_pressed.emit)
	return [_dq, b, _hint("Ziehen über Blöcke malt das Viertel")]


func _green_row() -> Array:
	_mode = _options(GREEN_MODES, func(_i: int) -> void: _emit())
	_mode.select(1)
	_preset = _options(PRESET_LABELS, func(i: int) -> void: _on_preset(i))
	return [
		_mode,
		_preset,
		_spin("dichte", "Dichte", 0.1, 4.0, 0.1, 2.0),
		_spin("vielfalt", "Vielfalt", 0, 100, 5, 50),
		_spin("radius", "Radius", 3, 60, 1, 12),
	]


func _spin(id: String, title: String, lo: float, hi: float, step: float, v: float) -> Control:
	var box := HBoxContainer.new()
	var lab := Label.new()
	lab.text = title
	lab.add_theme_font_size_override("font_size", 8)
	box.add_child(lab)
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = v
	s.value_changed.connect(func(_v: float) -> void: _emit())
	box.add_child(s)
	_spins[id] = s
	return box


func _options(items: Array, cb: Callable) -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	for t: String in items:
		o.add_item(BuildingCatalog.area_label(t) if items == _quarters else t)
	o.item_selected.connect(cb)
	return o


func _hint(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 8)
	l.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	return l


func _fill_models() -> void:
	_model.clear()
	_keys = HouseCatalog.keys_of(_quarters[_quarter.selected]) if not _quarters.is_empty() else []
	for k: String in _keys:
		_model.add_item(BuildingCatalog.label_of(k))
	_emit()


func _on_preset(i: int) -> void:
	var p: Dictionary = GreeneryGenerator.PRESETS[PRESETS[i]]
	(_spins["dichte"] as SpinBox).set_value_no_signal(float(p["density"]))
	_emit()


func _emit_quarter(i: int) -> void:
	config_changed.emit({"district_quarter": _quarters[i]})


func _emit() -> void:
	if _model == null:
		return
	var cfg := {
		"quarter": _quarters[_quarter.selected] if not _quarters.is_empty() else "",
		"key":
		_keys[_model.selected] if _model.selected >= 0 and _model.selected < _keys.size() else "",
		"swap": _swap.button_pressed,
		"green_mode": _mode.selected,
		"preset": PRESETS[_preset.selected],
	}
	for k: String in _spins:
		cfg[k] = (_spins[k] as SpinBox).value
	config_changed.emit(cfg)
