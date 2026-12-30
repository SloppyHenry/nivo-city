class_name NaviMap
extends CityMapWindow
## Key M: the big map of the city in the game, north up, over the whole screen. It opens on the
## whole city; a click sets the goal, on a place with its name. A drives to the parked car, B
## tows it to a kerb spot near home ([OwnCarDesk]), H home ([HomeMarker]), L to the nearest
## charging station, Delete clears the route, Z centres on you. Wheel or +/− zoom, dragging or
## the arrow keys move; a gamepad moves with the left stick, zooms with the triggers and sets
## the goal at the cross (L3). The server computes the route ([MobilDesk]); display and requests
## only. [CityMapBoard] draws.

## A request for the server: (request id, player id) -> message.
signal requested(build: Callable)

const KEY := KEY_M
var stations: Array = []
var _note := ""


func _init(source: Minimap) -> void:
	super(source)
	name = "NaviMap"


func _set_hints() -> void:
	var w := MapWords.of
	_hints.set_hints(
		[
			[w.call("klick"), w.call("ziel")],
			["A", w.call("auto")],
			["B", w.call("herholen")],
			["H", w.call("zuhause")],
			["L", w.call("laden_taste")],
			[w.call("entf"), w.call("weg")],
			["Z", w.call("zu_mir")],
			[w.call("rad"), w.call("zoom")],
			["M", w.call("zu")]
		],
		[
			["L3", w.call("ziel")],
			["LT/RT", w.call("zoom")],
			["A", w.call("auto")],
			["LB", w.call("herholen")],
			["Y", w.call("laden_taste")],
			["X", w.call("weg")],
			["RB", w.call("zu_mir")],
			["↑/↓/→", w.call("filter")],
			["B", w.call("zu")]
		]
	)


## Takes the parked car from [param state] and redraws the route.
func show_state(state: ClientState) -> void:
	var car := state.car()
	var parked := bool(car.get("abgestellt", false))
	_board.car = Vector2(float(car["x"]), float(car["z"])) if parked else Vector2.INF
	_note = ""
	_update_text()


## A refusal of the server ("Dorthin führt keine Straße").
func show_refusal(_code: String, text: String) -> void:
	_note = text
	_update_text()


func _unhandled_key_input(event: InputEvent) -> void:
	if HudCard.pressed(event, KEY) or visible and HudCard.pressed(event, KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		visible = not visible and HudCard.pressed(event, KEY)
		return
	if not visible:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if _own_key(key.physical_keycode) or _view_key(key.physical_keycode):
		get_viewport().set_input_as_handled()


## Goals by key; false for any other key.
func _own_key(code: Key) -> bool:
	match code:
		KEY_A:
			if _board.car != Vector2.INF:
				_go(_board.car, MapWords.of("mein_auto"))
		KEY_B:
			requested.emit(
				func(id: int, player: String) -> Dictionary:
					return MobilMessage.simple(MobilMessage.AUTO_HOLEN, id, player)
			)
		KEY_H:
			if minimap.home != Vector2.INF:
				_go(minimap.home, HomeMarker.LABEL)
		KEY_L:
			var s := nearest_station(stations, minimap.center)
			if not s.is_empty():
				_go(Vector2(float(s["x"]), float(s["z"])), str(s.get("name", "Ladesäule")))
		KEY_DELETE, KEY_BACKSPACE:
			requested.emit(
				func(id: int, player: String) -> Dictionary:
					return MobilMessage.clear_goal(id, player)
			)
		KEY_ENTER, KEY_KP_ENTER:
			_choose(size * 0.5)
		_:
			return false
	return true


## The station of [param list] ({x, z, name}) nearest to [param at]; {} without one.
static func nearest_station(list: Array, at: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var dist := INF
	for s: Variant in list:
		if s is Dictionary and s.has("x") and s.has("z"):
			var d := at.distance_to(Vector2(float(s["x"]), float(s["z"])))
			if d < dist:
				dist = d
				best = s
	return best


func _go(at: Vector2, label: String) -> void:
	requested.emit(
		func(id: int, player: String) -> Dictionary:
			return MobilMessage.goal(id, player, at.x, at.y, label)
	)


## The card: the goal of the route with way and time, or how to set one.
func _update_text() -> void:
	_drawn = []
	var navi := minimap.navi()
	if not navi.has("punkte"):
		var how := MapWords.of("kreuz_ziel" if PadMode.active() else "klick_ziel")
		_card.show_goal(
			MapWords.of("kein_ziel"), "", how if _note.is_empty() else _note, MapPalette.ROUTE
		)
		return
	var target: Dictionary = navi.get("ziel", {})
	var sub := ""
	if navi.has("sekunden"):
		sub = "%d min" % maxi(1, ceili(float(navi["sekunden"]) / 60.0))
	if not _note.is_empty():
		sub = _note
	var way := MapWords.distance(float(navi.get("meter", 0)))
	_card.show_goal(str(target.get("name", MapWords.of("ziel"))), way, sub, MapPalette.ROUTE)
