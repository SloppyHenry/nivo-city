class_name TaxiMap
extends NaviMap
## The map in the taxi: a click asks the server for the price to that point, a second click
## (or Enter) on it pays and starts the ride. N takes the navigation goal. Esc closes it and
## the taxi keeps waiting. Display and requests only; [TaxiService] opens it.

## Closed without a ride.
signal cancelled

const TAXI_TITLE := "TAXI"
const TAXI_HELP := "Klick: Ziel · nochmal/Enter: losfahren\nN: Navi-Ziel · Rad: Zoom · Esc: zurück"
## A click this close to the offered goal (m on the map) counts as confirming it.
const SAME_M := 15.0

var _goal := Vector2.INF
var _offer: Dictionary = {}
var _label := ""


func _init(source: Minimap) -> void:
	super(source)
	name = "TaxiMap"


## Opens the map, without a goal yet.
func open() -> void:
	_goal = Vector2.INF
	_offer = {}
	_note = ""
	_followed = true
	visible = true
	_update_text()


## The price the server named: {meter, preis, ziel}.
func show_offer(offer: Dictionary) -> void:
	_offer = offer
	_note = ""
	_update_text()
	_canvas.queue_redraw()


## Price line of [param offer]: "2,3 km · 15 Gelt" (or "15 CR" in English).
static func offer_text(offer: Dictionary) -> String:
	var km := float(offer.get("meter", 0)) / 1000.0
	return (
		"%s km · %s"
		% [String.num(km, 1).replace(".", ","), UiFormat.money(int(offer.get("preis", 0)))]
	)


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
			if _goal != Vector2.INF:
				_go(_goal, _label)
		KEY_N:
			if minimap.goal != Vector2.INF:
				_go(minimap.goal, "Navi-Ziel")
		KEY_Z:
			_followed = true
		_:
			return
	get_viewport().set_input_as_handled()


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
	_note = "Preis wird angefragt …"
	_update_text()
	_canvas.queue_redraw()
	requested.emit(
		func(id: int, player: String) -> Dictionary:
			return MobilMessage.taxi_offer(id, player, at.x, at.y)
	)


func _paint() -> void:
	super()
	if _goal == Vector2.INF:
		return
	var px := size * 0.5 + Minimap.to_map(_goal, view, NORTH, _scale())
	_canvas.draw_circle(px, 5.0, TaxiLook.COLOR)
	_canvas.draw_arc(px, 8.0, 0.0, TAU, 20, NeonPalette.SIGN_PANEL, 2.0)


func _update_text() -> void:
	var lines: Array[String] = [TAXI_TITLE]
	if not _offer.is_empty():
		lines.append("Fahrt: %s · nochmal klicken: los" % offer_text(_offer))
	lines.append(TAXI_HELP)
	if not _note.is_empty():
		lines.append(_note)
	_text.clear()
	for l: String in lines:
		_text.append_array(l.split("\n"))
	_drawn = []
