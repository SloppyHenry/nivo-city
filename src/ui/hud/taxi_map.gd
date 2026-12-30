class_name TaxiMap
extends NaviMap
## The map in the taxi: a click asks the server for the price to that point, a second click
## (or Enter) on it pays and starts the ride. N takes the navigation goal. Esc closes it and
## the taxi keeps waiting. Display and requests only; [TaxiService] opens it.

## Closed without a ride.
signal cancelled

## A click this close to the offered goal (m on the map) counts as confirming it.
const SAME_M := 15.0

var _goal := Vector2.INF
var _offer: Dictionary = {}
var _label := ""


func _init(source: Minimap) -> void:
	super(source)
	name = "TaxiMap"


func _set_hints() -> void:
	var w := MapWords.of
	_hints.set_hints(
		[
			[w.call("klick"), w.call("ziel")],
			["Enter", w.call("losfahren")],
			["N", w.call("navi_ziel")],
			["Z", w.call("zu_mir")],
			[w.call("rad"), w.call("zoom")],
			["Esc", w.call("zurueck")]
		],
		[
			["A", w.call("ziel") + " / " + w.call("losfahren")],
			["Y", w.call("navi_ziel")],
			["LT/RT", w.call("zoom")],
			["RB", w.call("zu_mir")],
			["B", w.call("zurueck")]
		]
	)


## Opens the map, without a goal yet.
func open() -> void:
	_goal = Vector2.INF
	_offer = {}
	_note = ""
	visible = true


## The price the server named: {meter, preis, ziel}.
func show_offer(offer: Dictionary) -> void:
	_offer = offer
	_note = ""
	_update_text()


## Price line of [param offer]: "2,3 km · 15 Gelt" (or "2.3 km · 15 CR" in English).
static func offer_text(offer: Dictionary) -> String:
	var km := String.num(float(offer.get("meter", 0)) / 1000.0, 1)
	if not MapWords.english():
		km = km.replace(".", ",")
	return "%s km · %s" % [km, UiFormat.money(int(offer.get("preis", 0)))]


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_ESCAPE:
			visible = false
			cancelled.emit()
		KEY_ENTER, KEY_KP_ENTER:
			_confirm()
		KEY_N:
			if minimap.goal != Vector2.INF:
				_go(minimap.goal, MapWords.of("navi_ziel"))
		_:
			if not _view_key(key.physical_keycode):
				return
	get_viewport().set_input_as_handled()


## Enter pays for the chosen goal; with a gamepad the cross chooses it first.
func _confirm() -> void:
	if PadMode.active():
		_choose(size * 0.5)
	elif _goal != Vector2.INF:
		_go(_goal, _label)


## First click: price; the same point again: pay and go.
func _go(at: Vector2, label: String) -> void:
	var again := _goal != Vector2.INF and at.distance_to(_goal) <= SAME_M * range_m / 600.0
	if again and not _offer.is_empty():
		var to := _goal
		var name_text := _label
		requested.emit(
			func(id: int, player: String) -> Dictionary:
				return MobilMessage.taxi_ride(id, player, to.x, to.y, name_text)
		)
		return
	_goal = at
	_label = label
	_offer = {}
	_note = MapWords.of("preis")
	_update_text()
	requested.emit(
		func(id: int, player: String) -> Dictionary:
			return MobilMessage.taxi_offer(id, player, at.x, at.y)
	)


func _title() -> String:
	return "Taxi"


func _update_text() -> void:
	_board.pick = _goal
	_drawn = []
	if _goal == Vector2.INF:
		var ask := MapWords.of("taxi_wahl") if _note.is_empty() else _note
		_card.show_goal(MapWords.of("taxi_titel"), "", ask, TaxiLook.COLOR)
		return
	if _offer.is_empty():
		_card.show_goal(_label, "", _note, TaxiLook.COLOR)
		return
	var way := MapWords.distance(float(_offer.get("meter", 0)))
	var go := MapWords.of("los_pad" if PadMode.active() else "los")
	var price := UiFormat.money(int(_offer.get("preis", 0)))
	_card.show_goal(_label, price, "%s · %s" % [way, go], TaxiLook.COLOR)
