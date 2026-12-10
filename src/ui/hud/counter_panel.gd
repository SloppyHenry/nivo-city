class_name CounterPanel
extends HudCard
## The counter mini-game `theke` at the fries stand (docs/concepts/INVENTORY_JOBS.md). K starts a
## round during the shift; 1–4 adds an item, Enter serves the order, Backspace starts it over.
## The server draws the orders and counts the hits; this card only shows and collects.

## A request for the server: (request id, player id) -> message.
signal requested(build: Callable)

const KEY := KEY_K
const GAME := "theke"
const MENU := ["Pommes", "Currywurst", "Cola", "Mayo"]
const SECONDS := 60
const TITLE := "THEKE  [K]"

var _round: Dictionary = {}
var _served: Array = []
var _current: Array = []
var _seed := -1.0


func _init() -> void:
	super("CounterPanel", 330.0, 80.0, true)


func show_state(state: ClientState) -> void:
	var game: Variant = state.life.get("minispiel")
	_round = game if game is Dictionary else {}
	var seed := float(_round.get("seed", -1.0))
	if seed != _seed:
		_seed = seed
		_served = []
		_current = []
		visible = not _round.is_empty()
	_refresh()


func _process(_delta: float) -> void:
	if visible and running(_round):
		_refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	if HudCard.pressed(event, KEY):
		get_viewport().set_input_as_handled()
		if running(_round):
			visible = not visible
		else:
			_send("starten", [])
		return
	if not visible or not running(_round):
		return
	var n := HudCard.digit(event)
	if n >= 1 and n <= MENU.size():
		_current.append(n - 1)
	elif HudCard.pressed(event, KEY_BACKSPACE):
		_current = []
	elif HudCard.pressed(event, KEY_ENTER):
		_serve()
	else:
		return
	get_viewport().set_input_as_handled()
	_refresh()


## true while a round runs (no result yet).
static func running(game: Dictionary) -> bool:
	return not game.is_empty() and not game.has("ergebnis")


func _serve() -> void:
	_served.append(_current)
	_current = []
	var orders: Array = _round.get("bestellungen", [])
	if _served.size() >= orders.size():
		_send("beenden", _served)


func _send(action: String, served: Array) -> void:
	var answers := served.duplicate(true)
	requested.emit(
		func(id: int, player: String) -> Dictionary:
			return LifeMessage.minigame(id, player, action, GAME, answers)
	)


func _refresh() -> void:
	label.text = text_for(_round, _served, _current, LifeRules.unix_now())


## The card text for round [param game] with the orders served so far.
static func text_for(game: Dictionary, served: Array, current: Array, now: int) -> String:
	var lines := [TITLE]
	var result: Variant = game.get("ergebnis")
	if result is Dictionary:
		lines.append("Runde vorbei: %d von 4 richtig" % int(result.get("treffer", 0)))
		lines.append("Trinkgeld %d CR" % int(result.get("trinkgeld", 0)))
		for item: Variant in result.get("gegenstaende", []):
			var entry := item as Dictionary
			lines.append("+ %s" % entry.get("name", entry.get("id", "?")))
		lines.append("[K] nächste Runde")
		return "\n".join(lines)
	var orders: Array = game.get("bestellungen", [])
	var left := maxi(SECONDS - (now - int(game.get("start", now))), 0)
	lines.append("Noch %d s · Bestellung %d/%d" % [left, served.size() + 1, orders.size()])
	if served.size() < orders.size():
		lines.append("Kunde will: " + names(orders[served.size()]))
	lines.append("Auf dem Tablett: " + names(current))
	lines.append("1 Pommes  2 Currywurst  3 Cola  4 Mayo")
	lines.append("[Enter] servieren  [⌫] neu")
	return "\n".join(lines)


## "Pommes + Cola" for menu indices.
static func names(order: Variant) -> String:
	var parts := []
	for i: Variant in order if order is Array else []:
		var n := int(i)
		parts.append(MENU[n] if n >= 0 and n < MENU.size() else "?")
	return "—" if parts.is_empty() else " + ".join(parts)
