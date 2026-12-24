class_name WorkshopUi
extends Control
## The car workshop screen: first the car (own ones and those for sale, [WorkshopCars]), then a
## main group in the top carousel, then its
## sub-categories in the same carousel; the choices of a sub-category are listed on the left.
## Every choice shows at once on the car ([WorkshopStage]), the camera moves to the part.
## Buying sends the whole plan to the server ([signal buy_requested]).

signal buy_requested(plan: Dictionary)
signal closed

enum Phase { AUTO, GRUPPE, UNTER }

## Longest plate text (`tuning.rs`: KENNZEICHEN_MAX).
const PLATE_MAX := 8

var stage := WorkshopStage.new()
var mixer := WorkshopMixer.new()
var cash: int = 0
var _typ: StringName = VehicleModels.PLAYER_TYPE
var _cars := WorkshopCars.new()
## Car for sale that Enter was pressed on once; the second Enter buys it.
var _asked: StringName = &""
var _color := Color.WHITE
var _owned: Dictionary = {}
var _plan: Dictionary = {}
var _phase := Phase.AUTO
var _car := 0
var _group := 0
var _sub := 0
var _view: Dictionary = {}
## Colour field that is being mixed freely, also while its colour is one of the swatches.
var _free := ""


## Opens with the stored build [param owned] of the driven car (factory paint [param color])
## and the other cars in [param garage].
func open(owned: Dictionary, garage: Dictionary, color: Color, money: int) -> void:
	_color = color
	cash = money
	_phase = Phase.AUTO
	_group = 0
	_cars.setup(TuningRules.sanitize(owned), garage)
	_show_car(0)
	stage.focus(WorkshopCatalog.View.SCHRAEG)
	_render()


## The server accepted a build or another car: it is now the driven one.
func bought(owned: Dictionary, garage: Dictionary, money: int) -> void:
	cash = money
	_cars.setup(TuningRules.sanitize(owned), garage)
	if _typ != _cars.types[0]:
		_phase = Phase.AUTO
	_car = 0
	_typ = _cars.types[0]
	_owned = _cars.plan(_typ)
	_plan = _owned.duplicate(true)
	stage.show_plan(_plan)
	_render()


## Puts car [param i] of the list on the turntable, as the player owns it or factory-built.
func _show_car(i: int) -> void:
	_car = i
	_asked = &""
	_typ = _cars.types[i]
	_owned = _cars.plan(_typ)
	_plan = _owned.duplicate(true)
	stage.show_car(_color, _plan)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.build()
	add_child(stage)
	var picture := TextureRect.new()
	picture.texture = stage.get_texture()
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(picture)
	_view = WorkshopView.build(self)
	mixer.mixed.connect(_mix)
	_render()


func _fields() -> Array[String]:
	return WorkshopCatalog.subs_of(_group, _typ)


func _field() -> String:
	return _fields()[_sub]


## Carousel step [param d] (−1 / +1) on the current level.
func step_carousel(d: int) -> void:
	match _phase:
		Phase.AUTO:
			_show_car(wrapi(_car + d, 0, _cars.types.size()))
		Phase.GRUPPE:
			_group = wrapi(_group + d, 0, WorkshopCatalog.GROUPS.size())
		Phase.UNTER:
			_sub = wrapi(_sub + d, 0, _fields().size())
			stage.focus(WorkshopCatalog.SUBS[_field()][2])
	_render()


## Choice step [param d] in the left list (live on the car).
func step_choice(d: int) -> void:
	if _phase != Phase.UNTER or WorkshopCatalog.SUBS[_field()][3] == "text":
		return
	var list := WorkshopCatalog.choices(_field(), _typ)
	pick(wrapi(_chosen(list) + d, 0, list.size()))


## Takes choice [param i] of the open sub-category.
func pick(i: int) -> void:
	var list := WorkshopCatalog.choices(_field(), _typ)
	var value: Variant = list[i]["wert"]
	_free = _field() if list[i].has("frei") else ""
	if not _free.is_empty():
		var now := str(_plan.get(_field(), ""))
		value = now if not now.is_empty() else WorkshopMixer.START
	if _field() == "hoehe" and int(value) < 2 and int(_plan.get("fahrwerk", 0)) < 2:
		value = 2
	_plan[_field()] = value
	stage.show_plan(_plan)
	_render()


## The bars show another colour.
func _mix(color: String) -> void:
	_free = _field()
	_plan[_field()] = color
	stage.show_plan(_plan)
	_render()


func set_plate(text: String) -> void:
	_plan["kennzeichen"] = text.to_upper().left(PLATE_MAX)
	stage.show_plan(_plan)
	WorkshopView.side(self, _view)


func enter() -> void:
	if _phase == Phase.AUTO and not _cars.is_active(_typ):
		_take_car()
		return
	if _phase == Phase.AUTO:
		_phase = Phase.GRUPPE
	elif _phase == Phase.GRUPPE:
		_phase = Phase.UNTER
		_sub = 0
		stage.focus(WorkshopCatalog.SUBS[_field()][2])
	_render()


## An owned car comes out of the garage at once; one for sale needs a second Enter.
func _take_car() -> void:
	var price := _cars.price(_typ)
	if price > cash:
		toast("Dafür reicht dein Bargeld nicht (%s)" % UiFormat.money(price))
	elif price > 0 and _asked != _typ:
		_asked = _typ
		toast("Nochmal Enter: kaufen für %s" % UiFormat.money(price))
	else:
		buy()


func back() -> void:
	if _phase == Phase.UNTER:
		_phase = Phase.GRUPPE
		stage.focus(WorkshopCatalog.View.SCHRAEG)
	elif _phase == Phase.GRUPPE:
		_plan = _owned.duplicate(true)
		stage.show_plan(_plan)
		_phase = Phase.AUTO
	else:
		closed.emit()
		return
	_render()


## Shows [param text] in the hint line for a moment.
func toast(text: String) -> void:
	if _view.is_empty():
		return
	var hint := _view["hinweis"] as Label
	hint.text = text
	hint.add_theme_color_override("font_color", NeonMenuStyle.heading_color)
	get_tree().create_timer(2.0).timeout.connect(_render)


func buy() -> void:
	if _plan != _owned or not _cars.is_active(_typ):
		buy_requested.emit(_plan.duplicate(true))


func _chosen(list: Array[Dictionary]) -> int:
	var free := list.size() - 1 if not list.is_empty() and list[-1].has("frei") else -1
	if free >= 0 and _free == _field():
		return free
	for i: int in list.size():
		if list[i]["wert"] == _plan.get(_field(), list[0]["wert"]):
			return i
	return free if free >= 0 and not str(_plan.get(_field(), "")).is_empty() else 0


## Open changes: [[title, price]].
func changes() -> Array:
	var out: Array = []
	if not _cars.is_owned(_typ):
		out.append([WorkshopCars.name_of(_typ), _cars.price(_typ)])
	for field: String in WorkshopCatalog.SUBS:
		if _plan.get(field) != _owned.get(field):
			var only := WorkshopCatalog.with(_owned, field, _plan.get(field))
			out.append([WorkshopCatalog.SUBS[field][0], TuningRules.cost(_owned, only)])
	return out


func _render() -> void:
	if _view.is_empty():
		return
	var slots: Array[Dictionary] = []
	var at := 0
	match _phase:
		Phase.AUTO:
			for typ: StringName in _cars.types:
				slots.append({"text": WorkshopCars.name_of(typ), "changed": _cars.is_owned(typ)})
			at = _car
		Phase.GRUPPE:
			for g: Array in WorkshopCatalog.GROUPS:
				slots.append({"icon": g[1], "text": g[0], "changed": _group_changed(g[2])})
			at = _group
		Phase.UNTER:
			for f: String in _fields():
				var s: Array = WorkshopCatalog.SUBS[f]
				slots.append({"icon": s[1], "text": s[0], "changed": _plan.get(f) != _owned.get(f)})
			at = _sub
	WorkshopView.show(self, _view, slots, at)
	if _phase == Phase.AUTO and not _cars.types.is_empty():
		(_view["hinweis"] as Label).text = _cars.note(_typ)


func _group_changed(fields: Array) -> bool:
	return fields.any(func(f: String) -> bool: return _plan.get(f) != _owned.get(f))


## Data the view needs for the left list, the stats and the titles.
func view_state() -> Dictionary:
	var out := {"phase": _phase, "plan": _plan, "owned": _owned, "cash": cash, "typ": _typ}
	out["titel"] = ["Fahrzeug wählen", "Werkstatt", ""][_phase]
	if _phase == Phase.UNTER:
		out["feld"] = _field()
		out["titel"] = WorkshopCatalog.GROUPS[_group][0]
		var list := WorkshopCatalog.choices(_field(), _typ)
		out["wahl"] = list
		out["gewaehlt"] = _chosen(list)
		out["frei"] = not list.is_empty() and list[out["gewaehlt"]].has("frei")
		out["wert"] = _plan.get(_field(), "")
	match _phase:
		Phase.AUTO:
			out["name"] = WorkshopCars.name_of(_typ)
		Phase.GRUPPE:
			out["name"] = WorkshopCatalog.GROUPS[_group][0]
		Phase.UNTER:
			out["name"] = WorkshopCatalog.SUBS[_field()][0]
	return out


func _input(event: InputEvent) -> void:
	if not visible or WorkshopView.typing(_view):
		return
	var handled := true
	if mixer.handle(event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_left"):
		step_carousel(-1)
	elif event.is_action_pressed("ui_right"):
		step_carousel(1)
	elif event.is_action_pressed("ui_up"):
		step_choice(-1)
	elif event.is_action_pressed("ui_down"):
		step_choice(1)
	elif event.is_action_pressed("ui_accept"):
		if _phase == Phase.UNTER:
			buy()
		else:
			enter()
	elif event.is_action_pressed("ui_cancel"):
		back()
	else:
		handled = event is InputEventKey or event is InputEventJoypadButton
	if handled:
		get_viewport().set_input_as_handled()
