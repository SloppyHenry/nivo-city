class_name HouseBar
extends HFlowContainer
## Context bar part for "House", "District" and "Greenery": swap, reroll, greenery mode,
## mix, density, variety, radius. The model itself is chosen on the cards of the context
## bar; saving sits in the "Karte" menu. "Demolish" needs no bar. Reports every change
## as [signal config_changed] (dictionary) to [BuildHouses].

signal config_changed(cfg: Dictionary)
signal reroll_pressed
signal save_pressed
## Model chosen in the "House" list changed (for the preview image).
signal model_changed(key: String)

const GREEN_MODES: Array[String] = ["Einzeln", "Pinsel", "Entfernen", "Linie", "Bewuchs", "Fläche"]
const PRESETS: Array[String] = ["park", "wald", "wiese"]
const PRESET_LABELS: Array[String] = ["Park", "Wald", "Wiese"]

var _sections := {}


## Modes of the green tool in the bar (growth modes only when [constant GreenTool.GROWTH_READY]).
static func green_modes() -> Array[String]:
	return GREEN_MODES if GreenTool.GROWTH_READY else GREEN_MODES.slice(0, 4)


var _city: OptionButton
var _quarter: OptionButton
var _model: OptionButton
var _swap: CheckBox
var _dq: OptionButton
var _mode: OptionButton
var _preset: OptionButton
var _object: OptionButton
## Model per entry of [member _object]; "" = mix.
var _objects: Array[String] = [""]
var _spins := {}
var _status: Label
var _quarters: Array[String] = []
## Thumbnail window on the right; the build mode adds it to the dock.
var browser := HouseBrowser.new()
var _keys: Array[String] = []
## Tabs of the chosen city in [member _quarter] (home city: [member _quarters]).
var _tabs: Array[String] = []


func _ready() -> void:
	_quarters = HouseCatalog.quarters()
	_tabs = _quarters
	_section("house", _house_row())
	_section("district", _district_row())
	_section("green", _green_row())
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 8)
	_status.visible = false  # an empty label would take a line of its own when the bar wraps
	add_child(_status)
	show_section("")
	browser.city_selected.connect(
		func(i: int) -> void:
			_city.select(i)
			_fill_tabs()
	)
	browser.tab_selected.connect(
		func(i: int) -> void:
			_quarter.select(i)
			_fill_models()
	)
	browser.model_selected.connect(
		func(i: int) -> void:
			_model.select(i)
			_emit()
	)
	_fill_tabs()


func show_section(id: String) -> void:
	for k: String in _sections:
		(_sections[k] as Control).visible = k == id
	visible = _sections.has(id)
	browser.visible = false
	if id == "district":
		_emit_quarter(_dq.selected)
	elif not id.is_empty():
		_emit()


func set_status(text: String) -> void:
	_status.text = text
	_status.visible = not text.is_empty()


## Selects model [param key] ("group/model") from outside, e.g. picked in the world.
## True if the catalog knows it.
func select_key(key: String) -> bool:
	_city.select(0)
	_fill_tabs()
	for qi: int in _tabs.size():
		var keys := HouseCatalog.keys_in(_city_name(), _tabs[qi])
		var mi := keys.find(key)
		if mi >= 0:
			_quarter.select(qi)
			browser.mark_tab(qi)
			_fill_models()
			_model.select(mi)
			browser.mark(mi)
			_emit()
			return true
	return false


## Selects the greenery mode from outside (keys 1–3).
func select_green_mode(i: int) -> void:
	_mode.select(i)
	_emit()


func _section(id: String, nodes: Array) -> void:
	var box := HFlowContainer.new()
	for n: Control in nodes:
		box.add_child(n)
	add_child(box)
	_sections[id] = box


func _house_row() -> Array:
	_city = _options(HouseCatalog.cities(), func(_i: int) -> void: _fill_tabs())
	_city.tooltip_text = "Stadt"
	_quarter = _options(_quarters, func(_i: int) -> void: _fill_models())
	_model = _options([] as Array[String], func(_i: int) -> void: _emit())
	_model.add_theme_constant_override("icon_max_width", 12)
	_model.get_popup().add_theme_constant_override("icon_max_width", 28)
	_swap = CheckBox.new()
	_swap.text = "Tauschen"
	_swap.focus_mode = Control.FOCUS_NONE
	_swap.toggled.connect(func(_on: bool) -> void: _emit())
	# The choice lives in the window on the right ([HouseBrowser]); the lists stay
	# hidden as the selection state.
	for o: OptionButton in [_city, _quarter, _model]:
		o.visible = false
	return [_city, _quarter, _model, _swap]


func _district_row() -> Array:
	_dq = _options(_quarters, func(i: int) -> void: _emit_quarter(i))
	var b := Button.new()
	b.text = "Neu würfeln (N)"
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(reroll_pressed.emit)
	return [_dq, b, _hint("Ziehen über Blöcke malt das Viertel")]


func _green_row() -> Array:
	_mode = _options(green_modes(), func(_i: int) -> void: _emit())
	_mode.select(1)
	_mode.tooltip_text = "Einzeln, Pinsel, Entfernen, Linie, Bewuchs, Fläche (Umschalt+1–6)"
	_preset = _options(PRESET_LABELS, func(i: int) -> void: _on_preset(i))
	_object = _options(_object_labels(), func(i: int) -> void: _on_object(i))
	_object.name = "Objekt"
	_object.tooltip_text = "Einzelnes Modell statt der Mischung: Pflanzen, Möbel, Deko"
	_object.fit_to_longest_item = false
	_object.custom_minimum_size.x = 96.0
	return [
		_mode,
		_preset,
		_object,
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
	var tab := (
		_tabs[_quarter.selected]
		if _quarter.selected >= 0 and _quarter.selected < _tabs.size()
		else ""
	)
	_keys = HouseCatalog.keys_in(_city_name(), tab) if not tab.is_empty() else []
	for k: String in _keys:
		var tex := BuildHelp.thumb_of(k)
		if tex != null:
			_model.add_icon_item(tex, BuildingCatalog.label_of(k))
		else:
			_model.add_item(BuildingCatalog.label_of(k))
	if not _keys.is_empty():
		_model.select(0)
	browser.set_models(_keys, _model.selected)
	_emit()


## City changed: refills tabs (home city: districts) and models.
func _fill_tabs() -> void:
	var home := _city_name() == CityCatalog.HOME
	_tabs = _quarters if home else HouseCatalog.tabs_in(_city_name())
	_quarter.clear()
	var labels: Array = []
	for t: String in _tabs:
		var label := BuildingCatalog.area_label(t) if home else t
		_quarter.add_item(label)
		labels.append(label)
	if not _tabs.is_empty():
		_quarter.select(0)
	var cities: Array = []
	for i: int in _city.item_count:
		cities.append(_city.get_item_text(i))
	browser.set_cities(cities, _city.selected)
	browser.set_tabs(labels, _quarter.selected)
	_fill_models()


func _city_name() -> String:
	return _city.get_item_text(_city.selected) if _city.selected >= 0 else CityCatalog.HOME


func _object_labels() -> Array:
	var out: Array = ["Mischung"]
	var tabs := GreeneryCatalog.tabs()
	for tab: String in tabs:
		for key: String in tabs[tab]:
			_objects.append(key)
			out.append("%s: %s" % [tab, GreeneryCatalog.label_of(key)])
	return out


## A chosen model is placed individually; furniture and decoration only exist this way.
func _on_object(i: int) -> void:
	if i > 0:
		_mode.select(GreenTool.Mode.SINGLE)
	_emit()


func _on_preset(i: int) -> void:
	_object.select(0)
	var p: Dictionary = GreeneryGenerator.PRESETS[PRESETS[i]]
	(_spins["dichte"] as SpinBox).set_value_no_signal(float(p["density"]))
	_emit()


func _emit_quarter(i: int) -> void:
	config_changed.emit({"district_quarter": _quarters[i]})


func _emit() -> void:
	if _model == null:
		return
	var cfg := {
		"quarter": _home_quarter(),
		"key":
		_keys[_model.selected] if _model.selected >= 0 and _model.selected < _keys.size() else "",
		"swap": _swap.button_pressed,
		"green_mode": _mode.selected,
		"preset": PRESETS[_preset.selected],
		"object": _objects[maxi(_object.selected, 0)],
	}
	for k: String in _spins:
		cfg[k] = (_spins[k] as SpinBox).value
	config_changed.emit(cfg)
	model_changed.emit(str(cfg["key"]))


## Districts for the build mode; only the home city has districts.
func _home_quarter() -> String:
	if _city_name() != CityCatalog.HOME or _quarters.is_empty():
		return ""
	return _quarters[_quarter.selected]
