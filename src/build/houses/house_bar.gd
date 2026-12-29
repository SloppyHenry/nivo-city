class_name HouseBar
extends HFlowContainer
## Context bar part for "House", "District" and "Greenery", built like every tool bar: modes,
## values, actions. Model, plant, mix and district are chosen on the picture cards of the
## context bar ([BuildDockItems]); saving sits in the "Karte" menu. Reports every change as
## [signal config_changed] (dictionary) to [BuildHouses].

signal config_changed(cfg: Dictionary)
## Action button: `turn`, `reroll` or `all` ([ToolKeys]).
signal action_pressed(name: StringName)
signal save_pressed
## "Laden einrichten": the set-up of the shops placed next.
signal shop_pressed
## Model chosen in the "House" list changed (for the preview image).
signal model_changed(key: String)

const HOUSE_MODES: Array[String] = ["Setzen", "Tauschen"]
const HOUSE_TIPS: Array[String] = ["Neues Haus an die Straße", "Vorhandenes Haus ersetzen"]
const GREEN_MODES: Array[String] = ["Einzeln", "Pinsel", "Linie", "Bewuchs", "Fläche"]
const GREEN_TIPS: Array[String] = [
	"Ein Stück je Klick",
	"Ziehen malt die gewählte Mischung oder Pflanze",
	"Zwei Klicks: eine Reihe",
	"Ziehen: Wald, Wiese, Büsche nach Gelände",
	"Zwei Klicks: Rechteck nach Gelände füllen",
]

var _sections := {}


## Modes of the green tool in the bar (growth modes only when [constant GreenTool.GROWTH_READY]).
static func green_modes() -> Array[String]:
	return GREEN_MODES if GreenTool.GROWTH_READY else GREEN_MODES.slice(0, 3)


var _city: OptionButton
var _quarter: OptionButton
var _model: OptionButton
var _house_modes := HouseModeRow.new(HOUSE_MODES, HOUSE_TIPS)
var _green_modes := ToolModes.new(green_modes(), GREEN_TIPS)
## Chosen mix of the green tool and the single model instead of it ("" = the mix).
var _preset := "park"
var _object := ""
var _values := {}
var _shop := ToolModes.action(
	&"gear", "Laden einrichten", "Geschäft und Schilder vor dem Setzen", shop_pressed.emit
)
var _turn_plant: Button
var _whole_map: Button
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
	if not id.is_empty():
		_emit()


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


## Shift+digit: mode [param i] of [param tool]; false if it has no such mode.
func pick_mode(tool: StringName, i: int) -> bool:
	var row: ToolModes = {&"house": _house_modes, &"green": _green_modes}.get(tool)
	if row == null or i >= row.count():
		return false
	row.pick(i)
	return true


func mode_of(tool: StringName) -> int:
	return _green_modes.mode if tool == &"green" else _house_modes.mode


## Takes card [param key] of the green tool: a mix ([constant BuildDockItems.MIX] + preset) or
## one model. Furniture and deko are placed one by one, so the brush gives way.
func select_green(key: String) -> void:
	if key.begins_with(BuildDockItems.MIX):
		_object = ""
		_preset = key.trim_prefix(BuildDockItems.MIX)
		var p: Dictionary = GreeneryGenerator.PRESETS[_preset]
		(_values["dichte"] as ToolStepper).set_value(float(p["density"]))
	else:
		_object = key
		if not BuildingBatch.is_plant(key) and _green_modes.mode != GreenTool.Mode.LINE:
			_green_modes.select(GreenTool.Mode.SINGLE)
			_show_green()
	_emit()


## Card of the green tool that counts as chosen.
func green_key() -> String:
	if _green_modes.mode >= GreenTool.Mode.GROWTH:
		return BuildDockItems.MIX + _preset
	return BuildDockItems.MIX + _preset if _object.is_empty() else _object


## Keys +/−: brush radius, or the density where there is no brush.
func nudge_size(direction: int) -> bool:
	for id: String in ["radius", "dichte"]:
		var s := _values[id] as ToolStepper
		if s.visible:
			s.nudge(direction)
			return true
	return false


func _section(id: String, nodes: Array) -> void:
	var box := HFlowContainer.new()
	box.add_theme_constant_override("h_separation", 6)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	_house_modes.picked.connect(func(_i: int) -> void: _emit())
	var turn := ToolModes.action(
		&"rotate", "Drehen", "Um 45° drehen (R, Umschalt+R: 15°)", action_pressed.emit.bind(&"turn")
	)
	# The choice lives in the window on the right ([HouseBrowser]); the lists stay
	# hidden as the selection state.
	for o: OptionButton in [_city, _quarter, _model]:
		o.visible = false
	_shop.visible = false
	for b: Button in [turn, _shop]:
		ShopUi.flatten(b, false)
	var gap := Control.new()  # the shop button stands at the right end
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return [_city, _quarter, _model, _house_modes, turn, gap, _shop]


## Whether the chosen model is a shop that can be set up before it is placed.
func offer_shop(on: bool) -> void:
	_shop.visible = on


func _district_row() -> Array:
	var tip := "Block unter dem Zeiger neu bebauen (N)"
	return [ToolModes.action(&"sparkle", "Neu würfeln", tip, action_pressed.emit.bind(&"reroll"))]


func _green_row() -> Array:
	_green_modes.select(GreenTool.Mode.BRUSH)
	_green_modes.picked.connect(
		func(i: int) -> void:
			if i == GreenTool.Mode.SINGLE and _object.is_empty():
				_object = str((GreeneryGenerator.PRESETS[_preset]["mix"] as Dictionary).keys()[0])
			_show_green()
			_emit()
	)
	_values = {
		"radius": ToolStepper.new("Radius", 3.0, 60.0, 1.0, 12.0, " m"),
		"dichte": ToolStepper.new("Dichte", 0.1, 4.0, 0.1, 2.0),
		"vielfalt": ToolStepper.new("Vielfalt", 0.0, 100.0, 5.0, 50.0, " %"),
	}
	for s: ToolStepper in _values.values():
		s.changed.connect(func(_v: float) -> void: _emit())
	_turn_plant = ToolModes.action(
		&"rotate", "Drehen", "Um 45° drehen (R, Umschalt+R: 15°)", action_pressed.emit.bind(&"turn")
	)
	_whole_map = ToolModes.action(
		&"map", "Ganze Karte", "Ganze Karte bewachsen (F)", action_pressed.emit.bind(&"all")
	)
	_show_green()
	return [_green_modes] + _values.values() + [_turn_plant, _whole_map]


## Only the values and actions the green mode uses.
func _show_green() -> void:
	var m := _green_modes.mode
	var brush := m == GreenTool.Mode.BRUSH or m == GreenTool.Mode.GROWTH
	(_values["radius"] as Control).visible = brush
	(_values["dichte"] as Control).visible = m != GreenTool.Mode.SINGLE
	(_values["vielfalt"] as Control).visible = m == GreenTool.Mode.BRUSH or m == GreenTool.Mode.LINE
	_turn_plant.visible = m == GreenTool.Mode.SINGLE
	_whole_map.visible = m == GreenTool.Mode.AREA


func _options(items: Array, cb: Callable) -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	for t: String in items:
		o.add_item(BuildingCatalog.area_label(t) if items == _quarters else t)
	o.item_selected.connect(cb)
	return o


func _fill_models() -> void:
	_model.clear()
	var i := _quarter.selected
	_keys = HouseCatalog.keys_in(_city_name(), _tabs[i]) if i >= 0 and i < _tabs.size() else []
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


func _emit() -> void:
	if _model == null:
		return
	var cfg := {
		"key":
		_keys[_model.selected] if _model.selected >= 0 and _model.selected < _keys.size() else "",
		"swap": _house_modes.mode == 1,
		"green_mode": _green_modes.mode,
		"preset": _preset,
		"object": _object,
	}
	for k: String in _values:
		cfg[k] = (_values[k] as ToolStepper).value
	config_changed.emit(cfg)
	model_changed.emit(str(cfg["key"]))
